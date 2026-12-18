import SwiftUI

/// Sheet for logging a new poop or editing one, including its reference photos (up to 5).
struct PoopEditorView: View {
    let poop: Poop?
    let onSave: (Poop) -> Void
    let onDelete: (String) -> Void

    @Environment(APIClient.self) private var api
    @Environment(\.dismiss) private var dismiss

    /// The cat a new log is for; starts as the selected cat.
    @State private var catId: String
    @State private var timestamp: Date
    @State private var hardness: Hardness?
    @State private var notes: String
    @State private var keptPhotoIds: [String]
    @State private var pending: [PendingPhoto] = []
    @State private var saving = false
    @State private var error: String?
    @State private var confirmDelete = false
    /// Set once a new log is created, so retrying after a photo failure doesn't log it twice.
    @State private var createdId: String?

    init(catId: String, poop: Poop?, onSave: @escaping (Poop) -> Void, onDelete: @escaping (String) -> Void) {
        self.poop = poop
        self.onSave = onSave
        self.onDelete = onDelete
        _catId = State(initialValue: catId)
        _timestamp = State(initialValue: poop?.timestamp ?? .now)
        _hardness = State(initialValue: poop.flatMap { Hardness(rawValue: $0.hardness) })
        _notes = State(initialValue: poop?.notes ?? "")
        _keptPhotoIds = State(initialValue: poop?.photoIds ?? [])
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if poop == nil {
                        LogCatPicker(catId: $catId)
                            // Already logged for this cat if only the photos are being retried.
                            .disabled(saving || createdId != nil)
                    }
                    DatePicker("Time", selection: $timestamp, in: ...Date.now.addingTimeInterval(3600))
                }

                Section("Hardness") {
                    ForEach(Hardness.allCases) { option in
                        Button {
                            hardness = option
                        } label: {
                            HStack(spacing: 10) {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(option.color)
                                    .frame(width: 12, height: 12)
                                Text(option.label).foregroundStyle(.primary)
                                Spacer()
                                if hardness == option {
                                    Image(systemName: "checkmark").foregroundStyle(.tint)
                                }
                            }
                        }
                    }
                }

                LogNotesSection(notes: $notes)
                LogPhotosSection(keptPhotoIds: $keptPhotoIds, pending: $pending, error: $error)

                if let error {
                    Section { Text(error).foregroundStyle(.red) }
                }

                if poop != nil {
                    Section {
                        Button("Delete log", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(poop == nil ? "Log a poop" : "Edit poop")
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
                            .disabled(hardness == nil)
                    }
                }
            }
            .interactiveDismissDisabled(saving)
            .confirmationDialog("Delete this poop log?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { Task { await deletePoop() } }
            } message: {
                Text("Its photos are deleted too.")
            }
        }
    }

    private func save() async {
        guard let hardness else { return }
        saving = true
        error = nil
        defer { saving = false }

        var saved: Poop
        do {
            if let id = poop?.id ?? createdId {
                saved = try await api.updatePoop(id: id, timestamp: timestamp, hardness: hardness.rawValue, notes: notes)
            } else {
                saved = try await api.createPoop(catId: catId, timestamp: timestamp, hardness: hardness.rawValue, notes: notes)
                createdId = saved.id
            }
        } catch {
            self.error = error.localizedDescription
            return
        }

        // The log itself is saved; photo changes follow. Report failures but keep what worked.
        do {
            for removed in saved.photoIds where !keptPhotoIds.contains(removed) {
                try await api.deletePoopPhoto(poopId: saved.id, photoId: removed)
                saved.photoIds.removeAll { $0 == removed }
                keptPhotoIds.removeAll { $0 == removed }
            }
            if !pending.isEmpty {
                saved = try await api.addPoopPhotos(poopId: saved.id, images: pending.map(\.data))
                pending = []
            }
        } catch {
            onSave(saved)
            keptPhotoIds = saved.photoIds
            self.error = "Saved, but photos failed: \(error.localizedDescription)"
            return
        }
        onSave(saved)
        dismiss()
    }

    private func deletePoop() async {
        guard let poop else { return }
        saving = true
        defer { saving = false }
        do {
            try await api.deletePoop(id: poop.id)
            onDelete(poop.id)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
