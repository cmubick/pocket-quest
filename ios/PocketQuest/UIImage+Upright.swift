import UIKit

extension UIImage {
    /// A CGImage with the photo's EXIF orientation baked in, so pixels are upright.
    var uprightCGImage: CGImage? {
        if imageOrientation == .up, let cg = cgImage { return cg }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in draw(at: .zero) }.cgImage
    }
}
