import SwiftUI

/// The selected cat's medications: a calendar, a checklist of the medications for the day selected
/// in it, and the medications themselves to add to or edit.
struct MedicationsView: View {
    @Environment(APIClient.self) private var api
    @Environment(CatStore.self) private var catStore
    @Environment(\.scenePhase) private var scenePhase

    /// The cat's medications, including ones it no longer takes.
    @State private var medications: [Medication] = []
    @State private var doses: [MedicationDose] = []
    /// The cat that `medications` and `doses` belong to.
    @State private var loadedCatId: String?
    /// State rather than read while drawing, so yesterday's "Given today" can't stay on screen.
    @State private var today = DateCoding.formatDay(.now)
    /// The day ("YYYY-MM-DD") that the checklist is for.
    @State private var selectedDay = DateCoding.formatDay(.now)
    /// Medications being checked off and doses being deleted.
    @State private var savingIds: Set<String> = []
    @State private var loading = false
    @State private var error: String?
    @State private var editing: EditorTarget?
    /// A dose found when checking off a medication, which someone else had already logged.
    @State private var alreadyGiven: MedicationDose?

    private enum EditorTarget: Identifiable {
        case new(catId: String, medicationId: String?, timestamp: Date)
        case existing(MedicationDose)
        case newMedication(catId: String)
        case medication(Medication)

