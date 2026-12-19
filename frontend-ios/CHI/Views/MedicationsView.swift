import SwiftUI

/// The selected cat's medications: today's dose, a calendar and a log, and which ones it takes.
struct MedicationsView: View {
    @Environment(APIClient.self) private var api
    @Environment(CatStore.self) private var catStore
    @Environment(\.scenePhase) private var scenePhase

    /// Every medication the server supports.
    @State private var medications: [Medication] = []
    /// Codes of the ones the cat takes.
    @State private var taken: Set<String> = []
    @State private var doses: [MedicationDose] = []
    /// The cat that `taken` and `doses` belong to.
    @State private var loadedCatId: String?
    /// State rather than read while drawing, so yesterday's "Given today" can't stay on screen.
    @State private var today = DateCoding.formatDay(.now)
    @State private var saving = false
    @State private var loading = false
    @State private var error: String?
    @State private var editing: EditorTarget?
    /// A dose found when logging today's, which someone else had already logged.
    @State private var alreadyGiven: MedicationDose?

    private enum EditorTarget: Identifiable {
        case new(catId: String)
        case existing(MedicationDose)

        var id: String {
            switch self {
            case .new: "new"
            case .existing(let dose): dose.id
            }
        }
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Medications")
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { CatPickerMenu() }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            if let cat = catStore.selectedCat { editing = .new(catId: cat.id) }
                        } label: {
                            Label("Log a dose", systemImage: "plus")
                        }
                        .disabled(catStore.selectedCat == nil || loadedCatId != catStore.selectedCatId)
                    }
                }
                .sheet(item: $editing) { target in
                    switch target {
                    case .new(let catId):
                        MedicationDoseEditorView(catId: catId, dose: nil, medications: medications) { saved in
                            showNew(saved)
                        } onDelete: { _ in }
                    case .existing(let dose):
                        MedicationDoseEditorView(catId: dose.catId, dose: dose, medications: medications) { saved in
                            upsert(saved)
                        } onDelete: { id in
                            doses.removeAll { $0.id == id }
                        }
                    }
                }
                .alert(
                    "Already logged today",
                    isPresented: Binding(get: { alreadyGiven != nil }, set: { if !$0 { alreadyGiven = nil } }),
                    presenting: alreadyGiven
                ) { _ in
                    Button("OK") {}
                } message: { dose in
                    Text("A dose was logged at \(time(dose)), so nothing was added. If you gave another one, log it with +.")
                }
                // Not selectedCatId: that is restored at launch, before the cats have loaded.
                .task(id: catStore.selectedCat?.id) { await load() }
                .onChange(of: scenePhase) { _, phase in
                    // It may be a new day, or another parent may have logged something.
                    guard phase == .active else { return }
                    today = DateCoding.formatDay(.now)
                    if loadedCatId != nil { Task { await load() } }
                }
                .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: DispatchQueue.main)) { _ in
                    today = DateCoding.formatDay(.now)
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        if catStore.selectedCat == nil {
            if !catStore.loaded && catStore.loading {
                ProgressView()
            } else {
                ContentUnavailableView(
                    "No cat selected",
                    systemImage: "pawprint",
                    description: Text("Add a cat in the Cats tab first.")
                )
            }
        } else if loadedCatId != catStore.selectedCatId {
            if let error, !loading {
                ContentUnavailableView {
                    Label("Couldn't load medications", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(error)
                } actions: {
                    Button("Try again") { Task { await load() } }
                }
            } else {
                ProgressView()
            }
        } else {
            List {
                if let error {
                    Text(error).foregroundStyle(.red)
                }
                // First while there's nothing else to show, then out of the way at the bottom.
                if taken.isEmpty { takenSection }
                ForEach(medications.filter(isShown)) { medication in
                    let given = doses.filter { $0.medication == medication.code }
                    Section(medication.label) {
                        VStack(alignment: .leading, spacing: 14) {
                            if taken.contains(medication.code) { todayStatus(medication, given: given) }
                            DoseCalendar(doses: given, today: today)
                                .id(loadedCatId)
                        }
                        .padding(.vertical, 4)
                    }
                }
                Section("Log") {
                    if doses.isEmpty {
                        Text("No doses logged yet").foregroundStyle(.secondary)
                    }
                    ForEach(doses) { dose in
                        Button {
                            editing = .existing(dose)
                        } label: {
                            DoseRow(dose: dose, medication: medications.first { $0.code == dose.medication })
                        }
                        .tint(.primary)
                    }
                    .onDelete { offsets in
                        let doomed = offsets.map { doses[$0] }
                        Task { for dose in doomed { await delete(dose) } }
                    }
                }
                if !taken.isEmpty { takenSection }
            }
            .refreshable { await load() }
        }
    }

    /// Which of the supported medications the cat takes.
    private var takenSection: some View {
        Section {
            ForEach(medications) { medication in
                Toggle(medication.label, isOn: Binding(
                    get: { taken.contains(medication.code) },
                    set: { on in Task { await setTaken(medication, on) } }
                ))
                .disabled(saving)
            }
        } header: {
            Text("Taken daily by \(catStore.selectedCat?.name ?? "this cat")")
        } footer: {
            Text("Turning one off keeps the doses already logged.")
        }
    }

    /// Medications the cat takes, and ones it used to take that have a history.
    private func isShown(_ medication: Medication) -> Bool {
        taken.contains(medication.code) || doses.contains { $0.medication == medication.code }
    }

    /// Doses are newest first.
    @ViewBuilder
    private func todayStatus(_ medication: Medication, given: [MedicationDose]) -> some View {
        let todays = given.filter { DateCoding.formatDay($0.timestamp) == today }
        if let last = todays.first {
            Label {
                Text(todays.count == 1 ? "Given today at \(time(last))" : "Given \(todays.count) times today, last at \(time(last))")
            } icon: {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            }
            .font(.subheadline.weight(.semibold))
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text("Due today").font(.subheadline.weight(.semibold))
                Button {
                    Task { await giveNow(medication) }
                } label: {
                    Label("Given now: \(Medication.tabletsText(1))", systemImage: "pills")
                        .frame(maxWidth: .infinity)
                        // Color.primary, not .primary: the latter is the button's tint, too pale to read.
                        .foregroundStyle(Color.primary)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .tint(.accentColor)
                .disabled(saving)
            }
        }
    }

    private func time(_ dose: MedicationDose) -> String {
        dose.timestamp.formatted(date: .omitted, time: .shortened)
    }

    private func load() async {
        guard let cat = catStore.selectedCat else {
            taken = []
            doses = []
            loadedCatId = nil
            return
        }
        loading = true
        defer { loading = false }
        do {
            async let medicationsRequest = api.medications()
            async let takenRequest = api.catMedications(catId: cat.id)
            async let dosesRequest = api.medicationDoses(catId: cat.id)
            let (allMedications, loadedTaken, loadedDoses) = try await (medicationsRequest, takenRequest, dosesRequest)
            // The selected cat may have changed while this was loading.
            guard cat.id == catStore.selectedCatId else { return }
            medications = allMedications
            taken = Set(loadedTaken)
            doses = loadedDoses
            loadedCatId = cat.id
            error = nil
        } catch {
            // A cancelled load has been replaced by a newer one, or the view has gone.
            guard !Task.isCancelled, cat.id == catStore.selectedCatId else { return }
            self.error = error.localizedDescription
        }
    }

    private func setTaken(_ medication: Medication, _ on: Bool) async {
        guard !saving, let catId = loadedCatId else { return }
        saving = true
        defer { saving = false }
        do {
            if on {
                try await api.addCatMedication(catId: catId, code: medication.code)
            } else {
                try await api.deleteCatMedication(catId: catId, code: medication.code)
            }
            guard catId == loadedCatId else { return }
            error = nil
            if on { taken.insert(medication.code) } else { taken.remove(medication.code) }
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Logs one tablet now, unless another parent has logged today's dose since the last load.
    private func giveNow(_ medication: Medication) async {
        guard !saving, let catId = loadedCatId else { return }
        saving = true
        defer { saving = false }
        let now = Date.now
        do {
            let latest = try await api.medicationDoses(catId: catId)
            guard catId == loadedCatId, catId == catStore.selectedCatId else { return }
            doses = latest
            today = DateCoding.formatDay(now)
            if let existing = latest.first(where: {
                $0.medication == medication.code && DateCoding.formatDay($0.timestamp) == today
            }) {
                alreadyGiven = existing
                return
            }
            let saved = try await api.createMedicationDose(
                catId: catId, medication: medication.code, timestamp: now, tablets: 1, notes: ""
            )
            error = nil
            upsert(saved)
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Shows a new log, switching to its cat if another one was picked in the editor.
    private func showNew(_ dose: MedicationDose) {
        if dose.catId == catStore.selectedCatId {
            upsert(dose)
        } else {
            // Changing the selection loads that cat's list, including this log.
            catStore.selectedCatId = dose.catId
        }
    }

    private func upsert(_ dose: MedicationDose) {
        guard dose.catId == catStore.selectedCatId else { return }
        doses.removeAll { $0.id == dose.id }
        doses.append(dose)
        doses.sort { $0.timestamp > $1.timestamp }
    }

    private func delete(_ dose: MedicationDose) async {
        do {
            try await api.deleteMedicationDose(id: dose.id)
            doses.removeAll { $0.id == dose.id }
        } catch {
            self.error = error.localizedDescription
        }
    }
}

private struct DoseRow: View {
    let dose: MedicationDose
    /// Nil if the server no longer lists it.
    let medication: Medication?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(dose.timestamp.formatted(date: .abbreviated, time: .shortened))
                .font(.subheadline.weight(.semibold))
            Text("\(medication?.name ?? dose.medication) · \(medication?.amount(tablets: dose.tablets) ?? Medication.tabletsText(dose.tablets))")
                .font(.footnote)
                .foregroundStyle(.secondary)
            if let notes = dose.notes {
                Text(notes).font(.footnote).lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// Month calendar of the days one medication was given. A day without a log is "not recorded",
/// never "missed": the dose may have been given without being logged.
private struct DoseCalendar: View {
    let doses: [MedicationDose]
    /// "YYYY-MM-DD" in the device's time zone.
    let today: String

    var body: some View {
        let counts = Dictionary(grouping: doses) { DateCoding.formatDay($0.timestamp) }.mapValues(\.count)

        VStack(alignment: .leading, spacing: 14) {
            MonthGrid { date, number in
                let key = DateCoding.formatDay(date)
                dayCell(date, key: key, number: number, count: counts[key] ?? 0)
            }
            HStack(spacing: 14) {
                Label("Given", systemImage: "checkmark").foregroundStyle(.green)
                Text("Plain: not recorded").foregroundStyle(.secondary)
            }
            .font(.caption)
            .labelStyle(LegendLabelStyle())
        }
    }

    private func dayCell(_ date: Date, key: String, number: Int, count: Int) -> some View {
        let future = key > today
        let status = count > 0 ? "\(count) dose\(count == 1 ? "" : "s") given" : "not recorded"
        let day = date.formatted(date: .long, time: .omitted)
        return VStack(spacing: 1) {
            Text("\(number)").font(.subheadline.weight(count > 0 ? .semibold : .regular))
            if count > 1 {
                Text("×\(count)").font(.caption2)
            } else if count == 1 {
                Image(systemName: "checkmark").font(.caption2)
            }
        }
        .foregroundStyle(future ? .tertiary : .primary)
        .frame(maxWidth: .infinity, minHeight: 44)
        .background(count > 0 ? Color.green.opacity(0.2) : .clear, in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            if key == today {
                RoundedRectangle(cornerRadius: 8).strokeBorder(Color.accentColor, lineWidth: 2)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(future ? day : "\(day), \(status)")
    }
}
