import SwiftUI
import TradeMemoryCore
import TradeMemoryFeatures

struct SearchView: View {
    @State private var model: SearchModel
    private let workspace: Workspace

    init(workspace: Workspace) {
        self.workspace = workspace
        self.model = SearchModel(workspace: workspace)
    }

    /// Changes whenever a new search is needed.
    private struct Request: Equatable {
        let query: String
        let filters: SearchFilters
        let scope: SearchModel.Scope
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    if !model.privateSpaces.isEmpty { scopePicker }
                    ForEach(model.results.corrections.sorted { $0.key < $1.key }, id: \.key) { typed, used in
                        Text("Showing results for \(used) instead of \(typed)").font(.footnote).foregroundStyle(.secondary)
                    }
                    if let answer = model.answer { AnswerPlate(answer: answer, model: model) }
                    if model.hasSearched { hits } else { prompt }
                }
                .padding(Theme.gutter)
            }
            .background { Theme.canvas.ignoresSafeArea() }
            .navigationTitle("Search")
            .opensCards(in: workspace)
            .searchable(text: $model.query, prompt: "Error code, model or symptom")
            .autocorrectionDisabled()
            .onSubmit(of: .search) { model.recordFinishedSearch() }
            .toolbar { ToolbarItem(placement: .primaryAction) { filterMenu } }
        }
        .task { await model.prepare() }
        .task(id: Request(query: model.query, filters: model.filters, scope: model.scope)) {
            try? await Task.sleep(for: .milliseconds(200))
            if !Task.isCancelled { await model.search() }
        }
    }

    private var scopePicker: some View {
        Picker("Search in", selection: $model.scope) {
            Text("Public community").tag(SearchModel.Scope.publicCommunity)
            ForEach(model.privateSpaces) { Text(verbatim: $0.name).tag(SearchModel.Scope.space($0.id)) }
        }
        .pickerStyle(.menu)
    }

    @ViewBuilder private var hits: some View {
        if model.results.hits.isEmpty {
            ContentUnavailableView {
                Label("No matching cards", systemImage: "magnifyingglass")
            } description: {
                Text("Error codes and model numbers must match exactly. Check the label, or ask the community from Home.")
            }
        } else {
            SectionTitle("Cards")
            ForEach(model.results.hits) { hit in
                NavigationLink(value: hit.id) {
                    CardRow(card: hit.card, evidence: hit.evidence, note: hit.matchedFields.first.map { "Matched: \(String(localized: $0.label))" })
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var prompt: some View {
        ContentUnavailableView {
            Label("Search what technicians learned", systemImage: "text.magnifyingglass")
        } description: {
            Text("Works offline on the cards stored on this phone.")
        }
    }

    private var filterMenu: some View {
        Menu("Filter", systemImage: "line.3.horizontal.decrease.circle") {
            Toggle("Expert reviewed only", isOn: $model.filters.expertReviewedOnly)
            Picker("Brand", selection: $model.filters.brand) {
                Text("Any brand").tag(String?.none)
                ForEach(model.brands, id: \.self) { Text(verbatim: $0).tag(String?.some($0)) }
            }
            .pickerStyle(.menu)
            Picker("Evidence", selection: $model.filters.standing) {
                Text("Any evidence").tag(EvidenceSummary.Standing?.none)
                ForEach(EvidenceSummary.Standing.allCases, id: \.self) { Text($0.label).tag(EvidenceSummary.Standing?.some($0)) }
            }
            .pickerStyle(.menu)
        }
    }
}

/// Quotes from cards, each with its source and standing. Nothing here is generated text.
private struct AnswerPlate: View {
    let answer: GroundedAnswer
    let model: SearchModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle("What technicians wrote")
            switch answer.outcome {
            case .insufficientEvidence:
                Text("There is not enough evidence to answer this. Check the manufacturer's documentation or ask the community.")
            case .answered(let passages):
                ForEach(answer.citedCardIDs, id: \.self) { cardID in
                    source(cardID, passages.filter { $0.cardID == cardID })
                }
            }
            if !answer.withheldCardIDs.isEmpty {
                Label("Not quoted because of an open safety report: \(answer.withheldCardIDs.count)", systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
            }
            Disclaimer(needsQualifiedPerson: answer.needsQualifiedPerson)
        }
        .plate()
    }

    @ViewBuilder private func source(_ cardID: EntityID<KnowledgeCard>, _ passages: [GroundedAnswer.Passage]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let basis = passages.first?.basis {
                Text(basis.label).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            ForEach(passages) { passage in
                VStack(alignment: .leading, spacing: 2) {
                    Text(passage.kind.label).font(.caption).foregroundStyle(.secondary)
                    Text(verbatim: passage.quote)
                }
                .accessibilityElement(children: .combine)
            }
            NavigationLink(value: cardID) {
                Label {
                    Text("Source: \(model.card(cardID)?.card.content.title ?? "")")
                } icon: {
                    Image(systemName: "doc.text")
                }
                .font(.subheadline.weight(.semibold))
            }
            Divider()
        }
    }
}
