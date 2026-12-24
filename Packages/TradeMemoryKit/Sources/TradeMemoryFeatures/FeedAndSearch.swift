import Foundation
import Observation
import TradeMemoryCore

@MainActor
@Observable
public final class FeedModel {
    public var filter: FeedFilter = .recommended
    public private(set) var items: [FeedItem] = []
    public private(set) var questions: [CommunityQuestion] = []
    public private(set) var status = SyncStatus()
    public private(set) var hasLoaded = false
    let workspace: Workspace

    public init(workspace: Workspace) { self.workspace = workspace }

    /// Runs until the screen goes away, refreshing on every local or synced change.
    public func observe() async {
        for await _ in await workspace.repository.changes() { await reload() }
    }

    public func reload() async {
        let filter = filter
        let loaded = await workspace.repository.feed(filter)
        // The user may have changed the filter while this was loading.
        guard filter == self.filter else { return }
        items = loaded
        questions = await workspace.repository.questions().filter { $0.resolvedByCardID == nil }
        status = await workspace.repository.syncStatus()
        hasLoaded = true
    }

    public func refresh() async { await workspace.repository.sync() }

    public func ask(title: String, details: String, equipment: EquipmentRef) async -> Bool {
        guard let space = await workspace.repository.mySpaces().first(where: { !$0.isPrivate }) else { return false }
        do {
            try await workspace.repository.ask(title: title, details: details, equipment: equipment, in: space.id)
            workspace.syncSoon()
            return true
        } catch { return false }
    }
}

@MainActor
@Observable
public final class SearchModel {
    public enum Scope: Hashable, Sendable { case publicCommunity, space(EntityID<Space>) }

    public var query = ""
    public var filters = SearchFilters()
    public var scope: Scope = .publicCommunity
    public private(set) var results = SearchResults.empty
    public private(set) var answer: GroundedAnswer?
    public private(set) var privateSpaces: [Space] = []
    public private(set) var brands: [String] = []
    public private(set) var hasSearched = false
    private let workspace: Workspace

    public init(workspace: Workspace) { self.workspace = workspace }

    public func prepare() async {
        privateSpaces = await workspace.repository.mySpaces().filter(\.isPrivate)
        brands = await workspace.repository.knownBrands().sorted()
    }

    /// Call from a task that is cancelled when the query changes.
    public func search() async {
        let (query, filters, scope) = (query, filters, scope)
        // Private and public knowledge are never mixed in one result list or one answer.
        let documents = await workspace.repository.documents(in: scope.viewerScope)
        let found = await Self.run(query, filters, documents)
        guard !Task.isCancelled, query == self.query, filters == self.filters, scope == self.scope else { return }
        results = found.0
        answer = found.1
        hasSearched = !query.trimmingCharacters(in: .whitespaces).isEmpty || filters != SearchFilters()
    }

    public func recordFinishedSearch() {
        guard hasSearched else { return }
        workspace.analytics.record(results.hits.isEmpty ? .searchHadNoResults : .searchPerformed)
    }

    public func card(_ id: EntityID<KnowledgeCard>) -> SearchHit? { results.hits.first { $0.id == id } }

    @concurrent
    private static func run(
        _ query: String, _ filters: SearchFilters, _ documents: [SearchDocument]
    ) async -> (SearchResults, GroundedAnswer?) {
        let results = SearchEngine(documents: documents).search(query, filters: filters)
        // One or two words is a lookup. Longer input reads as a question and gets quoted passages.
        let isQuestion = query.split(whereSeparator: \.isWhitespace).count >= 3
        return (results, isQuestion ? GroundedAnswerer().answer(query, from: documents) : nil)
    }
}

extension SearchModel.Scope {
    var viewerScope: ViewerContext.Scope {
        switch self {
        case .publicCommunity: .publicOnly
        case .space(let id): .space(id)
        }
    }
}
