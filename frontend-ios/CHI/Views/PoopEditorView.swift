import PhotosUI
import SwiftUI

/// Sheet for logging a new poop or editing one, including its reference photos (up to 5).
struct PoopEditorView: View {
    let catId: String
    let poop: Poop?
    let onSave: (Poop) -> Void
    let onDelete: (String) -> Void

    @Environment(APIClient.self) private var api
    @Environment(\.dismiss) private var dismiss

    @State private var timestamp: Date
    @State private var hardness: Hardness?
    @State private var keptPhotoIds: [String]
    @State private var pending: [PendingPhoto] = []
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showCamera = false
    @State private var saving = false
    @State private var error: String?
    @State private var confirmDelete = false
    /// Set once a new log is created, so retrying after a photo failure doesn't log it twice.
    @State private var createdId: String?

    init(catId: String, poop: Poop?, onSave: @escaping (Poop) -> Void, onDelete: @escaping (String) -> Void) {
        self.catId = catId
        self.poop = poop
        self.onSave = onSave
        self.onDelete = onDelete
        _timestamp = State(initialValue: poop?.timestamp ?? .now)
        _hardness = State(initialValue: poop.flatMap { Hardness(rawValue: $0.hardness) })
        _keptPhotoIds = State(initialValue: poop?.photoIds ?? [])
    }

    private var photoCount: Int { keptPhotoIds.count + pending.count }
    private var remainingPhotos: Int { max(0, APIClient.maxPoopPhotos - photoCount) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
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

                Section {
                    if photoCount > 0 {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(keptPhotoIds, id: \.self) { id in
                                    PhotoThumbnail(photoId: id)
                                        .overlay(alignment: .topTrailing) {
                                            removeButton { keptPhotoIds.removeAll { $0 == id } }
                                        }
                                }
                                ForEach(pending) { photo in
                                    Group {
                                        if let preview = photo.preview {
                                            Image(uiImage: preview).resizable().scaledToFill()
                                        } else {
                                            Image(systemName: "photo").frame(maxWidth: .infinity, maxHeight: .infinity)
                                        }
                                    }
                                    .frame(width: 72, height: 72)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                    .overlay(alignment: .topTrailing) {
                                        removeButton { pending.removeAll { $0.id == photo.id } }
                                    }
                                }
                            }
                            .padding(.vertical, 6)
                        }
                    }
                    PhotosPicker(
                        selection: $pickerItems,
                        maxSelectionCount: max(1, remainingPhotos),
                        matching: .images
                    ) {
                        Label("Add photos", systemImage: "photo.badge.plus")
                    }
                    .disabled(remainingPhotos == 0)
                    if CameraView.isAvailable {
                        Button {
                            showCamera = true
                        } label: {
                            Label("Take photo", systemImage: "camera")
                        }
                        .disabled(remainingPhotos == 0)
                    }
                } header: {
                    Text("Photos")
                } footer: {
                    Text("Up to \(APIClient.maxPoopPhotos) reference photos.")
                }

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
            .onChange(of: pickerItems) { _, items in
                guard !items.isEmpty else { return }
                Task {
                    let loaded = await PendingPhoto.load(items)
                    pending.append(contentsOf: loaded.prefix(remainingPhotos))
                    if loaded.count < items.count { error = "Some photos couldn't be read" }
                    pickerItems = []
                }
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraView { data in
                    guard remainingPhotos > 0 else { return }
                    if let upload = APIClient.prepareUpload(data) {
                        pending.append(PendingPhoto(data: upload, preview: UIImage(data: data)))
                    } else {
                        error = "That photo couldn't be read"
                    }
                }
            }
            .confirmationDialog("Delete this poop log?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { Task { await deletePoop() } }
            } message: {
                Text("Its photos are deleted too.")
            }
        }
    }

    private func removeButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "xmark.circle.fill")
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, .black.opacity(0.6))
                .font(.title3)
        }
        .buttonStyle(.plain)
        .padding(3)
    }

    private func save() async {
        guard let hardness else { return }
        saving = true
        error = nil
        defer { saving = false }

        var saved: Poop
        do {
            if let id = poop?.id ?? createdId {
                saved = try await api.updatePoop(id: id, timestamp: timestamp, hardness: hardness.rawValue)
            } else {
                saved = try await api.createPoop(catId: catId, timestamp: timestamp, hardness: hardness.rawValue)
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
