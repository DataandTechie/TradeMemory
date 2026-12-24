import PhotosUI
import SwiftUI
import TradeMemoryCore
import TradeMemoryFeatures

struct CaptureView: View {
    @State private var model: CaptureModel
    @State private var recorder = VoiceRecorder()
    @State private var editor: CardEditorModel?
    @State private var isTranscribing = false
    @State private var savedTitle: String?

    init(workspace: Workspace) { self.model = CaptureModel(workspace: workspace) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Say or type what happened on the job. Start with what fooled you.").font(.title3)
                    recordButton
                    TextField("What was wrong, what you tried, what worked", text: $model.note, axis: .vertical)
                        .lineLimit(8...20)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier("fieldNote")
                    if !model.recordings.isEmpty {
                        Label("Voice notes attached: \(model.recordings.count)", systemImage: "waveform").font(.subheadline)
                    }
                    if model.failed { Text("The recording could not be saved.").foregroundStyle(Theme.disputed) }
                    if let savedTitle {
                        Label("Saved as a private draft: \(savedTitle)", systemImage: "checkmark.circle").foregroundStyle(Theme.confirmed)
                    }
                    Button("Turn into a card") { Task { editor = await model.makeEditor() } }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(!model.hasNote && model.recordings.isEmpty)
                    Text("Your sentences are sorted into fields on this phone. Nothing is added or rewritten.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .padding(Theme.gutter)
            }
            .background { Theme.canvas.ignoresSafeArea() }
            .navigationTitle("Capture")
            .sheet(item: $editor) { editor in
                CardEditorView(model: editor) { _ in
                    savedTitle = editor.content.title
                    model.reset()
                }
            }
        }
    }

    private var recordButton: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { Task { await toggleRecording() } } label: {
                Label(recorder.isRecording ? "Stop recording" : "Record a voice note",
                      systemImage: recorder.isRecording ? "stop.circle.fill" : "mic.circle.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 64)
            }
            .buttonStyle(.bordered)
            .disabled(isTranscribing)
            if recorder.isRecording, let start = recorder.startedAt {
                Text(start, style: .timer).font(.code)
            }
            if isTranscribing { ProgressView("Transcribing on this phone") }
            switch recorder.problem {
            case .permissionDenied: Text("Allow microphone access in Settings to record voice notes.").font(.footnote)
            case .recordingFailed: Text("Recording did not start. Try again.").font(.footnote)
            case nil: EmptyView()
            }
        }
    }

    private func toggleRecording() async {
        savedTitle = nil
        guard recorder.isRecording else { return await recorder.start() }
        guard let url = recorder.stop() else { return }
        isTranscribing = true
        let transcript = await VoiceTranscriber.transcribe(url)
        await model.addRecording(at: url, transcript: transcript)
        isTranscribing = false
    }
}

extension CardEditorModel: @retroactive Identifiable {}

struct CardEditorView: View {
    @State private var model: CardEditorModel
    @State private var photoItem: PhotosPickerItem?
    @State private var isTakingPhoto = false
    @Environment(\.dismiss) private var dismiss
    private let onSaved: @MainActor (EntityID<KnowledgeCard>) -> Void

    init(model: CardEditorModel, onSaved: @escaping @MainActor (EntityID<KnowledgeCard>) -> Void) {
        self.onSaved = onSaved
        self.model = model
    }

