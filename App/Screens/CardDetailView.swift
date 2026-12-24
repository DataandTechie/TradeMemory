import SwiftUI
import TradeMemoryCore
import TradeMemoryFeatures

struct CardDetailView: View {
    private enum Sheet: Identifiable {
        case fieldReport(KnowledgeCard), contentReport, edit(KnowledgeCard), history(KnowledgeCard)
        var id: String {
            switch self {
            case .fieldReport: "fieldReport"
            case .contentReport: "contentReport"
            case .edit: "edit"
            case .history: "history"
            }
        }
    }

    @State private var model: CardDetailModel
    @State private var sheet: Sheet?
    @State private var isConfirmingBlock = false
    @State private var publishOutcome: PublishDecision?
    @State private var reminderSet = false

    init(cardID: EntityID<KnowledgeCard>, workspace: Workspace) {
        self.model = CardDetailModel(cardID: cardID, workspace: workspace)
    }

    var body: some View {
        Group {
            if let document = model.document {
                content(document)
            } else if model.isMissing {
                ContentUnavailableView {
                    Label("This card is not available", systemImage: "doc.questionmark")
                } description: {
                    Text("It may have been removed, or you may no longer have access.")
                }
            } else {
                ProgressView()
            }
        }
        .background { Theme.canvas.ignoresSafeArea() }
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.observe() }
        .alert("That did not save. Try again.", isPresented: failureBinding) { Button("OK") { model.clearFailure() } }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .fieldReport(let card): FieldReportView(card: card, workspace: model.workspace)
            case .contentReport: ContentReportView(model: model)
            case .edit(let card):
                CardEditorView(model: CardEditorModel(purpose: .edit(card.id), content: card.content, workspace: model.workspace)) { _ in }
            case .history(let card): VersionHistoryView(card: card, names: model.names)
            }
        }
    }

    private var failureBinding: Binding<Bool> {
        Binding { model.actionFailed } set: { if !$0 { model.clearFailure() } }
    }

    private func content(_ document: SearchDocument) -> some View {
        let card = document.card
        return ScrollView {
            VStack(spacing: 0) {
                header(document)
                sections(document)
            }
        }
        .safeAreaInset(edge: .bottom) {
            if card.status == .published {
                Button("Report how it went") { sheet = .fieldReport(card) }
                    .buttonStyle(PrimaryButtonStyle())
                    .padding()
                    .background(.bar)
            }
        }
        .toolbar { ToolbarItem(placement: .primaryAction) { menu(card) } }
        .toolbarBackground(Theme.field, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .confirmationDialog("Block this author?", isPresented: $isConfirmingBlock, titleVisibility: .visible) {
            Button("Block", role: .destructive) { Task { await model.blockAuthor() } }
        } message: {
            Text("You will no longer see their cards, questions or comments.")
        }
    }

    private func sections(_ document: SearchDocument) -> some View {
        let card = document.card, details = card.content
        return VStack(alignment: .leading, spacing: 24) {
            // Warnings and evidence come before any instruction.
            ForEach(details.warnings, id: \.self) { WarningPlate(warning: $0) }
            EvidencePlate(evidence: document.evidence)
            if card.status == .draft && model.isMine { publishPlate }
            if !details.failedAttempts.isEmpty { failures(details.failedAttempts) }
            listSection("Symptoms", details.symptoms)
            stepSection("Diagnose", details.diagnosticSteps)
            stepSection("Fix", details.solution)
            partsAndTools(details)
            references(details)
            Media(items: details.media, store: model.workspace.media)
            Disclaimer(needsQualifiedPerson: details.warnings.contains { $0.hazard.needsQualifiedPerson })
            reports
            CommentsSection(model: model)
            author(document)
        }
        .padding(Theme.gutter)
    }

    /// A full-width colour field, so the machine and the fault are readable at arm's length.
    private func header(_ document: SearchDocument) -> some View {
        let details = document.card.content
        return VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: details.title)
                .font(.system(.largeTitle, weight: .bold).width(.condensed))
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: details.problem).font(.body)
            HStack(spacing: 8) {
                Text(verbatim: details.equipment.brand).font(.subheadline.weight(.semibold))
                ForEach(details.equipment.tags(errorCode: details.errorCode), id: \.self) { EquipmentTag(text: $0, tone: .onAccent) }
            }
            if let minutes = details.estimatedMinutes {
                Label {
                    Text(Duration.seconds(minutes * 60), format: .units(allowed: [.hours, .minutes], width: .wide))
                } icon: {
                    Image(systemName: "clock")
                }
                .font(.subheadline)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, Theme.gutter)
        .padding(.vertical, 24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { Theme.field.ignoresSafeArea(edges: .top) }
    }

    private var publishPlate: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Only you can see this draft.")
            Button("Publish") { Task { publishOutcome = await model.submitForPublishing() } }
                .buttonStyle(PrimaryButtonStyle())
            if case .blocked(let issues) = publishOutcome {
                ForEach(issues, id: \.self) { Label($0.label, systemImage: "exclamationmark.circle") }
            }
        }
        .plate()
    }

    private func failures(_ attempts: [FailedAttempt]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle("What did not work")
            ForEach(attempts) { attempt in
                VStack(alignment: .leading, spacing: 10) {
                    Label { Text(verbatim: attempt.tried) } icon: { Image(systemName: "xmark").foregroundStyle(Theme.disputed) }
                        .font(.headline)
                    detail("Why it failed", attempt.whyItFailed)
                    detail("Misleading symptom", attempt.misleadingSymptom)
                    detail("What worked", attempt.whatWorked)
                    detail("Avoid", attempt.avoid)
                }
                .plate()
            }
        }
    }

    @ViewBuilder private func detail(_ title: LocalizedStringResource, _ text: String) -> some View {
        if !text.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.caption).foregroundStyle(.secondary)
                Text(verbatim: text)
            }
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder private func listSection(_ title: LocalizedStringResource, _ items: [String]) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(title)
                ForEach(items, id: \.self) { Text(verbatim: $0) }
            }
        }
    }

    @ViewBuilder private func stepSection(_ title: LocalizedStringResource, _ items: [String]) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(title)
                NumberedList(items: items)
            }
        }
    }

    @ViewBuilder private func partsAndTools(_ details: CardContent) -> some View {
        listSection("Parts", details.parts.map { [$0.name, $0.partNumber].compactMap(\.self).joined(separator: "  ") })
        listSection("Tools", details.tools)
    }

    @ViewBuilder private func references(_ details: CardContent) -> some View {
        if !details.regionalNotes.isEmpty || !details.documents.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle("Rules and documents")
                ForEach(details.regionalNotes, id: \.self) { note in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: Locale.current.localizedString(forRegionCode: note.regionCode) ?? note.regionCode)
                            .font(.caption).foregroundStyle(.secondary)
                        Text(verbatim: note.text)
                        if let url = note.sourceURL { Link("Open source", destination: url) }
                    }
                }
                ForEach(details.documents, id: \.self) { Link($0.title, destination: $0.url) }
            }
        }
    }

    @ViewBuilder private var reports: some View {
        if !model.confirmations.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle("Field reports")
                ForEach(model.confirmations) { report in
                    VStack(alignment: .leading, spacing: 4) {
                        Label(report.outcome.label, systemImage: report.outcome.symbol).font(.subheadline.weight(.semibold))
                        if !report.note.isEmpty { Text(verbatim: report.note) }
                        Text(verbatim: [model.names[report.technicianID], report.modelTested].compactMap(\.self).joined(separator: "  "))
                            .font(.footnote).foregroundStyle(.secondary)
                        Text(report.createdAt, format: .dateTime.year().month().day()).font(.footnote).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                    Divider()
                }
            }
        }
    }

    private func author(_ document: SearchDocument) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle("Author")
            Text(verbatim: document.authorName).font(.headline)
            if let reputation = model.reputation { BadgeList(reputation: reputation, showsProgress: false) }
        }
        .plate()
    }

    private func menu(_ card: KnowledgeCard) -> some View {
        Menu("More", systemImage: "ellipsis.circle") {
            if model.canEdit { Button("Edit", systemImage: "pencil") { sheet = .edit(card) } }
            Button("Version history", systemImage: "clock.arrow.circlepath") { sheet = .history(card) }
            Button(reminderSet ? "Reminder set" : "Remind me to report back", systemImage: "bell") {
                Task { reminderSet = await FollowUpReminder.schedule(for: card.id.description) }
            }
            .disabled(reminderSet)
            Button(model.isFollowingBrand ? "Unfollow brand" : "Follow brand", systemImage: "tag") {
                Task { await model.toggleFollowBrand() }
            }
            if !model.isMine {
                Button(model.isFollowingAuthor ? "Unfollow author" : "Follow author", systemImage: "person.badge.plus") {
                    Task { await model.toggleFollowAuthor() }
                }
                Divider()
                Button("Report a problem", systemImage: "flag", role: .destructive) { sheet = .contentReport }
                Button("Block author", systemImage: "hand.raised", role: .destructive) { isConfirmingBlock = true }
            }
        }
    }
}

