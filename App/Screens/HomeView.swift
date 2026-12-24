import SwiftUI
import TradeMemoryCore
import TradeMemoryFeatures

struct HomeView: View {
    @State private var model: FeedModel
    @State private var isAsking = false
    private let workspace: Workspace
    private let openSearch: @MainActor () -> Void
    private let openEquipment: @MainActor () -> Void

    init(workspace: Workspace, openSearch: @escaping @MainActor () -> Void, openEquipment: @escaping @MainActor () -> Void) {
        self.workspace = workspace
        self.openSearch = openSearch
        self.openEquipment = openEquipment
        self.model = FeedModel(workspace: workspace)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                quickStart.padding(.bottom, 4)
                LazyVStack(alignment: .leading, spacing: 16) {
                    SyncBanner(status: model.status)
                    filterBar
                    if model.items.isEmpty && model.hasLoaded { emptyState }
                    ForEach(model.items) { item in
                        NavigationLink(value: item.id) {
                            CardRow(card: item.card, evidence: item.evidence, note: item.reason.label)
                        }
                        .buttonStyle(.plain)
                    }
                    questions
                }
                .padding(Theme.gutter)
            }
            .background { Theme.canvas.ignoresSafeArea() }
            .navigationTitle("TradeMemory")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Theme.field, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .opensCards(in: workspace)
            .refreshable { await model.refresh() }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Ask a question", systemImage: "questionmark.bubble") { isAsking = true }
                }
            }
            .sheet(isPresented: $isAsking) { AskQuestionView(model: model) }
        }
        .task { await model.observe() }
        .onChange(of: model.filter) { Task { await model.reload() } }
    }

    /// The two things a technician at a machine needs first.
    private var quickStart: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What are you working on?").font(.system(.largeTitle, weight: .bold).width(.condensed))
            Button(action: openSearch) {
                Label("Error code, model or symptom", systemImage: "magnifyingglass")
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                    .padding(.horizontal, 14)
                    .foregroundStyle(Theme.ink)
                    .background { RoundedRectangle(cornerRadius: Theme.corner).fill(Theme.panel) }
            }
            Button(action: openEquipment) {
                Label("Scan a machine label", systemImage: "camera.viewfinder")
                    .font(.headline)
                    .frame(minHeight: 44)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, Theme.gutter)
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { Theme.field.ignoresSafeArea(edges: .top) }
    }

    private var filterBar: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(FeedFilter.allCases) { filter in
                    let isSelected = model.filter == filter
                    Button { model.filter = filter } label: {
                        Text(filter.label)
                            .font(.subheadline.weight(isSelected ? .semibold : .regular))
                            .padding(.horizontal, 14)
                            .frame(minHeight: 44)
                            .foregroundStyle(isSelected ? Theme.panel : Theme.ink)
                            .background {
                                RoundedRectangle(cornerRadius: Theme.corner).fill(isSelected ? Theme.accent : Theme.panel)
                            }
                    }
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("No cards here yet", systemImage: "tray")
        } description: {
            Text("Try another filter, or capture a fix from your last job.")
        }
    }

    @ViewBuilder private var questions: some View {
        if !model.questions.isEmpty {
            SectionTitle("Questions from your trade").padding(.top, 8)
            ForEach(model.questions) { question in
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: question.title).font(.headline)
                    Text(verbatim: question.details)
                    Text(question.createdAt, format: .relative(presentation: .named))
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .plate()
                .accessibilityElement(children: .combine)
            }
        }
    }
}

struct SyncBanner: View {
    let status: SyncStatus

    var body: some View {
        if !status.conflicts.isEmpty || !status.rejected.isEmpty {
            Label("Some of your work needs a decision. Open Profile.", systemImage: "arrow.triangle.branch").font(.subheadline)
        } else if status.waiting > 0 {
            Label("Saved on this phone. Waiting to send: \(status.waiting)", systemImage: "arrow.up.circle").font(.subheadline)
        } else if status.isOffline {
            Label("Offline. Showing downloaded cards.", systemImage: "wifi.slash").font(.subheadline)
        }
    }
}

struct AskQuestionView: View {
    let model: FeedModel
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var details = ""
    @State private var brand = ""
    @State private var modelNumber = ""
    @State private var failed = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Your question", text: $title, axis: .vertical)
                    TextField("What have you already checked?", text: $details, axis: .vertical).lineLimit(3...8)
                } footer: {
                    Text("Everyone in your trade can read this. Leave out customer details.")
                }
                Section("Equipment") {
                    TextField("Brand", text: $brand)
                    TextField("Model", text: $modelNumber).textInputAutocapitalization(.characters)
                }
                if failed { Text("Your question could not be saved. Try again.").foregroundStyle(Theme.disputed) }
            }
            .screenBackground()
            .navigationTitle("Ask a question")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ask") {
                        Task {
                            let equipment = EquipmentRef(brand: brand, model: modelNumber, category: "")
                            if await model.ask(title: title, details: details, equipment: equipment) { dismiss() } else { failed = true }
                        }
                    }
                    .disabled(title.isEmpty)
                }
            }
        }
    }
}
