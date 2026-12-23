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
    var size: CGFloat = 88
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
            PhotoViewer {
                AuthedImage(photoId: photoId) { ZoomableImage(image: $0).ignoresSafeArea(edges: .bottom) }
            }
        }
    }
}

/// Square thumbnail of a photo that isn't uploaded yet; tapping opens it full screen.
struct PendingPhotoThumbnail: View {
    let photo: PendingPhoto
    var size: CGFloat = 88
    @State private var showFull = false

    var body: some View {
        Group {
            if let preview = photo.preview {
                Image(uiImage: preview).resizable().scaledToFill()
            } else {
                Image(systemName: "photo").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
        .onTapGesture { showFull = photo.preview != nil }
        .fullScreenCover(isPresented: $showFull) {
            PhotoViewer {
                if let preview = photo.preview {
                    ZoomableImage(image: preview).ignoresSafeArea(edges: .bottom)
                }
            }
        }
    }
}

/// Full-screen black frame with a Done button, around a photo.
private struct PhotoViewer<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            content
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

/// Shows the whole image; pinch or double-tap to zoom in, drag to move around.
private struct ZoomableImage: UIViewRepresentable {
    let image: UIImage

    func makeUIView(context: Context) -> ZoomableImageView { ZoomableImageView(image: image) }

    func updateUIView(_ view: ZoomableImageView, context: Context) {}
}

private final class ZoomableImageView: UIScrollView, UIScrollViewDelegate {
    private static let maxZoom: CGFloat = 5
    private static let doubleTapZoom: CGFloat = 2.5

    private let imageView: UIImageView
    private var laidOutSize: CGSize = .zero

    init(image: UIImage) {
        imageView = UIImageView(image: image)
        super.init(frame: .zero)

        delegate = self
        maximumZoomScale = Self.maxZoom
        contentInsetAdjustmentBehavior = .never
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        addSubview(imageView)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(doubleTapped))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)

        isAccessibilityElement = true
        accessibilityLabel = "Photo"
        accessibilityTraits = [.image, .supportsZoom]
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Fits the image when the view first appears and after a rotation. Scrolling also triggers
    /// layout, so an unchanged size is ignored.
    override func layoutSubviews() {
        super.layoutSubviews()
        let imageSize = imageView.image?.size ?? .zero
        guard bounds.size != laidOutSize, bounds.width > 0, bounds.height > 0,
              imageSize.width > 0, imageSize.height > 0
        else { return }
        laidOutSize = bounds.size

        zoomScale = 1
        let scale = min(bounds.width / imageSize.width, bounds.height / imageSize.height)
        let fitted = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        imageView.frame = CGRect(origin: .zero, size: fitted)
        contentSize = fitted
        centerImage()
        contentOffset = CGPoint(x: -contentInset.left, y: -contentInset.top)
    }

    /// Keeps the image centred along any edge where it's smaller than the screen.
    private func centerImage() {
        let x = max(0, (bounds.width - contentSize.width) / 2)
        let y = max(0, (bounds.height - contentSize.height) / 2)
        contentInset = UIEdgeInsets(top: y, left: x, bottom: y, right: x)
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }
    func scrollViewDidZoom(_ scrollView: UIScrollView) { centerImage() }

    @objc private func doubleTapped(_ gesture: UITapGestureRecognizer) {
        if zoomScale > 1.01 {
            zoom(to: 1, around: gesture.location(in: imageView))
        } else {
            zoom(to: Self.doubleTapZoom, around: gesture.location(in: imageView))
        }
    }

    /// Zooms, moving `point` (in the unzoomed image) as close to the centre as possible.
    private func zoom(to scale: CGFloat, around point: CGPoint) {
        let scale = min(max(scale, 1), Self.maxZoom)
        let size = CGSize(width: bounds.width / scale, height: bounds.height / scale)
        let area = CGRect(
            x: point.x - size.width / 2, y: point.y - size.height / 2,
            width: size.width, height: size.height
        )
        zoom(to: area, animated: !UIAccessibility.isReduceMotionEnabled)
    }

    // MARK: VoiceOver

    override var accessibilityValue: String? {
        get { "\(Int((zoomScale * 100).rounded()))% zoom" }
        set {}
    }

    override func accessibilityZoomIn(at point: CGPoint) -> Bool { accessibilityZoom(by: 1, at: point) }
    override func accessibilityZoomOut(at point: CGPoint) -> Bool { accessibilityZoom(by: -1, at: point) }

    /// `point` is in screen coordinates.
    private func accessibilityZoom(by step: CGFloat, at point: CGPoint) -> Bool {
        guard let window else { return false }
        let inWindow = window.convert(point, from: window.screen.coordinateSpace)
        zoom(to: zoomScale + step, around: imageView.convert(inWindow, from: window))
        return true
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
