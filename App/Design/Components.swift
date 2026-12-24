import SwiftUI
import TradeMemoryCore

/// The signature element: evidence stated as counts and dates, never as a score.
struct EvidencePlate: View {
    let evidence: EvidenceSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            StandingLabel(standing: evidence.standing)
            if evidence.successfulTechnicians + evidence.unsuccessfulTechnicians > 0 {
                Tally(successes: evidence.successfulTechnicians, failures: evidence.unsuccessfulTechnicians)
                    .padding(.vertical, 4)
            }
            if evidence.counts.isEmpty {
                Text("No independent technician has reported a result on this version.")
                    .foregroundStyle(.secondary)
            }
            ForEach(evidence.counts, id: \.outcome) { item in
                HStack(alignment: .firstTextBaseline) {
                    Label(item.outcome.label, systemImage: item.outcome.symbol)
                    Spacer()
                    Text(item.technicians, format: .number).font(.code)
                }
                .accessibilityElement(children: .combine)
            }
            Divider()
            if let date = evidence.lastSuccessAt {
                Fact("Last success") { Text(date, format: .dateTime.year().month().day()) }
            }
            if !evidence.modelsTested.isEmpty {
                Fact("Models tested") { Text(evidence.modelsTested, format: .list(type: .and)).font(.code) }
            }
            Fact("Expert review") {
                if let date = evidence.expertReviewedAt {
                    Text(date, format: .dateTime.year().month().day())
                } else {
                    Text("Not reviewed")
                }
            }
            if evidence.correctionCount > 0 {
                Fact("Corrections") { Text(evidence.correctionCount, format: .number) }
            }
            if evidence.earlierVersionReports > 0 {
                Text("Reports on earlier versions, not counted here: \(evidence.earlierVersionReports)")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if evidence.authorReportedSuccess {
                Text("The author also reported success. That is not counted as independent.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .plate()
    }
}

struct Fact<Value: View>: View {
    let name: LocalizedStringResource
    let value: Value

    init(_ name: LocalizedStringResource, @ViewBuilder value: () -> Value) {
        self.name = name
        self.value = value()
    }

    var body: some View {
        // Falls back to two lines at large text sizes instead of truncating.
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                Text(name).foregroundStyle(.secondary)
                Spacer(minLength: 12)
                value
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(name).foregroundStyle(.secondary)
                value
            }
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }
}

struct StandingLabel: View {
    let standing: EvidenceSummary.Standing

    var body: some View {
        if standing == .safetyConcern {
            Label(standing.label, systemImage: standing.symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.onCaution)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background { RoundedRectangle(cornerRadius: Theme.corner).fill(Theme.caution) }
        } else {
            Label(standing.label, systemImage: standing.symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(standing.tint)
        }
    }
}

struct WarningPlate: View {
    let warning: SafetyWarning

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: warning.hazard.symbol).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(warning.hazard.label).font(.headline)
                Text(verbatim: warning.text)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.onCaution)
        .padding(Theme.gutter)
        .background { RoundedRectangle(cornerRadius: Theme.corner).fill(Theme.caution) }
        .accessibilityElement(children: .combine)
    }
}

struct Disclaimer: View {
    var needsQualifiedPerson = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Community content is not official or manufacturer-approved. It does not replace licensed professional judgment.")
            if needsQualifiedPerson {
                Text("Check the manufacturer's documentation. Electrical, gas and refrigerant work needs a qualified person.")
                    .fontWeight(.semibold)
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
    }
}

struct CardRow: View {
    let card: KnowledgeCard
    let evidence: EvidenceSummary
    var note: LocalizedStringResource?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let note {
                Text(note).font(.caption).foregroundStyle(.secondary)
            }
            Text(verbatim: card.content.title)
                .font(.plateTitle)
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.leading)
            HStack(spacing: 8) {
                Text(verbatim: card.content.equipment.brand).font(.subheadline).foregroundStyle(.secondary)
                ForEach(card.content.equipment.tags(errorCode: card.content.errorCode), id: \.self) { EquipmentTag(text: $0) }
            }
            HStack {
                StandingLabel(standing: evidence.standing)
                Spacer(minLength: 8)
                if evidence.standing != .safetyConcern {
                    Tally(successes: evidence.successfulTechnicians, failures: evidence.unsuccessfulTechnicians)
                }
            }
            .padding(.top, 4)
            if !card.content.failedAttempts.isEmpty {
                Label("Includes what did not work", systemImage: "arrow.uturn.backward")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if card.status != .published {
                Text(card.status.label).font(.footnote.weight(.semibold)).foregroundStyle(Theme.accent)
            }
        }
        .plate()
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

struct NumberedList: View {
    let items: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, text in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(index + 1, format: .number)
                        .font(.code)
                        .foregroundStyle(Theme.accent)
                    Text(verbatim: text)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}
