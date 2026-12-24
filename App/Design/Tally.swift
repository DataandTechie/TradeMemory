import SwiftUI
import TradeMemoryCore

/// Tally marks, the way counts are kept on a job sheet. One stroke is one technician, so the
/// picture can never say more than the evidence does. Every fifth stroke crosses the four before it.
struct Tally: View {
    let successes: Int
    let failures: Int
    @ScaledMetric(relativeTo: .title2) private var height: CGFloat = 26
    /// Beyond this the strokes stop being countable, so the number carries on alone.
    private static let limit = 25

    var body: some View {
        HStack(spacing: height * 0.5) {
            if successes > 0 { group(successes, Theme.confirmed) }
            if failures > 0 { group(failures, Theme.disputed) }
        }
        // The counts are always written out next to the marks.
        .accessibilityHidden(true)
    }

    private func group(_ count: Int, _ color: Color) -> some View {
        let shown = min(count, Self.limit)
        return TallyShape(count: shown)
            .stroke(color, style: StrokeStyle(lineWidth: height * 0.13, lineCap: .round))
            .frame(width: TallyShape.width(for: shown, height: height), height: height)
    }
}

struct TallyShape: Shape {
    let count: Int

    static func width(for count: Int, height: CGFloat) -> CGFloat {
        let bundles = count / 5, rest = count % 5
        let gap = height * 0.32
        let bundleWidth = gap * 4.2
        return CGFloat(bundles) * bundleWidth + (rest > 0 ? CGFloat(rest) * gap : 0)
    }

    func path(in rect: CGRect) -> Path {
        let gap = rect.height * 0.32
        var path = Path()
        for index in 0..<count {
            let origin = rect.minX + CGFloat(index / 5) * gap * 4.2 + gap * 0.4
            let position = index % 5
            if position == 4 {
                path.move(to: CGPoint(x: origin - gap * 0.4, y: rect.maxY - rect.height * 0.2))
                path.addLine(to: CGPoint(x: origin + gap * 3.4, y: rect.minY + rect.height * 0.2))
            } else {
                let x = origin + CGFloat(position) * gap
                path.move(to: CGPoint(x: x, y: rect.minY))
                path.addLine(to: CGPoint(x: x, y: rect.maxY))
            }
        }
        return path
    }
}

/// A model number or error code on a tag with a punched hole, like the one wired to a machine.
struct EquipmentTag: View {
    enum Tone { case onPanel, onAccent }
    let text: String
    var tone: Tone = .onPanel

    var body: some View {
        HStack(spacing: 7) {
            Circle()
                .strokeBorder(foreground.opacity(0.7), lineWidth: 1.5)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text(verbatim: text).font(.code)
        }
        .foregroundStyle(foreground)
        .padding(.leading, 12)
        .padding(.trailing, 10)
        .padding(.vertical, 5)
        .background { TagShape().fill(tone == .onPanel ? Theme.canvas : Color.white.opacity(0.16)) }
    }

    private var foreground: Color { tone == .onPanel ? Theme.ink : .white }
}

struct TagShape: Shape {
    func path(in rect: CGRect) -> Path {
        let cut = min(10, rect.height * 0.35), corner: CGFloat = 4
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + cut, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - corner, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + corner), control: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - corner))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - corner, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + cut, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - cut))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + cut))
        path.closeSubpath()
        return path
    }
}

extension EquipmentRef {
    /// Tags for a card, skipping anything the author left empty.
    func tags(errorCode: String) -> [String] { [model, errorCode].filter { !$0.isEmpty } }
}
