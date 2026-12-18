import PhotosUI
import SwiftUI

/// Loads a stored photo through the authenticated `GET /photos/{id}/file`.
struct AuthedImage<Content: View>: View {
    let photoId: String
    @ViewBuilder var content: (UIImage) -> Content

    @Environment(APIClient.self) private var api
    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        Group {
            if let image {
                content(image)
            } else if failed {
                Image(systemName: "photo")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.secondarySystemBackground))
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.secondarySystemBackground))
            }
        }
        .task(id: photoId) { await load() }
    }

    private func load() async {
        if let cached = ImageCache.shared.image(for: photoId) {
            image = cached
            return
        }
        image = nil
        failed = false
        do {
            image = try await api.photoImage(id: photoId)
        } catch {
            failed = true
        }
    }
}

extension APIClient {
    /// A stored photo, from the cache if it was loaded before.
    func photoImage(id: String) async throws -> UIImage {
        if let cached = ImageCache.shared.image(for: id) { return cached }
        let data = try await photoData(id: id)
        guard let decoded = UIImage(data: data) else { throw APIError.network }
        ImageCache.shared.set(decoded, for: id)
        return decoded
    }
}

/// Circular cat avatar: the profile photo (framed with its crop, if any) or the name's initial.
struct CatAvatar: View {
    let cat: Cat?
    var size: CGFloat = 36
    /// Framing to show instead of the saved one.
    var crop: PhotoCrop?

    var body: some View {
        Group {
            if let cat, let photoId = cat.photoId {
                AuthedImage(photoId: photoId) { image in
                    CroppedImage(image: image, crop: crop ?? cat.photoCrop, size: size)
                }
            } else {
                ZStack {
                    Circle().fill(Color.accentColor.opacity(0.15))
                    Text(cat?.initial ?? "?")
                        .font(.system(size: size * 0.42, weight: .bold))
                        .foregroundStyle(.tint)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}

/// Fills a `size`×`size` square with the crop area of the image, or the centred image when
/// there's no crop.
struct CroppedImage: View {
    let image: UIImage
    let crop: PhotoCrop?
    let size: CGFloat

    var body: some View {
        if let crop, crop.width > 0, crop.height > 0 {
            let width = size * 100 / crop.width
            let height = size * 100 / crop.height
            Image(uiImage: image)
                .resizable()
                .frame(width: width, height: height)
                .offset(x: -crop.x / 100 * width, y: -crop.y / 100 * height)
                .frame(width: size, height: size, alignment: .topLeading)
                .clipped()
                // Clipping doesn't limit touches: without this the hidden part would catch taps.
                .contentShape(Rectangle())
        } else {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipped()
        }
    }
}

/// Square thumbnail of a stored photo; tapping opens it full screen.
struct PhotoThumbnail: View {
    let photoId: String
    var size: CGFloat = 72
    @State private var showFull = false

    var body: some View {
        AuthedImage(photoId: photoId) { image in
            Image(uiImage: image).resizable().scaledToFill()
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
        .onTapGesture { showFull = true }
        .fullScreenCover(isPresented: $showFull) {
            PhotoViewer(photoId: photoId)
        }
    }
}

struct PhotoViewer: View {
    let photoId: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            AuthedImage(photoId: photoId) { image in
                Image(uiImage: image).resizable().scaledToFit()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .toolbarBackground(.black, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
        }
    }
}

/// An image picked from the library but not uploaded yet.
struct PendingPhoto: Identifiable {
    let id = UUID()
    let data: Data
    let preview: UIImage?
    /// Profile photos only: the area to show in the avatar.
    var crop: PhotoCrop?

    /// Loads picker items, skipping any that can't be read.
    static func load(_ items: [PhotosPickerItem]) async -> [PendingPhoto] {
        var photos: [PendingPhoto] = []
        for item in items {
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let upload = APIClient.prepareUpload(data)
            else { continue }
            photos.append(PendingPhoto(data: upload, preview: UIImage(data: data)))
        }
        return photos
    }
}
