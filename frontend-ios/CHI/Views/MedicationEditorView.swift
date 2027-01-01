import SwiftUI

/// Sheet for adding a medication a cat takes daily or only today, or changing, stopping or deleting one.
struct MedicationEditorView: View {
    let catId: String
    let medication: Medication?
    let onSave: (Medication) -> Void
    let onDelete: (String) -> Void

    @Environment(APIClient.self) private var api
    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var dosage: String
    @State private var active: Bool
    /// For a new medication: given only today instead of daily.
    @State private var todayOnly = false
    @State private var saving = false
    @State private var error: String?
    @State private var confirmDelete = false

    private static let maxNameLength = 100

    init(
        catId: String, medication: Medication?,
        onSave: @escaping (Medication) -> Void, onDelete: @escaping (String) -> Void
    ) {
        self.catId = catId
        self.medication = medication
        self.onSave = onSave
        self.onDelete = onDelete
        _name = State(initialValue: medication?.name ?? "")
        _dosage = State(initialValue: medication.map { Dosage.number($0.dosage) } ?? "")
        _active = State(initialValue: medication?.active ?? true)
    }

    private var unit: String { medication?.unit ?? Dosage.unit }
    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Name") {
                        TextField("e.g. Prednisone", text: $name)
                            .multilineTextAlignment(.trailing)
                            .textInputAutocapitalization(.words)
                            .accessibilityLabel("Name")
                            .onChange(of: name) { _, text in
                                // Counted as the server counts: Unicode code points, not characters.
                                guard text.unicodeScalars.count > Self.maxNameLength else { return }
                                name = String(String.UnicodeScalarView(text.unicodeScalars.prefix(Self.maxNameLength)))
                            }
                    }
                    DosageField(dosage: $dosage, unit: unit)
                } footer: {
                    if medication != nil {
                        Text("Doses already logged keep the dosage they were logged with.")
                    }
                }

                if let medication, let day = medication.onceOn {
                    Section {
                        LabeledContent("Given only on", value: DateCoding.parseDay(day)?.formatted(date: .long, time: .omitted) ?? day)
                    }
                } else if medication != nil {
                    Section {
                        Toggle("Taken daily", isOn: $active)
                    } footer: {
                        Text("Turn off when your cat stops taking it. The doses already logged are kept.")
                    }
                } else {
                    Section {
                        Toggle("Today only", isOn: $todayOnly)
                    } footer: {
                        Text("For a medication that isn\u{2019}t daily, such as one given every 2 weeks. It\u{2019}s added to today\u{2019}s checklist only.")
                    }
                }

                if let error {
                    Section { Text(error).foregroundStyle(.red) }
                }

                if medication != nil {
                    Section {
                        Button("Delete medication", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(medication == nil ? "Add medication" : "Edit medication")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if saving {
                        ProgressView()
                    } else {
                        Button("Save") { Task { await save() } }
                            .disabled(trimmedName.isEmpty || Dosage.parse(dosage) == nil)
                    }
                }
            }
            .interactiveDismissDisabled(saving)
            .confirmationDialog("Delete this medication?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { Task { await deleteMedication() } }
            } message: {
                if medication?.onceOn != nil {
                    Text("Any dose logged for it is deleted too.")
                } else {
                    Text("Every dose logged for it is deleted too. To keep them, turn off \u{201C}Taken daily\u{201D} instead.")
                }
            }
        }
    }

    private func save() async {
        guard let amount = Dosage.parse(dosage) else { return }
        saving = true
        error = nil
        defer { saving = false }
        do {
            let saved = if let medication {
                try await api.updateMedication(
                    id: medication.id, name: trimmedName, dosage: amount, unit: unit, active: active
                )
            } else {
                try await api.createMedication(
                    catId: catId, name: trimmedName, dosage: amount, unit: unit, active: active,
                    onceOn: todayOnly ? DateCoding.formatDay(.now) : nil
                )
            }
            onSave(saved)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func deleteMedication() async {
        guard let medication else { return }
        saving = true
        defer { saving = false }
        do {
            try await api.deleteMedication(id: medication.id)
            onDelete(medication.id)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// A typed amount followed by its unit. Read the amount with `Dosage.parse`.
struct DosageField: View {
    @Binding var dosage: String
    let unit: String

    var body: some View {
        LabeledContent("Dosage") {
            HStack(spacing: 6) {
                TextField("e.g. 5", text: $dosage)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .accessibilityLabel("Dosage in \(unit)")
                Text(unit).accessibilityHidden(true)
            }
        }
    }
}
