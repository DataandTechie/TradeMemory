import SwiftUI

/// The visual language comes from the rating plate riveted to every machine:
/// flat panels, thin rules, condensed headings and monospaced codes.
/// Evidence is drawn as tally marks, and model numbers sit on machine tags.
/// Amber is reserved for safety and never used for decoration.
enum Theme {
    static let ink = Color("Ink")
    static let panel = Color("Panel")
    static let canvas = Color("Canvas")
    static let rule = Color("Rule")
    static let accent = Color("Petrol")
    /// The deep colour field behind white text. The same in light and dark.
    static let field = Color("Field")
    static let confirmed = Color("Confirmed")
    static let disputed = Color("Disputed")
    static let caution = Color("Caution")
    static let onCaution = Color("OnCaution")

    static let corner: CGFloat = 6
    static let gutter: CGFloat = 16
}

extension Font {
    static let plateTitle = Font.system(.title2, weight: .bold).width(.condensed)
    static let plateHeading = Font.system(.headline, weight: .semibold).width(.condensed)
    static let code = Font.system(.subheadline, design: .monospaced, weight: .medium)
}

/// A flat panel with a thin border, like an engraved plate.
struct Plate: ViewModifier {
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content
            .padding(Theme.gutter)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { RoundedRectangle(cornerRadius: Theme.corner).fill(Theme.panel) }
            .overlay {
                RoundedRectangle(cornerRadius: Theme.corner)
                    .strokeBorder(contrast == .increased ? Theme.ink : Theme.rule, lineWidth: 1)
            }
    }
}

extension View {
    func plate() -> some View { modifier(Plate()) }

    func screenBackground() -> some View {
        scrollContentBackground(.hidden).background { Theme.canvas.ignoresSafeArea() }
    }
}

struct SectionTitle: View {
    let title: LocalizedStringResource
    init(_ title: LocalizedStringResource) { self.title = title }

    var body: some View {
        Text(title)
            .font(.plateHeading)
            .foregroundStyle(Theme.ink)
            .accessibilityAddTraits(.isHeader)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, Theme.gutter)
            .foregroundStyle(Theme.panel)
            .background { RoundedRectangle(cornerRadius: Theme.corner).fill(Theme.accent) }
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
    }
}
