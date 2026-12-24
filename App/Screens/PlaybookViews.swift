import PhotosUI
import SwiftUI
import TradeMemoryCore
import TradeMemoryFeatures

struct PlaybookListView: View {
    @State private var model: PlaybookListModel

    init(workspace: Workspace) { self.model = PlaybookListModel(workspace: workspace) }

    var body: some View {
        List {
            Section("Playbooks") {
                ForEach(model.playbooks) { playbook in
                    let unfinished = model.unfinishedRun(of: playbook)
                    NavigationLink {
                        PlaybookRunView(playbook: playbook, resuming: unfinished, workspace: model.workspace)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: playbook.title).font(.headline)
                            Text(verbatim: playbook.summary).foregroundStyle(.secondary)
                            if unfinished != nil { Text("In progress").font(.footnote.weight(.semibold)).foregroundStyle(Theme.accent) }
                        }
                    }
                }
            }
            let finished = model.runs.filter { $0.state != .inProgress }
            if !finished.isEmpty {
                Section("Finished") {
                    ForEach(finished) { run in
                        VStack(alignment: .leading) {
                            Text(verbatim: run.playbook.title)
                            Text(run.state == .awaitingApproval ? "Waiting for senior approval" : "Completed")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .screenBackground()
        .navigationTitle("Playbooks")
        .task { await model.observe() }
    }
}

private struct PlaybookRunView: View {
    @State private var model: PlaybookRunModel
    @State private var photoItem: PhotosPickerItem?
    @State private var isTakingPhoto = false

    init(playbook: Playbook, resuming run: PlaybookRun?, workspace: Workspace) {
        self.model = PlaybookRunModel(playbook: playbook, resuming: run, workspace: workspace)
    }

    var body: some View {
        let run = model.run
        List {
            Section("Tools") { ForEach(run.playbook.tools, id: \.self) { Text(verbatim: $0) } }
            Section("Safety checks") {
                ForEach(Array(run.playbook.safetyChecks.enumerated()), id: \.offset) { index, check in
                    let isDone = run.confirmedSafetyChecks.contains(index)
                    Button { Task { await model.confirmSafetyCheck(index) } } label: {
                        Label { Text(verbatim: check.text) } icon: { Image(systemName: isDone ? "checkmark.square.fill" : "square") }
                            .frame(minHeight: 44)
                    }
                    .disabled(isDone)
                    .accessibilityValue(isDone ? Text("Confirmed") : Text("Not confirmed"))
                }
            }
            Section("Steps") { ForEach(run.playbook.steps) { step($0, run) } }
            if run.allStepsComplete && run.state == .inProgress {
                Section("Finish") {
                    TextField("Completion notes", text: $model.completionNotes, axis: .vertical).lineLimit(2...6)
                    Button(run.playbook.requiresSeniorApproval ? "Send for senior approval" : "Mark as complete") { Task { await model.finish() } }
                }
            }
            if run.state == .awaitingApproval {
                Text("Saved on this phone. Senior approval arrives with team accounts.")
            }
            if let problem = model.problem { Label(problem.label, systemImage: "exclamationmark.circle").foregroundStyle(Theme.disputed) }
            if model.saveFailed { Text("Your progress could not be saved. Try again.").foregroundStyle(Theme.disputed) }
        }
        .screenBackground()
        .navigationTitle(Text(verbatim: run.playbook.title))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: photoItem) { _, item in
            guard let item, let step = run.nextStep else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) { await attach(data, to: step) }
                photoItem = nil
            }
        }
        .fullScreenCover(isPresented: $isTakingPhoto) {
            CameraPicker { data in
                guard let step = model.run.nextStep else { return }
                Task { await attach(data, to: step) }
            }
            .ignoresSafeArea()
        }
    }

    private func step(_ step: Playbook.Step, _ run: PlaybookRun) -> some View {
        let isDone = run.completedSteps.contains(step.id)
        let isNext = run.nextStep?.id == step.id && run.safetyChecksComplete
        return VStack(alignment: .leading, spacing: 10) {
            Label { Text(verbatim: step.title) } icon: { Image(systemName: isDone ? "checkmark.circle.fill" : "circle") }
                .font(.headline)
            Text(verbatim: step.instructions)
            if step.isCheckpoint { Text("Checkpoint: stop and check your work.").font(.footnote.weight(.semibold)) }
            if isNext {
                if step.requiresPhoto {
                    if run.photoStepIDs.contains(step.id) {
                        Label("Photo added", systemImage: "photo.badge.checkmark").font(.footnote)
                    } else {
                        PhotosPicker(selection: $photoItem, matching: .images) { Label("Choose a photo", systemImage: "photo") }
                        if CameraPicker.isUsable { Button("Take a photo", systemImage: "camera") { isTakingPhoto = true } }
                    }
                }
                Button("Mark step done") { Task { await model.complete(step) } }.buttonStyle(.borderedProminent)
            }
        }
        .buttonStyle(.borderless)
        .opacity(isDone || isNext ? 1 : 0.6)
    }

    private func attach(_ data: Data, to step: Playbook.Step) async {
        if let clean = PhotoSanitizer.clean(data) { await model.attachPhoto(clean, to: step) }
    }
}
