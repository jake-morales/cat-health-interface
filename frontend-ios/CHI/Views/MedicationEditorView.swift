import SwiftUI

/// Sheet for adding a medication a cat takes daily or every few days or weeks, or changing, stopping or deleting one.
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
    @State private var repeats: Repeats
    /// Days or weeks apart, depending on `repeats`; unused when daily.
    @State private var interval: Int
    /// The first day it's due, when not daily.
    @State private var startsOn: Date
    @State private var saving = false
    @State private var error: String?
    @State private var confirmDelete = false

    private static let maxNameLength = 100

    private enum Repeats: String, CaseIterable {
        case daily = "Daily", days = "Every few days", weeks = "Every few weeks"

        /// The server takes up to 365 days.
        var range: ClosedRange<Int> { self == .weeks ? 1...52 : 2...365 }
    }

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
        let everyDays = medication?.everyDays ?? 1
        let repeats: Repeats = everyDays == 1 ? .daily : everyDays % 7 == 0 ? .weeks : .days
        _repeats = State(initialValue: repeats)
        _interval = State(initialValue: repeats == .weeks ? everyDays / 7 : repeats == .days ? everyDays : 2)
        _startsOn = State(initialValue: medication?.startsOn.flatMap(DateCoding.parseDay) ?? .now)
    }

    private var unit: String { medication?.unit ?? Dosage.unit }
    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var everyDays: Int {
        switch repeats {
        case .daily: 1
        case .days: interval
        case .weeks: interval * 7
        }
    }

    /// The first day on or after today that a dose is due.
    private var nextDue: Date {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: startsOn)
        let today = calendar.startOfDay(for: .now)
        let days = calendar.dateComponents([.day], from: start, to: today).day ?? 0
        guard days > 0 else { return start }
        let periods = (days + everyDays - 1) / everyDays
        return calendar.date(byAdding: .day, value: periods * everyDays, to: start) ?? today
    }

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

                Section {
                    Picker("Repeats", selection: $repeats) {
                        ForEach(Repeats.allCases, id: \.self) { Text($0.rawValue) }
                    }
                    if repeats != .daily {
                        Stepper(value: $interval, in: repeats.range) {
                            Text(repeats == .weeks
                                 ? "Every \(interval) week\(interval == 1 ? "" : "s")"
                                 : "Every \(interval) days")
                        }
                        DatePicker("Starting", selection: $startsOn, displayedComponents: .date)
                    }
                } header: {
                    Text("Schedule")
                } footer: {
                    if repeats != .daily {
                        let next = nextDue.formatted(date: .long, time: .omitted)
                        Text("In the checklist only on the days it\u{2019}s due, next on \(next). A dose given late doesn\u{2019}t move the schedule.")
                    }
                }
                .onChange(of: repeats) { _, repeats in
                    if !repeats.range.contains(interval) { interval = 2 }
                }

                if medication != nil {
                    Section {
                        Toggle("Still taking", isOn: $active)
                    } footer: {
                        Text("Turn off when your cat stops taking it. The doses already logged are kept.")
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
                Text("Every dose logged for it is deleted too. To keep them, turn off \u{201C}Still taking\u{201D} instead.")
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
                    id: medication.id, name: trimmedName, dosage: amount, unit: unit, active: active,
                    everyDays: everyDays, startsOn: startDay
                )
            } else {
                try await api.createMedication(
                    catId: catId, name: trimmedName, dosage: amount, unit: unit, active: active,
                    everyDays: everyDays, startsOn: startDay
                )
            }
            onSave(saved)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }

    private var startDay: String? { repeats == .daily ? nil : DateCoding.formatDay(startsOn) }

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
