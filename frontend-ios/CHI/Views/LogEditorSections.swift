import PhotosUI
import SwiftUI

/// Which cat a new log is for. Hidden when there's only one to choose from.
struct LogCatPicker: View {
    @Binding var catId: String

    @Environment(CatStore.self) private var catStore

    var body: some View {
        if catStore.cats.count > 1 {
            Picker("Cat", selection: $catId) {
                ForEach(catStore.cats) { cat in
                    Text(cat.name).tag(cat.id)
                }
            }
        }
    }
}

/// Optional notes, in the poop, vomit and medication editors.
struct LogNotesSection: View {
    @Binding var notes: String

    var body: some View {
        Section("Notes") {
            TextField("Optional", text: $notes, axis: .vertical)
                .lineLimit(3...8)
                .accessibilityLabel("Notes")
                .onChange(of: notes) { _, text in
                    // Counted as the server counts: Unicode code points, not characters.
                    guard text.unicodeScalars.count > APIClient.maxNotesLength else { return }
                    notes = String(String.UnicodeScalarView(text.unicodeScalars.prefix(APIClient.maxNotesLength)))
                }
        }
    }
}

/// Reference photos (up to 5) in the poop and vomit editors: stored ones that can be removed,
/// and new ones from the library or camera that the editor uploads when it saves.
struct LogPhotosSection: View {
    @Binding var keptPhotoIds: [String]
    @Binding var pending: [PendingPhoto]
    @Binding var error: String?

    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showCamera = false

    private var photoCount: Int { keptPhotoIds.count + pending.count }
    private var remainingPhotos: Int { max(0, APIClient.maxLogPhotos - photoCount) }

    var body: some View {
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
            .onChange(of: pickerItems) { _, items in
                guard !items.isEmpty else { return }
                Task {
                    let loaded = await PendingPhoto.load(items)
                    pending.append(contentsOf: loaded.prefix(remainingPhotos))
                    if loaded.count < items.count { error = "Some photos couldn't be read" }
                    pickerItems = []
                }
            }
            if CameraView.isAvailable {
                Button {
                    showCamera = true
                } label: {
                    Label("Take photo", systemImage: "camera")
                }
                .disabled(remainingPhotos == 0)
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
            }
        } header: {
            Text("Photos")
        } footer: {
            Text("Up to \(APIClient.maxLogPhotos) reference photos.")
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
}