struct BadgeList: View {
    let reputation: Reputation
    let showsProgress: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if reputation.isOnHold {
                Text("Badges are on hold while a safety report is reviewed.").font(.subheadline)
            }
            ForEach(showsProgress ? reputation.badges : reputation.earned) { badge in
                VStack(alignment: .leading, spacing: 2) {
                    Label(badge.title, systemImage: badge.isEarned ? "seal.fill" : "seal")
                        .font(.subheadline.weight(.semibold))
                    Text(badge.explanation).font(.footnote).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

private struct Media: View {
    let items: [MediaRef]
    let store: any MediaStore

    var body: some View {
        let photos = items.filter { $0.kind == .photo }
        if !photos.isEmpty {
            ScrollView(.horizontal) {
                HStack(spacing: 12) { ForEach(photos) { StoredPhoto(media: $0, store: store) } }
            }
        }
    }
}

struct StoredPhoto: View {
    let media: MediaRef
    let store: any MediaStore
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "photo").foregroundStyle(.secondary)
            }
        }
        .frame(width: 160, height: 120)
        .clipShape(RoundedRectangle(cornerRadius: Theme.corner))
        .accessibilityLabel(media.caption.isEmpty ? Text("Photo without a description") : Text(verbatim: media.caption))
        .task {
            guard let url = try? await store.url(for: media), let full = UIImage(contentsOfFile: url.path) else { return }
            image = await full.byPreparingThumbnail(ofSize: CGSize(width: 480, height: 360))
        }
    }
}

