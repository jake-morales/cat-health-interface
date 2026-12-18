import SwiftUI

/// Full-screen editor for framing a profile photo: drag and pinch to choose the square area
/// shown in the avatar circle. The photo itself isn't changed; `onConfirm` gets the area.
struct PhotoCropView: View {
    let image: UIImage
    /// Framing to start from; nil starts on the centre of the photo.
    let initialCrop: PhotoCrop?
    let onConfirm: (PhotoCrop) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selection = CropSelection()

    var body: some View {
        NavigationStack {
            CropCanvas(image: image, initialCrop: initialCrop, selection: selection)
                .ignoresSafeArea(edges: .bottom)
                .background(Color.black.ignoresSafeArea())
                .overlay(alignment: .bottom) {
                    Text("Drag to move, pinch to zoom")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.8))
                        .padding(.bottom, 24)
                        .allowsHitTesting(false)
                }
                .navigationTitle("Adjust photo")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") {
                            if let crop = selection.crop { onConfirm(crop) }
                            dismiss()
                        }
                    }
                }
                .toolbarBackground(.black, for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
                .toolbarColorScheme(.dark, for: .navigationBar)
        }
    }
}

/// The framing currently on screen. Read when confirming; deliberately not observed, since it
/// changes on every scroll frame.
private final class CropSelection {
    var crop: PhotoCrop?
}

private struct CropCanvas: UIViewRepresentable {
    let image: UIImage
    let initialCrop: PhotoCrop?
    let selection: CropSelection

    func makeUIView(context: Context) -> CropCanvasView {
        CropCanvasView(image: image, crop: initialCrop, selection: selection)
    }

    func updateUIView(_ view: CropCanvasView, context: Context) {}
}

/// A scroll view inset so that the photo always covers a centred square, with everything outside
/// the circle in that square dimmed.
///
/// `UIImage.size` and `UIImageView` both account for EXIF rotation, so positions are measured on
/// the upright photo, which is what the server stores.
private final class CropCanvasView: UIView, UIScrollViewDelegate {
    private static let maxZoom: CGFloat = 4
    private static let margin: CGFloat = 16

    private let scrollView = UIScrollView()
    private let imageView: UIImageView
    private let dimming = CAShapeLayer()
    private let selection: CropSelection

    /// Side of the crop square, in points.
    private var side: CGFloat = 0
    private var laidOutSize: CGSize = .zero
    /// True while laying out, when the scroll position is temporarily meaningless.
    private var applying = false

    init(image: UIImage, crop: PhotoCrop?, selection: CropSelection) {
        imageView = UIImageView(image: image)
        self.selection = selection
        selection.crop = crop
        super.init(frame: .zero)

        scrollView.delegate = self
        scrollView.minimumZoomScale = 1
        scrollView.maximumZoomScale = Self.maxZoom
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.alwaysBounceHorizontal = true
        scrollView.alwaysBounceVertical = true
        scrollView.decelerationRate = .fast
        scrollView.addSubview(imageView)
        addSubview(scrollView)

        dimming.fillRule = .evenOdd
        dimming.fillColor = UIColor.black.withAlphaComponent(0.6).cgColor
        layer.addSublayer(dimming)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(doubleTapped))
        doubleTap.numberOfTapsRequired = 2
        scrollView.addGestureRecognizer(doubleTap)

        isAccessibilityElement = true
        accessibilityLabel = "Photo framing"
        accessibilityHint = "Swipe up or down to zoom. Scroll with three fingers to move the photo."
        accessibilityTraits = [.image, .adjustable]
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    // MARK: Layout

