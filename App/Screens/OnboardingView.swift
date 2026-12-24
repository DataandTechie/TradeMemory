import SwiftUI
import TradeMemoryCore
import TradeMemoryFeatures

struct OnboardingView: View {
    @State private var model: OnboardingModel
    private let onFinish: @MainActor () -> Void

    init(workspace: Workspace, onFinish: @escaping @MainActor () -> Void) {
        self.onFinish = onFinish
        self.model = OnboardingModel(
            workspace: workspace, countryCode: Locale.current.region?.identifier ?? "US",
            languageCode: Locale.current.language.languageCode?.identifier ?? "en")
    }

    var body: some View {
        NavigationStack {
            Form {
                switch model.step {
                case .trade: tradeStep
                case .region: regionStep
                case .profile: profileStep
                case .rules: rulesStep
                }
                if model.saveFailed {
                    Text("Your profile could not be saved. Try again.").foregroundStyle(Theme.disputed)
                }
            }
            .screenBackground()
            .navigationTitle(title)
            .toolbar {
                if model.step != .trade {
                    ToolbarItem(placement: .cancellationAction) { Button("Back") { model.back() } }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button(model.step == .rules ? "Agree and start" : "Continue") {
                    Task { if await model.advance() { onFinish() } }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!model.canContinue)
                .padding()
                .background(.bar)
            }
        }
    }

    private var title: LocalizedStringKey {
        switch model.step {
        case .trade: "Your trade"
        case .region: "Where you work"
        case .profile: "Your profile"
        case .rules: "Safety and privacy"
        }
    }

    @ViewBuilder private var tradeStep: some View {
        Section {
            Picker("Trade", selection: $model.trade) {
                ForEach(Trade.launchTrades) { Text($0.label).tag($0) }
            }
            Picker("Skill level", selection: $model.skillLevel) {
                ForEach(SkillLevel.allCases) { Text($0.label).tag($0) }
            }
        } footer: {
            Text("More trades are planned. Skill level helps us choose what to show. It does not make you an expert to others.")
        }
        Section("What do you work on most?") {
            ForEach(OnboardingModel.categories, id: \.self) { category in
                Toggle(isOn: $model.interests[contains: category]) { Text(LocalizedStringKey(category)) }
            }
        }
    }

    @ViewBuilder private var regionStep: some View {
        Section {
            Picker("Country or region", selection: $model.countryCode) {
                ForEach(Self.countries, id: \.code) { Text(verbatim: $0.name).tag($0.code) }
            }
            Picker("Measurements", selection: $model.measurement) {
                ForEach(MeasurementPreference.allCases) { Text($0.label).tag($0) }
            }
        } footer: {
            Text("We ask for a country to show the right safety notes. We never ask for your precise location.")
        }
        Section("Languages you work in") {
            Toggle(isOn: $model.languageCodes[contains: "en"]) { Text("English") }
            Toggle(isOn: $model.languageCodes[contains: "es"]) { Text("Spanish") }
        }
    }

    @ViewBuilder private var profileStep: some View {
        Section {
            TextField("Name shown to others", text: $model.displayName)
                .textContentType(.nickname)
                .accessibilityIdentifier("displayName")
        } footer: {
            Text("This does not have to be your legal name.")
        }
        Section("Where will you share?") {
            Picker("Profile", selection: $model.visibility) {
                ForEach(ProfileVisibility.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        }
    }

    @ViewBuilder private var rulesStep: some View {
        Section("Safety") {
            Text("Community content can be wrong. It is not official, manufacturer-approved or a substitute for licensed judgment.")
            Text("Follow manufacturer documentation, local codes and licensing rules for electrical, gas and refrigerant work.")
            Toggle("I understand", isOn: $model.acceptsSafetyRules).accessibilityIdentifier("acceptSafety")
        }
        Section("Privacy and content") {
            Text("Never post customer names, addresses, phone numbers or serial numbers.")
            Text("Share only photos and text you have the right to share. Report anything unsafe.")
            Text("Private team content stays out of public search and AI answers.")
            Toggle("I agree", isOn: $model.acceptsContentRules).accessibilityIdentifier("acceptContent")
        }
    }

    private static let countries: [(code: String, name: String)] = Locale.Region.isoRegions
        .filter { $0.identifier.count == 2 && $0.subRegions.isEmpty }
        .compactMap { region in
            Locale.current.localizedString(forRegionCode: region.identifier).map { (region.identifier, $0) }
        }
        .sorted { $0.1.localizedCompare($1.1) == .orderedAscending }
}

extension Set {
    /// Lets a toggle add or remove one member through a binding.
    subscript(contains member: Element) -> Bool {
        get { contains(member) }
        set { if newValue { insert(member) } else { remove(member) } }
    }
}