    var body: some View {
        NavigationStack {
            Form {
                if !model.gaps.isEmpty { gapSection }
                basics
                Section("Failed attempts") {
                    ForEach($model.content.failedAttempts) { $attempt in FailedAttemptFields(attempt: $attempt) }
                        .onDelete { model.content.failedAttempts.remove(atOffsets: $0) }
                    Button("Add a failed attempt", systemImage: "plus") { model.addFailedAttempt() }
                }
                lines("Symptoms", $model.symptoms)
                lines("Diagnostic steps", $model.diagnosticSteps)
                lines("Solution", $model.solution)
                lines("Parts", $model.parts, hint: "One per line. Add a part number after a | sign.")
                lines("Tools", $model.tools)
                safety
                photos
                Section("Tags") { TextField("Separate with commas", text: $model.tags) }
                sharing
                if model.failed { Text("The card could not be saved. Try again.").foregroundStyle(Theme.disputed) }
            }
            .screenBackground()
            .navigationTitle(model.isCreating ? "New card" : "Edit card")
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            if let id = await model.save() {
                                onSaved(id)
                                dismiss()
                            }
                        }
                    }
                    .disabled(!model.canSave)
                }
            }
            .task { await model.prepare() }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self) { await attach(data) }
                    photoItem = nil
                }
            }
            .fullScreenCover(isPresented: $isTakingPhoto) {
                CameraPicker { data in Task { await attach(data) } }.ignoresSafeArea()
            }
        }
    }

    private func attach(_ data: Data) async {
        if let clean = PhotoSanitizer.clean(data) { await model.attachPhoto(clean) }
    }

    private var gapSection: some View {
        Section {
            ForEach(model.gaps, id: \.self) { Label($0.label, systemImage: "questionmark.circle") }
        } header: {
            Text("Your note did not say")
        } footer: {
            Text("Fill in what you know. Leave the rest empty.")
        }
    }

    private var basics: some View {
        Section("The problem") {
            TextField("Title", text: $model.content.title, axis: .vertical).accessibilityIdentifier("cardTitle")
            TextField("What was wrong?", text: $model.content.problem, axis: .vertical).lineLimit(2...6)
            TextField("Brand", text: $model.content.equipment.brand)
            TextField("Model", text: $model.content.equipment.model).font(.code).textInputAutocapitalization(.characters)
            TextField("Category, such as Dryer", text: $model.content.equipment.category)
            TextField("Error code", text: $model.content.errorCode).font(.code).textInputAutocapitalization(.characters)
            TextField("Estimated minutes", value: $model.content.estimatedMinutes, format: .number).keyboardType(.numberPad)
        }
    }

    private func lines(_ title: LocalizedStringKey, _ text: Binding<String>, hint: LocalizedStringKey = "One per line.") -> some View {
        Section {
            TextField(title, text: text, axis: .vertical).lineLimit(2...10)
        } header: {
            Text(title)
        } footer: {
            Text(hint)
        }
    }

    private var safety: some View {
        Section {
            ForEach(Array(model.content.warnings.enumerated()), id: \.offset) { index, warning in
                VStack(alignment: .leading) {
                    Label(warning.hazard.label, systemImage: warning.hazard.symbol).font(.subheadline.weight(.semibold))
                    TextField("What should others watch for?", text: $model.content.warnings[index].text, axis: .vertical)
                }
            }
            .onDelete { model.content.warnings.remove(atOffsets: $0) }
            Menu("Add a warning", systemImage: "exclamationmark.triangle") {
                ForEach(Hazard.allCases) { hazard in
                    Button { model.addWarning(hazard) } label: { Label(hazard.label, systemImage: hazard.symbol) }
                }
            }
        } header: {
            Text("Safety warnings")
        } footer: {
            if !model.missingWarnings.isEmpty {
                Text("This card mentions electrical, gas or refrigerant work. Add a warning before publishing.")
            }
        }
    }

    private var photos: some View {
        Section {
            ForEach($model.content.media) { $media in
                if media.kind == .photo {
                    HStack {
                        StoredPhoto(media: media, store: model.workspace.media)
                        TextField("Describe this photo", text: $media.caption, axis: .vertical)
                    }
                }
            }
            PhotosPicker(selection: $photoItem, matching: .images) { Label("Choose a photo", systemImage: "photo") }
            if CameraPicker.isUsable { Button("Take a photo", systemImage: "camera") { isTakingPhoto = true } }
        } header: {
            Text("Photos")
        } footer: {
            Text("Location details are removed. Check that no address, name or serial number is visible.")
        }
    }

    @ViewBuilder private var sharing: some View {
        if model.isCreating {
            Section {
                Picker("Save in", selection: $model.spaceID) {
                    ForEach(model.spaces) { Text(verbatim: $0.name).tag(Optional($0.id)) }
                }
            } footer: {
                Text("Saved as a draft that only you can see until you publish it.")
            }
        } else {
            Section("What changed?") { TextField("Describe your change", text: $model.changeNote) }
        }
    }
}

private struct FailedAttemptFields: View {
    @Binding var attempt: FailedAttempt

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("What did you try?", text: $attempt.tried, axis: .vertical).font(.headline)
            TextField("Why did it fail?", text: $attempt.whyItFailed, axis: .vertical)
            TextField("What symptom was misleading?", text: $attempt.misleadingSymptom, axis: .vertical)
            TextField("What finally worked?", text: $attempt.whatWorked, axis: .vertical)
            TextField("What should others avoid?", text: $attempt.avoid, axis: .vertical)
        }
    }
}
