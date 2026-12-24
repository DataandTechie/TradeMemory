import SwiftUI
import TradeMemoryCore
import TradeMemoryFeatures

@main
struct TradeMemoryApp: App {
    /// Nil only when protected storage could not be opened.
    private let model: AppModel?
    @State private var plans = PlanStore()

    var body: some Scene {
        WindowGroup {
            Group {
                if let model {
                    RootView(model: model)
                } else {
                    StorageFailureView()
                }
            }
            .environment(plans)
            .tint(Theme.accent)
            .task { await plans.observeTransactions() }
        }
    }

    init() {
        model = (try? CompositionRoot.makeDependencies()).map { AppModel(dependencies: $0) }
    }
}

struct RootView: View {
    let model: AppModel

    var body: some View {
        switch model.phase {
        case .launching:
            ProgressView().task { await model.start() }
        case .signedOut:
            SignInView(app: model)
        case .onboarding(let workspace):
            OnboardingView(workspace: workspace) { model.finishOnboarding() }
        case .ready(let workspace):
            MainTabs(app: model, workspace: workspace)
        case .storageFailed:
            StorageFailureView()
        }
    }
}

struct StorageFailureView: View {
    var body: some View {
        ContentUnavailableView {
            Label("Storage is unavailable", systemImage: "externaldrive.badge.exclamationmark")
        } description: {
            Text("Your saved work has not been deleted. Restart your device and open the app again.")
        }
    }
}

struct MainTabs: View {
    enum Destination: Hashable { case home, search, capture, equipment, profile }

    let app: AppModel
    let workspace: Workspace
    @Environment(\.scenePhase) private var scenePhase
    @State private var selection: Destination = .home

    var body: some View {
        TabView(selection: $selection) {
            Tab("Home", systemImage: "house", value: Destination.home) {
                HomeView(workspace: workspace, openSearch: { selection = .search }, openEquipment: { selection = .equipment })
            }
            Tab("Search", systemImage: "magnifyingglass", value: Destination.search) { SearchView(workspace: workspace) }
            Tab("Capture", systemImage: "plus.square", value: Destination.capture) { CaptureView(workspace: workspace) }
            Tab("Equipment", systemImage: "barcode.viewfinder", value: Destination.equipment) { EquipmentView(workspace: workspace) }
            Tab("Profile", systemImage: "person", value: Destination.profile) { ProfileView(app: app, workspace: workspace) }
        }
        .task { await syncWhenOnline() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await workspace.repository.sync() } }
        }
    }

    private func syncWhenOnline() async {
        for await isOnline in Connectivity.updates() where isOnline { await workspace.repository.sync() }
    }
}

extension View {
    /// Every stack that can open a card uses the same destination.
    func opensCards(in workspace: Workspace) -> some View {
        navigationDestination(for: EntityID<KnowledgeCard>.self) { CardDetailView(cardID: $0, workspace: workspace) }
    }
}
