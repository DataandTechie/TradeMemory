import SwiftUI
import TradeMemoryCore
import TradeMemoryFeatures

struct FieldReportView: View {
    @State private var model: FieldReportModel
    @Environment(\.dismiss) private var dismiss
    private let cardID: String

    init(card: KnowledgeCard, workspace: Workspace) {
        cardID = card.id.description
        self.model = FieldReportModel(card: card, workspace: workspace)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("What happened?") {
                    ForEach(FieldOutcome.allCases) { outcome in
                        Button { model.outcome = outcome } label: {
                            HStack {
                                Label(outcome.label, systemImage: outcome.symbol)
                                Spacer()
                                if model.outcome == outcome { Image(systemName: "checkmark").foregroundStyle(Theme.accent) }
                            }
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(model.outcome == outcome ? .isSelected : [])
                    }
                }
                Section {
                    TextField("Model you worked on", text: $model.modelTested)
                        .font(.code)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                    TextField("What was different?", text: $model.note, axis: .vertical)
                        .lineLimit(3...8)
                        .accessibilityIdentifier("reportNote")
                } footer: {
                    if model.needsNote {
                        Text("Add a short note so the next technician knows why.")
                    } else {
                        Text("Leave out customer details. Your report works offline and is sent later.")
                    }
                }
                if model.outcome == .unsafeOrInaccurate {
                    Text("This puts a safety warning on the card until an expert reviews it.")
                }
                if model.failed { Text("Your report could not be saved. Try again.").foregroundStyle(Theme.disputed) }
            }
            .screenBackground()
            .navigationTitle("Field report")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save report") {
                        Task {
                            guard await model.submit() else { return }
                            FollowUpReminder.cancel(for: cardID)
                            dismiss()
                        }
                    }
                    .disabled(!model.canSubmit)
                }
            }
        }
    }
}

struct ContentReportView: View {
    let model: CardDetailModel
    @Environment(\.dismiss) private var dismiss
    @State private var reason: ContentReport.Reason = .unsafeInstructions
    @State private var details = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Reason", selection: $reason) {
                        ForEach(ContentReport.Reason.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
                Section {
                    TextField("What is wrong?", text: $details, axis: .vertical).lineLimit(3...8)
                } footer: {
                    Text("Only moderators see your name and this text. Unsafe instructions are flagged on the card right away.")
                }
            }
            .screenBackground()
            .navigationTitle("Report a problem")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Send report") { Task { if await model.report(reason, details: details) { dismiss() } } }
                }
            }
        }
    }
}