    override func layoutSubviews() {
        super.layoutSubviews()
        let imageSize = imageView.image?.size ?? .zero
        guard bounds.size != laidOutSize, imageSize.width > 0, imageSize.height > 0 else { return }
        let side = min(bounds.width, bounds.height) - 2 * Self.margin
        guard side > 0 else { return }
        self.side = side
        laidOutSize = bounds.size

        applying = true
        let square = CGRect(x: bounds.midX - side / 2, y: bounds.midY - side / 2, width: side, height: side)
        scrollView.zoomScale = 1
        scrollView.frame = bounds
        scrollView.contentInset = UIEdgeInsets(
            top: square.minY, left: square.minX,
            bottom: bounds.height - square.maxY, right: bounds.width - square.maxX
        )
        // At zoom 1 the photo's shorter edge exactly spans the square.
        let scale = side / min(imageSize.width, imageSize.height)
        let fitted = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        imageView.frame = CGRect(origin: .zero, size: fitted)
        scrollView.contentSize = fitted

        if let crop = selection.crop, crop.width > 0, crop.height > 0 {
            let zoom = side * 100 / crop.width / fitted.width
            scrollView.zoomScale = min(max(zoom, 1), Self.maxZoom)
            let content = scrollView.contentSize
            scrollView.contentOffset = clamped(CGPoint(
                x: crop.x / 100 * content.width - square.minX,
                y: crop.y / 100 * content.height - square.minY
            ), content: content)
        } else {
            scrollView.contentOffset = CGPoint(
                x: fitted.width / 2 - bounds.midX,
                y: fitted.height / 2 - bounds.midY
            )
        }
        applying = false
        updateSelection()

        let path = UIBezierPath(rect: bounds)
        path.append(UIBezierPath(ovalIn: square))
        dimming.frame = bounds
        dimming.path = path.cgPath
    }

    /// Keeps the crop square inside content of the given size.
    private func clamped(_ offset: CGPoint, content: CGSize) -> CGPoint {
        let inset = scrollView.contentInset
        return CGPoint(
            x: max(-inset.left, min(offset.x, content.width - side - inset.left)),
            y: max(-inset.top, min(offset.y, content.height - side - inset.top))
        )
    }

    // MARK: Selection

    private func updateSelection() {
        let content = scrollView.contentSize
        guard !applying, side > 0, content.width > 0, content.height > 0 else { return }
        // Clamped because the photo can be pulled past its edges until it bounces back.
        let width = min(side / content.width * 100, 100)
        let height = min(side / content.height * 100, 100)
        let x = (scrollView.contentOffset.x + scrollView.contentInset.left) / content.width * 100
        let y = (scrollView.contentOffset.y + scrollView.contentInset.top) / content.height * 100
        selection.crop = PhotoCrop(
            x: min(max(x, 0), 100 - width), y: min(max(y, 0), 100 - height),
            width: width, height: height
        )
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }
    func scrollViewDidScroll(_ scrollView: UIScrollView) { updateSelection() }
    func scrollViewDidZoom(_ scrollView: UIScrollView) { updateSelection() }

    // MARK: Double tap and VoiceOver

    @objc private func doubleTapped(_ gesture: UITapGestureRecognizer) {
        if scrollView.zoomScale > 1.01 {
            zoom(to: 1, around: CGPoint(x: bounds.midX, y: bounds.midY))
        } else {
            zoom(to: 2, around: gesture.location(in: self))
        }
    }

    /// Zooms, moving `point` (in this view) as close to the centre of the circle as possible.
    private func zoom(to zoom: CGFloat, around point: CGPoint) {
        let zoom = min(max(zoom, 1), Self.maxZoom)
        let target = convert(point, to: imageView)
        let content = CGSize(width: imageView.bounds.width * zoom, height: imageView.bounds.height * zoom)
        let offset = clamped(
            CGPoint(x: target.x * zoom - bounds.midX, y: target.y * zoom - bounds.midY), content: content
        )
        UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.3) {
            self.scrollView.zoomScale = zoom
            self.scrollView.contentOffset = offset
        }
        updateSelection()
    }

    override var accessibilityValue: String? {
        get { "\(Int((scrollView.zoomScale * 100).rounded()))% zoom" }
        set {}
    }

    override func accessibilityIncrement() {
        zoom(to: scrollView.zoomScale + 0.5, around: CGPoint(x: bounds.midX, y: bounds.midY))
    }

    override func accessibilityDecrement() {
        zoom(to: scrollView.zoomScale - 0.5, around: CGPoint(x: bounds.midX, y: bounds.midY))
    }

    override func accessibilityScroll(_ direction: UIAccessibilityScrollDirection) -> Bool {
        var offset = scrollView.contentOffset
        let step = side / 4
        switch direction {
        case .left: offset.x += step
        case .right: offset.x -= step
        case .up: offset.y -= step
        case .down: offset.y += step
        default: return false
        }
        offset = clamped(offset, content: scrollView.contentSize)
        guard offset != scrollView.contentOffset else { return false }
        scrollView.contentOffset = offset
        UIAccessibility.post(notification: .pageScrolled, argument: nil)
        return true
    }
}
