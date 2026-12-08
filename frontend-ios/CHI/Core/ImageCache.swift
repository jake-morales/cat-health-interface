import UIKit

/// In-memory cache of decoded photos. Photo files never change (a new upload gets a new id),
/// so entries never go stale.
final class ImageCache: @unchecked Sendable {
    static let shared = ImageCache()

    private let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 200
        return cache
    }()

    func image(for id: String) -> UIImage? { cache.object(forKey: id as NSString) }

    func set(_ image: UIImage, for id: String) { cache.setObject(image, forKey: id as NSString) }

    func removeAll() { cache.removeAllObjects() }
}
