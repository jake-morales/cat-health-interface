import SwiftUI

/// Sheet for logging a new vomit or editing one, including its reference photos (up to 5).
struct VomitEditorView: View {
    let vomit: Vomit?
    let onSave: (Vomit) -> Void
    let onDelete: (String) -> Void

    @Environment(APIClient.self) private var api
    @Environment(\.dismiss) private var dismiss

    /// The cat a new log is for; starts as the selected cat.
    @State private var catId: String
    @State private var timestamp: Date
    @State private var notes: String
    @State private var keptPhotoIds: [String]
    @State private var pending: [PendingPhoto] = []
    @State private var saving = false
    @State private var error: String?
    @State private var confirmDelete = false
    /// Set once a new log is created, so retrying after a photo failure doesn't log it twice.
    @State private var createdId: String?

    init(catId: String, vomit: Vomit?, onSave: @escaping (Vomit) -> Void, onDelete: @escaping (String) -> Void) {
        self.vomit = vomit
        self.onSave = onSave
        self.onDelete = onDelete
        _catId = State(initialValue: catId)
        _timestamp = State(initialValue: vomit?.timestamp ?? .now)
        _notes = State(initialValue: vomit?.notes ?? "")
        _keptPhotoIds = State(initialValue: vomit?.photoIds ?? [])
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if vomit == nil {
                        LogCatPicker(catId: $catId)
                            // Already logged for this cat if only the photos are being retried.
                            .disabled(saving || createdId != nil)
                    }
                    DatePicker("Time", selection: $timestamp, in: ...Date.now.addingTimeInterval(3600))
                }

                LogNotesSection(notes: $notes)
                LogPhotosSection(keptPhotoIds: $keptPhotoIds, pending: $pending, error: $error)

                if let error {
                    Section { Text(error).foregroundStyle(.red) }
                }

                if vomit != nil {
                    Section {
                        Button("Delete log", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(vomit == nil ? "Log a vomit" : "Edit vomit")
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
                    }
                }
            }
            .interactiveDismissDisabled(saving)
            .confirmationDialog("Delete this vomit log?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { Task { await deleteVomit() } }
            } message: {
                Text("Its photos are deleted too.")
            }
        }
    }

    private func save() async {
        saving = true
        error = nil
        defer { saving = false }

        var saved: Vomit
        do {
            if let id = vomit?.id ?? createdId {
                saved = try await api.updateVomit(id: id, timestamp: timestamp, notes: notes)
            } else {
                saved = try await api.createVomit(catId: catId, timestamp: timestamp, notes: notes)
                createdId = saved.id
            }
        } catch {
            self.error = error.localizedDescription
            return
        }

        // The log itself is saved; photo changes follow. Report failures but keep what worked.
        do {
            for removed in saved.photoIds where !keptPhotoIds.contains(removed) {
                try await api.deleteVomitPhoto(vomitId: saved.id, photoId: removed)
                saved.photoIds.removeAll { $0 == removed }
                keptPhotoIds.removeAll { $0 == removed }
            }
            if !pending.isEmpty {
                saved = try await api.addVomitPhotos(vomitId: saved.id, images: pending.map(\.data))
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

    private func deleteVomit() async {
        guard let vomit else { return }
        saving = true
        defer { saving = false }
        do {
            try await api.deleteVomit(id: vomit.id)
            onDelete(vomit.id)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
