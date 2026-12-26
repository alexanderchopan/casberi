import Foundation
import UIKit
import ImageIO

/// A picture brought to the app's one stored size, for a note's attachment.
enum ImportMedia {

    /// A 480pt / q0.7 JPEG for bytes already in hand, the size and quality
    /// every `previewImageData` writer here uses. Decoded off the main actor.
    static func thumbnail(data: Data) async -> Data? {
        await Task.detached(priority: .utility) { () -> Data? in
            guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
            let opts: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 480,
                kCGImageSourceCreateThumbnailWithTransform: true,
            ]
            guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary)
            else { return nil }
            return UIImage(cgImage: cg).jpegData(compressionQuality: 0.7)
        }.value
    }
}