private struct CommentsSection: View {
    let model: CardDetailModel
    @State private var text = ""
    @State private var kind: CardComment.Kind = .comment

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle("Comments and corrections")
            ForEach(model.comments) { comment in
                VStack(alignment: .leading, spacing: 4) {
                    Text(comment.kind.label).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Text(verbatim: comment.text)
                    Text(verbatim: model.names[comment.authorID] ?? "").font(.footnote).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                Divider()
            }
            Picker("Type", selection: $kind) {
                ForEach(CardComment.Kind.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            TextField("Add what you know", text: $text, axis: .vertical).textFieldStyle(.roundedBorder)
            Button("Post") {
                Task { if await model.addComment(text, kind: kind) { text = "" } }
            }
            .disabled(text.isEmpty)
        }
    }
}

struct VersionHistoryView: View {
    let card: KnowledgeCard
    let names: [EntityID<UserProfile>: String]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(card.revisions.reversed()) { revision in
                DisclosureGroup {
                    ForEach(revision.content.solution, id: \.self) { Text(verbatim: $0) }
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Version \(revision.number)").font(.headline)
                        Text(verbatim: revision.changeNote.isEmpty ? revision.content.title : revision.changeNote)
                        Text(revision.createdAt, format: .dateTime.year().month().day().hour().minute())
                            .font(.footnote).foregroundStyle(.secondary)
                        Text(verbatim: names[revision.editorID] ?? "").font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .screenBackground()
            .navigationTitle("Version history")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
