import SwiftUI

/// Sheet for logging a dose of a medication the cat takes, or editing one.
struct MedicationDoseEditorView: View {
    let dose: MedicationDose?
    /// Every supported medication.
    let medications: [Medication]
    let onSave: (MedicationDose) -> Void
    let onDelete: (String) -> Void

    @Environment(APIClient.self) private var api
    @Environment(\.dismiss) private var dismiss

    /// The cat a new dose is for; starts as the selected cat.
    @State private var catId: String
    /// The medications the cat in `catId` takes; nil until loaded. Only used for new doses.
    @State private var choices: [Medication]?
    @State private var code: String?
    @State private var timestamp: Date
    @State private var tablets: Double
    @State private var notes: String
    @State private var saving = false
    @State private var error: String?
    @State private var confirmDelete = false

    init(
        catId: String, dose: MedicationDose?, medications: [Medication],
        onSave: @escaping (MedicationDose) -> Void, onDelete: @escaping (String) -> Void
    ) {
        self.dose = dose
        self.medications = medications
        self.onSave = onSave
        self.onDelete = onDelete
        _catId = State(initialValue: catId)
        _code = State(initialValue: dose?.medication)
        _timestamp = State(initialValue: dose?.timestamp ?? .now)
        _tablets = State(initialValue: dose?.tablets ?? 1)
        _notes = State(initialValue: dose?.notes ?? "")
    }

    private var medication: Medication? { medications.first { $0.code == code } }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if dose == nil {
                        LogCatPicker(catId: $catId).disabled(saving)
                    }
                    medicationRow
                    Stepper(value: $tablets, in: 0.25...10, step: 0.25) {
                        Text(medication?.amount(tablets: tablets) ?? Medication.tabletsText(tablets))
                    }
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
                        Button("Save") { Task { await save() } }.disabled(code == nil)
                    }
                }
            }
            .interactiveDismissDisabled(saving)
            .task(id: catId) { await loadChoices() }
            .confirmationDialog("Delete this dose?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { Task { await deleteDose() } }
            }
        }
    }

    @ViewBuilder
    private var medicationRow: some View {
        if let dose {
            LabeledContent("Medication", value: medication?.label ?? dose.medication)
        } else if let choices {
            if choices.isEmpty {
                Text("This cat has no medications. Turn one on in the Meds tab first.")
                    .foregroundStyle(.secondary)
            } else if choices.count == 1 {
                LabeledContent("Medication", value: choices[0].label)
            } else {
                Picker("Medication", selection: $code) {
                    ForEach(choices) { Text($0.label).tag(Optional($0.code)) }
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
        code = nil
        error = nil
        do {
            let taken = try await api.catMedications(catId: cat)
            guard cat == catId else { return }
            let available = medications.filter { taken.contains($0.code) }
            choices = available
            code = available.first?.code
        } catch {
            guard !Task.isCancelled, cat == catId else { return }
            self.error = error.localizedDescription
        }
    }

    private func save() async {
        guard let code else { return }
        saving = true
        error = nil
        defer { saving = false }
        do {
            let saved = if let dose {
                try await api.updateMedicationDose(id: dose.id, timestamp: timestamp, tablets: tablets, notes: notes)
            } else {
                try await api.createMedicationDose(
                    catId: catId, medication: code, timestamp: timestamp, tablets: tablets, notes: notes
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
