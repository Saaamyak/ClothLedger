import UIKit
import ImageIO

/// Downscales photos and encodes them as JPEG (0.7) so SwiftData stays lightweight.
enum ImageProcessing {
    static let maxDimension: CGFloat = 2048
    static let jpegQuality: CGFloat = 0.7

    /// Re-encodes picked image data (HEIC/PNG/JPEG) as a downscaled JPEG.
    static func compressedJPEG(fromImageData data: Data) -> Data? {
        guard let cgImage = downsample(data: data, maxPixelSize: maxDimension) else { return nil }
        return UIImage(cgImage: cgImage).jpegData(compressionQuality: jpegQuality)
    }

    /// Downscales a camera capture and encodes it as JPEG.
    static func compressedJPEG(from image: UIImage) -> Data? {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = min(1, maxDimension / max(size.width, size.height))
        let target = CGSize(width: floor(size.width * scale), height: floor(size.height * scale))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let rendered = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return rendered.jpegData(compressionQuality: jpegQuality)
    }

    /// Memory-friendly decode at a bounded pixel size.
    static func image(from data: Data, maxPixelSize: CGFloat) -> UIImage? {
        guard let cgImage = downsample(data: data, maxPixelSize: maxPixelSize) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    private static func downsample(data: Data, maxPixelSize: CGFloat) -> CGImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: max(1, Int(maxPixelSize))
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

/// Decoded thumbnails keyed by photo id + size.
enum ThumbnailLoader {
    private static let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 200
        return c
    }()

    static func cached(id: UUID, pixelSize: CGFloat) -> UIImage? {
        cache.object(forKey: key(id, pixelSize))
    }

    static func load(id: UUID, data: Data, pixelSize: CGFloat) async -> UIImage? {
        let k = key(id, pixelSize)
        if let hit = cache.object(forKey: k) { return hit }
        let image = await Task.detached(priority: .userInitiated) {
            ImageProcessing.image(from: data, maxPixelSize: pixelSize)
        }.value
        if let image { cache.setObject(image, forKey: k) }
        return image
    }

    private static func key(_ id: UUID, _ size: CGFloat) -> NSString {
        "\(id.uuidString)-\(Int(size))" as NSString
    }
}
