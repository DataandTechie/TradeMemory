import PhotosUI
import SwiftUI
import TradeMemoryCore
import TradeMemoryFeatures

struct EquipmentView: View {
    @State private var model: EquipmentModel
    @State private var isAdding = false

    init(workspace: Workspace) { self.model = EquipmentModel(workspace: workspace) }

    var body: some View {
        NavigationStack {
            Group {
                if model.records.isEmpty {
                    ContentUnavailableView {
                        Label("No equipment yet", systemImage: "barcode.viewfinder")
                    } description: {
                        Text("Scan a rating plate to keep its history and see related cards.")
                    } actions: {
                        Button("Add equipment") { isAdding = true }.buttonStyle(.borderedProminent)
                    }
                } else {
                    List(model.records) { record in
                        NavigationLink(value: record.id) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(verbatim: record.nickname.isEmpty ? record.equipment.category : record.nickname).font(.headline)
                                Text(verbatim: "\(record.equipment.brand) \(record.equipment.model)").font(.code).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .screenBackground()
            .navigationTitle("Equipment")
            .navigationDestination(for: EntityID<EquipmentRecord>.self) { EquipmentDetailView(id: $0, model: model) }
            .opensCards(in: model.workspace)
            .toolbar {
                ToolbarItem(placement: .primaryAction) { Button("Add equipment", systemImage: "plus") { isAdding = true } }
            }
            .sheet(isPresented: $isAdding) { AddEquipmentView(model: model) }
        }
        .task { await model.observe() }
    }
}

private struct EquipmentDetailView: View {
    let id: EntityID<EquipmentRecord>
    let model: EquipmentModel
    @State private var related: [SearchDocument] = []
    @State private var repair = ""
    @State private var isConfirmingDelete = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        if let record = model.records.first(where: { $0.id == id }) {
            List {
                Section {
                    Fact("Brand") { Text(verbatim: record.equipment.brand) }
                    Fact("Model") { Text(verbatim: record.equipment.model).font(.code) }
                    if !record.serialNumber.isEmpty { Fact("Serial") { Text(verbatim: record.serialNumber).font(.code) } }
                } footer: {
                    Text("Only you can see this equipment. It is not shared or searchable.")
                }
                Section("Repair history") {
                    TextField("What did you do today?", text: $repair, axis: .vertical)
                    Button("Add to history") { Task { if await model.addRepair(repair, to: record) { repair = "" } } }
                        .disabled(repair.isEmpty)
                    ForEach(record.repairs) { item in
                        VStack(alignment: .leading) {
                            Text(verbatim: item.summary)
                            Text(item.date, format: .dateTime.year().month().day()).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
                Section("Related cards") {
                    if related.isEmpty { Text("No cards for this model yet.").foregroundStyle(.secondary) }
                    ForEach(related, id: \.card.id) { document in
                        NavigationLink(value: document.card.id) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(verbatim: document.card.content.title)
                                StandingLabel(standing: document.evidence.standing)
                            }
                        }
                    }
                }
                Button("Delete equipment", role: .destructive) { isConfirmingDelete = true }
            }
            .screenBackground()
            .navigationTitle(Text(verbatim: record.equipment.model))
            .navigationBarTitleDisplayMode(.inline)
            .task { related = await model.relatedCards(for: record) }
            .confirmationDialog("Delete this equipment and its history?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    Task {
                        await model.delete(record)
                        dismiss()
                    }
                }
            }
        }
    }
}

private struct AddEquipmentView: View {
    let model: EquipmentModel
    @Environment(\.dismiss) private var dismiss
    @State private var brand = ""
    @State private var number = ""
    @State private var serial = ""
    @State private var category = ""
    @State private var nickname = ""
    @State private var reading: ModelPlateReading?
    @State private var codes: [String] = []
    @State private var isScanning = false
    @State private var photoItem: PhotosPickerItem?
    @State private var readFailed = false
    @State private var saveFailed = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if LabelScanner.isUsable {
                        Button("Scan the label", systemImage: "camera.viewfinder") { isScanning = true }
                    }
                    PhotosPicker(selection: $photoItem, matching: .images) { Label("Read a label photo", systemImage: "photo") }
                    if readFailed { Text("No model number was found. Type it below.") }
                } footer: {
                    Text("Labels are read on this phone. The photo is not kept.")
                }
                candidates
                Section("Details") {
                    TextField("Brand", text: $brand)
                    TextField("Model number", text: $number)
                        .font(.code).textInputAutocapitalization(.characters).autocorrectionDisabled()
                        .accessibilityIdentifier("modelNumber")
                    TextField("Serial number (optional)", text: $serial)
                        .font(.code).textInputAutocapitalization(.characters).autocorrectionDisabled()
                    TextField("Category, such as Dryer", text: $category)
                    TextField("Your name for it (optional)", text: $nickname)
                }
                if saveFailed { Text("The equipment could not be saved. Try again.").foregroundStyle(Theme.disputed) }
            }
            .screenBackground()
            .navigationTitle("Add equipment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { Task { await save() } }.disabled(number.isEmpty) }
            }
            .sheet(isPresented: $isScanning) { scanner }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task {
                    await readPhoto(item)
                    photoItem = nil
                }
            }
        }
    }

    @ViewBuilder private var candidates: some View {
        if let reading, !(reading.modelCandidates.isEmpty && reading.serialCandidates.isEmpty && codes.isEmpty) {
            Section {
                ForEach(reading.modelCandidates, id: \.self) { value in
                    Button { number = value } label: { Fact("Use as model") { Text(verbatim: value).font(.code) } }
                }
                ForEach(reading.serialCandidates, id: \.self) { value in
                    Button { serial = value } label: { Fact("Use as serial") { Text(verbatim: value).font(.code) } }
                }
                ForEach(codes, id: \.self) { value in
                    Button { serial = value } label: { Fact("Barcode, use as serial") { Text(verbatim: value).font(.code) } }
                }
            } header: {
                Text("Found on the label")
            } footer: {
                if reading.needsCarefulCheck { Text("Check 0 and O, 1 and I, 5 and S, 8 and B against the label.") }
            }
        }
    }

    private var scanner: some View {
        NavigationStack {
            LabelScanner { lines, found in
                reading = ModelPlateParser.parse(lines: lines)
                codes = found
            }
            .ignoresSafeArea(edges: .bottom)
            .safeAreaInset(edge: .bottom) {
                Text(verbatim: reading?.modelCandidates.first ?? "").font(.code).padding().frame(maxWidth: .infinity).background(.bar)
            }
            .navigationTitle("Point at the label")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { isScanning = false } } }
        }
    }

    private func readPhoto(_ item: PhotosPickerItem) async {
        readFailed = false
        guard let data = try? await item.loadTransferable(type: Data.self), let lines = try? await PlateTextReader.lines(in: data) else {
            readFailed = true
            return
        }
        let result = ModelPlateParser.parse(lines: lines)
        reading = result
        readFailed = result.modelCandidates.isEmpty
    }

    private func save() async {
        let equipment = EquipmentRef(brand: brand, model: number, category: category)
        if await model.add(equipment, serial: serial, nickname: nickname) { dismiss() } else { saveFailed = true }
    }
}
