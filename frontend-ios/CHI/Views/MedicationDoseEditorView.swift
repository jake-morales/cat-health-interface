import SwiftUI

/// Sheet for logging a dose of a medication the cat takes, or editing one.
struct MedicationDoseEditorView: View {
    let dose: MedicationDose?
    /// The medication of the dose being edited.
    let medication: Medication?
    /// The medication to start a new dose with; nil for the cat's first.
    let preferredId: String?
    let onSave: (MedicationDose) -> Void
    let onDelete: (String) -> Void

    @Environment(APIClient.self) private var api
    @Environment(\.dismiss) private var dismiss

    /// The cat a new dose is for; starts as the selected cat.
    @State private var catId: String
    /// The medications the cat in `catId` takes on the dose's day; nil until loaded. Only used for new doses.
    @State private var choices: [Medication]?
    @State private var medicationId: String?
    @State private var timestamp: Date
    @State private var dosage: String
    @State private var notes: String
    @State private var saving = false
    @State private var error: String?
    @State private var confirmDelete = false

    init(
        catId: String, dose: MedicationDose?, medication: Medication?, preferredId: String? = nil, timestamp: Date = .now,
        onSave: @escaping (MedicationDose) -> Void, onDelete: @escaping (String) -> Void
    ) {
        self.dose = dose
        self.medication = medication
        self.preferredId = preferredId
        self.onSave = onSave
        self.onDelete = onDelete
        _catId = State(initialValue: catId)
        _medicationId = State(initialValue: dose?.medicationId)
        _timestamp = State(initialValue: dose?.timestamp ?? timestamp)
        _dosage = State(initialValue: dose.map { Dosage.number($0.dosage) } ?? "")
        _notes = State(initialValue: dose?.notes ?? "")
    }

    private var chosen: Medication? { choices?.first { $0.id == medicationId } }
    private var unit: String { dose?.unit ?? chosen?.unit ?? Dosage.unit }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if dose == nil {
                        LogCatPicker(catId: $catId).disabled(saving)
                    }
                    medicationRow
                    DosageField(dosage: $dosage, unit: unit)
                    DatePicker("Time", selection: $timestamp, in: ...Date.now.addingTimeInterval(3600))
                }

                LogNotesSection(notes: $notes)

                if let error {
                    Section { Text(error).foregroundStyle(.red) }
                }

                if dose != nil {
                    Section {
                        Button("Delete log", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(dose == nil ? "Log a dose" : "Edit dose")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if saving {
                        ProgressView()
                    } else {
                        Button("Save") { Task { await save() } }.disabled(medicationId == nil || Dosage.parse(dosage) == nil)
                    }
                }
            }
            .interactiveDismissDisabled(saving)
            .task(id: catId) { await loadChoices() }
            .onChange(of: medicationId) {
                // Start from the chosen medication's usual dosage.
                if let chosen { dosage = Dosage.number(chosen.dosage) }
            }
            .confirmationDialog("Delete this dose?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { Task { await deleteDose() } }
            }
        }
    }

    @ViewBuilder
    private var medicationRow: some View {
        if dose != nil {
            LabeledContent("Medication", value: medication?.name ?? "Medication")
        } else if let choices {
            if choices.isEmpty {
                Text("This cat isn't taking any medications. Add one in the Meds tab first.")
                    .foregroundStyle(.secondary)
            } else if choices.count == 1 {
                LabeledContent("Medication", value: choices[0].label)
            } else {
                Picker("Medication", selection: $medicationId) {
                    ForEach(choices) { Text($0.label).tag(Optional($0.id)) }
                }
            }
        } else if error == nil {
            LabeledContent("Medication") { ProgressView() }
        } else {
            Button("Reload medications") { Task { await loadChoices() } }
        }
    }

    private func loadChoices() async {
        guard dose == nil else { return }
        let cat = catId
        choices = nil
        medicationId = nil
        error = nil
        do {
            let day = DateCoding.formatDay(timestamp)
            let taken = try await api.medications(catId: cat).filter { $0.takes(on: day) }
            guard cat == catId else { return }
            choices = taken
            medicationId = (taken.first { $0.id == preferredId } ?? taken.first)?.id
        } catch {
            guard !Task.isCancelled, cat == catId else { return }
            self.error = error.localizedDescription
        }
    }

    private func save() async {
        guard let medicationId, let amount = Dosage.parse(dosage) else { return }
        saving = true
        error = nil
        defer { saving = false }
        do {
            let saved = if let dose {
                try await api.updateMedicationDose(id: dose.id, timestamp: timestamp, dosage: amount, unit: unit, notes: notes)
            } else {
                try await api.createMedicationDose(
                    medicationId: medicationId, timestamp: timestamp, dosage: amount, unit: unit, notes: notes
                )
            }
            onSave(saved)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func deleteDose() async {
        guard let dose else { return }
        saving = true
        defer { saving = false }
        do {
            try await api.deleteMedicationDose(id: dose.id)
            onDelete(dose.id)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