        var id: String {
            switch self {
            case .new: "new"
            case .existing(let dose): dose.id
            case .newMedication: "new medication"
            case .medication(let medication): medication.id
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
                            if let cat = catStore.selectedCat { editing = .new(catId: cat.id, medicationId: nil, timestamp: .now) }
                        } label: {
                            Label("Log a dose", systemImage: "plus")
                        }
                        .disabled(catStore.selectedCat == nil || loadedCatId != catStore.selectedCatId)
                    }
                }
                .sheet(item: $editing) { target in
                    switch target {
                    case .new(let catId, let medicationId, let timestamp):
                        MedicationDoseEditorView(
                            catId: catId, dose: nil, medication: nil, preferredId: medicationId, timestamp: timestamp
                        ) { saved in
                            showNew(saved)
                        } onDelete: { _ in }
                    case .existing(let dose):
                        MedicationDoseEditorView(
                            catId: dose.catId, dose: dose, medication: medications.first { $0.id == dose.medicationId }
                        ) { saved in
                            // Follow the dose if it was moved to another day.
                            selectedDay = DateCoding.formatDay(saved.timestamp)
                            upsert(saved)
                        } onDelete: { id in
                            doses.removeAll { $0.id == id }
                        }
                    case .newMedication(let catId):
                        MedicationEditorView(catId: catId, medication: nil) { saved in
                            // Show the checklist it was added to.
                            if let day = saved.onceOn { selectedDay = day }
                            upsert(saved)
                        } onDelete: { _ in }
                    case .medication(let medication):
                        MedicationEditorView(catId: medication.catId, medication: medication) { saved in
                            upsert(saved)
                        } onDelete: { id in
                            medications.removeAll { $0.id == id }
                            doses.removeAll { $0.medicationId == id }
                        }
                    }
                }
                .alert(
                    "Already logged",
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
                    checkDay()
                    if loadedCatId != nil { Task { await load() } }
                }
                .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: DispatchQueue.main)) { _ in
                    checkDay()
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        if catStore.selectedCat == nil {
            if !catStore.loaded && catStore.loading {
                ProgressView()
            } else {
                NoCatView()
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
                if !takesAny { medicationsSection }
                if !medications.isEmpty {
                    Section {
                        DoseCalendar(doses: doses, today: today, selectedDay: $selectedDay)
                            .id(loadedCatId)
                            .padding(.vertical, 4)
                    }
                    checklistSection
                }
                if takesAny { medicationsSection }
            }
            .refreshable { await load() }
        }
    }

    /// A line of the checklist.
    private enum ChecklistItem: Identifiable {
        case given(MedicationDose, Medication?)
        /// Nothing logged that day.
        case open(Medication)

        var id: String {
            switch self {
            case .given(let dose, _): dose.id
            case .open(let medication): "open \(medication.id)"
            }
        }
    }

    /// The selected day's doses, and the medications the cat takes that have none, in the order the
    /// medications were added.
    private var checklist: [ChecklistItem] {
        // Doses are newest first; a day reads better from morning to evening.
        let given = doses.filter { DateCoding.formatDay($0.timestamp) == selectedDay }.reversed()
        let known = medications.flatMap { medication -> [ChecklistItem] in
            let its = given.filter { $0.medicationId == medication.id }
            if its.isEmpty { return medication.takes(on: selectedDay) ? [.open(medication)] : [] }
            return its.map { .given($0, medication) }
        }
        // Another parent may have added a medication while this was loading.
        let unknown = given.filter { dose in !medications.contains { $0.id == dose.medicationId } }
        return known + unknown.map { .given($0, nil) }
    }

    private var checklistSection: some View {
        let items = checklist
        let date = DateCoding.parseDay(selectedDay)?.formatted(date: .long, time: .omitted) ?? selectedDay
        return Section {
            if items.isEmpty {
                Text("Nothing logged").foregroundStyle(.secondary)
            }
            ForEach(items) { item in
                switch item {
                case .given(let dose, let medication):
                    ChecklistRow(
                        name: medication?.name ?? "Medication",
                        detail: "\(dose.dosageText) · \(time(dose))", notes: dose.notes,
                        checked: true, saving: savingIds.contains(dose.id)
                    ) {
                        Task { await delete(dose) }
                    } onOpen: {
                        editing = .existing(dose)
                    }
                    .swipeActions {
                        Button("Delete", role: .destructive) { Task { await delete(dose) } }
                    }
                case .open(let medication):
                    ChecklistRow(
                        name: medication.name, detail: medication.dosageText, notes: nil,
                        checked: false, saving: savingIds.contains(medication.id)
                    ) {
                        Task { await log(medication, at: selectedTime) }
                    } onOpen: {
                        editing = .new(catId: medication.catId, medicationId: medication.id, timestamp: selectedTime)
                    }
                }
            }
        } header: {
            Text(selectedDay == today ? "Today, \(date)" : date)
        } footer: {
            if !items.isEmpty {
                Text("Tap a circle to log a dose, or again to delete it. Tap a medication to edit the time, dosage or notes.")
            }
        }
    }

    /// The cat's medications, to add to or edit. Ones given only on a past day are left out: their doses are still
    /// in the checklist of that day.
    private var medicationsSection: some View {
        let listed = medications.filter { $0.onceOn.map { $0 >= today } ?? true }
        return Section {
            ForEach(listed) { medication in
                Button {
                    editing = .medication(medication)
                } label: {
                    HStack {
                        Text(medication.label)
                        Spacer()
                        Text(schedule(medication)).foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .tint(.primary)
            }
            Button {
                if let catId = loadedCatId { editing = .newMedication(catId: catId) }
            } label: {
                Label("Add medication", systemImage: "plus")
            }
        } header: {
            Text("\(catStore.selectedCat?.name ?? "This cat")'s medications")
        } footer: {
            if !listed.isEmpty { Text("Tap a medication to change or stop it.") }
        }
    }

    private func schedule(_ medication: Medication) -> String {
        guard let day = medication.onceOn else { return medication.active ? "Daily" : "Stopped" }
        if day == today { return "Today only" }
        return DateCoding.parseDay(day)?.formatted(date: .abbreviated, time: .omitted) ?? day
    }

    private var takesAny: Bool { medications.contains { $0.takes(on: today) } }

    private func time(_ dose: MedicationDose) -> String {
        dose.timestamp.formatted(date: .omitted, time: .shortened)
    }

    /// On a new day, moves "today" along and selects it.
    private func checkDay() {
        let now = DateCoding.formatDay(.now)
        guard now != today else { return }
        today = now
        selectedDay = now
    }

    private func load() async {
        guard let cat = catStore.selectedCat else {
            medications = []
            doses = []
            loadedCatId = nil
            return
        }
        loading = true
        defer { loading = false }
        do {
            async let medicationsRequest = api.medications(catId: cat.id)
            async let dosesRequest = api.medicationDoses(catId: cat.id)
            let (loadedMedications, loadedDoses) = try await (medicationsRequest, dosesRequest)
            // The selected cat may have changed while this was loading.
            guard cat.id == catStore.selectedCatId else { return }
            medications = loadedMedications
            doses = loadedDoses
            loadedCatId = cat.id
            error = nil
        } catch {
            // A cancelled load has been replaced by a newer one, or the view has gone.
            guard !Task.isCancelled, cat.id == catStore.selectedCatId else { return }
            self.error = error.localizedDescription
        }
    }

    /// The current time, on the selected day.
    private var selectedTime: Date {
        let now = Date.now
        guard selectedDay != today, let day = DateCoding.parseDay(selectedDay) else { return now }
        let time = Calendar.current.dateComponents([.hour, .minute], from: now)
        return Calendar.current.date(bySettingHour: time.hour ?? 12, minute: time.minute ?? 0, second: 0, of: day) ?? day
    }

    /// Logs the usual dosage, unless another parent has logged that day's dose since the last load.
    /// Several medications can be saving at once.
    private func log(_ medication: Medication, at timestamp: Date) async {
        guard !savingIds.contains(medication.id) else { return }
        savingIds.insert(medication.id)
        defer { savingIds.remove(medication.id) }
        do {
            let day = DateCoding.formatDay(timestamp)
            let latest = try await api.medicationDoses(catId: medication.catId)
            if let existing = latest.first(where: {
                $0.medicationId == medication.id && DateCoding.formatDay($0.timestamp) == day
            }) {
                // Only this dose is taken from the list: another medication's may have been saved since.
                upsert(existing)
                if medication.catId == catStore.selectedCatId { alreadyGiven = existing }
                return
            }
            let saved = try await api.createMedicationDose(
                medicationId: medication.id, timestamp: timestamp, dosage: medication.dosage, unit: medication.unit,
                notes: ""
            )
            error = nil
            upsert(saved)
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Shows a new log, switching to its cat if another one was picked in the editor.
    private func showNew(_ dose: MedicationDose) {
        selectedDay = DateCoding.formatDay(dose.timestamp)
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

    private func upsert(_ medication: Medication) {
        guard medication.catId == loadedCatId else { return }
        if let index = medications.firstIndex(where: { $0.id == medication.id }) {
            medications[index] = medication
        } else {
            medications.append(medication)
        }
    }

    private func delete(_ dose: MedicationDose) async {
        guard !savingIds.contains(dose.id) else { return }
        savingIds.insert(dose.id)
        defer { savingIds.remove(dose.id) }
        do {
            try await api.deleteMedicationDose(id: dose.id)
            error = nil
            doses.removeAll { $0.id == dose.id }
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// A circle that checks or unchecks a medication; the rest of the row opens it for editing.
private struct ChecklistRow: View {
    let name: String
    let detail: String
    let notes: String?
    let checked: Bool
    let saving: Bool
    let onToggle: () -> Void
    let onOpen: () -> Void

    var body: some View {
        // Both buttons need their own style: otherwise the List makes the whole row one button.
        HStack(spacing: 4) {
            Button(action: onToggle) {
                Group {
                    if saving {
                        ProgressView()
                    } else if checked {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    } else {
                        Image(systemName: "circle").foregroundStyle(.secondary)
                    }
                }
                .font(.title2)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(saving)
            .accessibilityLabel(name)
            .accessibilityValue(saving ? "Saving" : checked ? "Given" : "Not logged")
            .accessibilityHint(checked ? "Deletes this dose" : "Logs a dose")

            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.body.weight(.semibold))
                    Text(detail).font(.subheadline).foregroundStyle(.secondary)
                    if let notes {
                        Text(notes).font(.footnote).lineLimit(2)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(saving)
            .accessibilityHint("Edits the time, dosage or notes")
        }
    }
}

/// Month calendar of the days with a dose of any medication; tapping a day selects it. A day without a log is "not recorded",
/// never "missed": the dose may have been given without being logged.
private struct DoseCalendar: View {
    let doses: [MedicationDose]
    /// "YYYY-MM-DD" in the device's time zone.
    let today: String
    @Binding var selectedDay: String

    var body: some View {
        let counts = Dictionary(grouping: doses) { DateCoding.formatDay($0.timestamp) }.mapValues(\.count)

        VStack(alignment: .leading, spacing: 14) {
            MonthGrid(showing: DateCoding.parseDay(selectedDay)) { date, number in
                let key = DateCoding.formatDay(date)
                dayCell(date, key: key, number: number, count: counts[key] ?? 0)
            }
            HStack(spacing: 14) {
                Label("Dose logged", systemImage: "checkmark").foregroundStyle(.green)
                Text("Blank: nothing logged").foregroundStyle(.secondary)
            }
            .font(.caption)
            .labelStyle(LegendLabelStyle())
        }
    }

    private func dayCell(_ date: Date, key: String, number: Int, count: Int) -> some View {
        let future = key > today
        let status = count > 0 ? "\(count) dose\(count == 1 ? "" : "s") logged" : "not recorded"
        let day = date.formatted(date: .long, time: .omitted)
        return Button {
            selectedDay = key
        } label: {
            VStack(spacing: 1) {
                Text("\(number)")
                    .font(.subheadline.weight(key == today ? .bold : count > 0 ? .semibold : .regular))
                    .foregroundStyle(key == today ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.foreground))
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
                if key == selectedDay {
                    RoundedRectangle(cornerRadius: 8).strokeBorder(Color.accentColor, lineWidth: 2)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(!future)
        .accessibilityLabel(future ? day : key == today ? "Today, \(day), \(status)" : "\(day), \(status)")
        .accessibilityAddTraits(key == selectedDay ? .isSelected : [])
        .accessibilityRemoveTraits(future ? .isButton : [])
    }
}
