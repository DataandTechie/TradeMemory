import StoreKit
import SwiftUI
import TradeMemoryCore
import TradeMemoryFeatures

struct ProfileView: View {
    let app: AppModel
    @State private var model: ProfileModel

    init(app: AppModel, workspace: Workspace) {
        self.app = app
        self.model = ProfileModel(workspace: workspace)
    }

    var body: some View {
        NavigationStack {
            List {
                if let profile = model.profile {
                    Section {
                        Text(verbatim: profile.displayName).font(.plateTitle)
                        Text(profile.primaryTrade.label)
                        Text(profile.skillLevel.label).foregroundStyle(.secondary)
                        if profile.isSuspended { Text("Your account is suspended. You can read, but not post.") }
                    }
                }
                syncSection
                Section("My cards") {
                    if model.myCards.isEmpty { Text("Cards you write appear here.").foregroundStyle(.secondary) }
                    ForEach(model.myCards, id: \.card.id) { document in
                        NavigationLink(value: document.card.id) {
                            VStack(alignment: .leading) {
                                Text(verbatim: document.card.content.title)
                                Text(document.card.status.label).font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Section {
                    NavigationLink("Playbooks") { PlaybookListView(workspace: model.workspace) }
                    NavigationLink("Plan") { PlanView() }
                    NavigationLink("Privacy and data") { PrivacyView(app: app, model: model) }
                }
                if let reputation = model.reputation {
                    Section {
                        BadgeList(reputation: reputation, showsProgress: true)
                    } header: {
                        Text("Reputation")
                    } footer: {
                        Text("Badges count real results. Followers and views are never used.")
                    }
                }
                Section("Spaces") {
                    ForEach(model.spaces, id: \.space.id) { item in
                        HStack {
                            Label {
                                Text(verbatim: item.space.name)
                            } icon: {
                                Image(systemName: item.space.isPrivate ? "lock" : "globe")
                            }
                            Spacer()
                            Text(item.role.label).foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .screenBackground()
            .navigationTitle("Profile")
            .opensCards(in: model.workspace)
        }
        .task { await model.observe() }
    }

    private var syncSection: some View {
        Section("Sync") {
            if let date = model.status.lastSyncedAt {
                Fact("Last sync") { Text(date, format: .relative(presentation: .named)) }
            }
            if model.status.waiting > 0 { Fact("Waiting to send") { Text(model.status.waiting, format: .number) } }
            ForEach(model.status.conflicts) { conflict in
                NavigationLink { ConflictView(conflict: conflict, model: model) } label: {
                    Label("Choose a version of your edit", systemImage: "arrow.triangle.branch")
                }
            }
            ForEach(model.status.rejected) { item in
                VStack(alignment: .leading, spacing: 8) {
                    Text("The server did not accept one of your changes.")
                    Button("Remove it from this phone", role: .destructive) { Task { await model.discard(item) } }
                }
            }
            Button("Sync now") { Task { await model.syncNow() } }
        }
    }
}

private struct ConflictView: View {
    let conflict: MergeConflict
    let model: ProfileModel
    @State private var keepMine: Set<CardField> = []
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Section {
                Text("Someone else changed the same parts of this card. Both versions are saved until you choose.")
            }
            ForEach(conflict.fields, id: \.self) { field in
                Section {
                    version("Their version", conflict.theirs.content.summary(of: field))
                    version("Your version", conflict.mine.content.summary(of: field))
                    Picker("Keep", selection: $keepMine[contains: field]) {
                        Text("Theirs").tag(false)
                        Text("Mine").tag(true)
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text(field.label)
                }
            }
            Button("Save my choices") {
                Task {
                    await model.resolve(conflict, keepingMine: keepMine)
                    dismiss()
                }
            }
        }
        .screenBackground()
        .navigationTitle("Choose a version")
    }

    private func version(_ title: LocalizedStringResource, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(verbatim: text)
        }
    }
}

private extension CardContent {
    func summary(of field: CardField) -> String {
        switch field {
        case .title: title
        case .problem: problem
        case .equipment: "\(equipment.brand) \(equipment.model) \(equipment.category)"
        case .errorCode: errorCode
        case .symptoms: symptoms.joined(separator: "\n")
        case .diagnosticSteps: diagnosticSteps.joined(separator: "\n")
        case .solution: solution.joined(separator: "\n")
        case .parts: parts.map(\.name).joined(separator: "\n")
        case .tools: tools.joined(separator: "\n")
        case .estimatedMinutes: estimatedMinutes.map { $0.formatted() } ?? ""
        case .warnings: warnings.map(\.text).joined(separator: "\n")
        case .documents: documents.map(\.title).joined(separator: "\n")
        case .regionalNotes: regionalNotes.map(\.text).joined(separator: "\n")
        case .failedAttempts: failedAttempts.map { "\($0.tried) \($0.whyItFailed)" }.joined(separator: "\n")
        case .media: media.map(\.caption).joined(separator: "\n")
        case .tags: tags.joined(separator: ", ")
        case .trade: String(localized: trade.label)
        }
    }
}

private struct PlanView: View {
    @Environment(PlanStore.self) private var plans

    var body: some View {
        List {
            Section("Always free") {
                Text("Reading cards, safety warnings, field reports, unsafe-content reports, export and deletion.")
            }
            Section("Paid plans") {
                if plans.products.isEmpty { Text("Paid plans are not available yet.").foregroundStyle(.secondary) }
                ForEach(plans.products) { product in
                    Button { Task { await plans.buy(product) } } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(verbatim: product.displayName).font(.headline)
                                Text(verbatim: product.description).font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(verbatim: product.displayPrice)
                        }
                    }
                }
                if plans.purchaseFailed { Text("The purchase did not finish. Check your App Store purchase history before trying again.") }
                Button("Restore purchases") { Task { await plans.restore() } }
            }
            Section {
                Text("TradeMemory shows no advertisements and does not sell private team knowledge.")
            }
        }
        .screenBackground()
        .navigationTitle("Plan")
        .task { await plans.loadProducts() }
    }
}

private struct PrivacyView: View {
    let app: AppModel
    let model: ProfileModel
    @State private var exportURL: URL?
    @State private var unsent = 0
    @State private var isConfirmingSignOut = false
    @State private var isConfirmingDelete = false
    @State private var failed = false

    var body: some View {
        List {
            Section {
                if let exportURL {
                    ShareLink("Share your export", item: exportURL)
                } else {
                    Button("Prepare a copy of my data") { Task { exportURL = await model.exportFile() } }
                }
            } footer: {
                Text("A readable file with your profile, cards, reports, comments, equipment and playbook runs. Photos and recordings are not in this version of the file.")
            }
            Section {
                Button("Sign out") { Task { unsent = await app.unsentWorkCount(); isConfirmingSignOut = true } }
                Button("Delete my account", role: .destructive) { isConfirmingDelete = true }
            } footer: {
                Text("Signing out removes downloaded cards, equipment, photos and recordings from this phone.")
            }
            if failed { Text("That did not finish. Nothing was deleted. Try again when you are online.").foregroundStyle(Theme.disputed) }
        }
        .screenBackground()
        .navigationTitle("Privacy and data")
        .confirmationDialog("Sign out?", isPresented: $isConfirmingSignOut, titleVisibility: .visible) {
            Button("Sign out", role: .destructive) { run { try await app.signOut() } }
        } message: {
            if unsent > 0 {
                Text("Changes that have not been sent will be lost: \(unsent)")
            } else {
                Text("Equipment and playbook progress are stored only on this phone and will be removed.")
            }
        }
        .confirmationDialog("Delete your account?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete my account", role: .destructive) { run { try await app.deleteAccount() } }
        } message: {
            Text("This cannot be undone. Export your data first if you want to keep it.")
        }
    }

    private func run(_ work: @escaping @MainActor () async throws -> Void) {
        failed = false
        Task { do { try await work() } catch { failed = true } }
    }
}
