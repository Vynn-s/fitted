import CoreImage
import UIKit
import Vision

struct CutoutResult: Sendable {
    let png: Data
    let hex: String
    let didCutOut: Bool
}

/// Removes the background from a clothing photo on-device and measures its average color.
enum Cutout {
    static func process(_ data: Data) -> CutoutResult? {
        guard let source = UIImage(data: data),
              let cg = normalized(source, maxSide: 1600).cgImage else { return nil }
        let masked = mask(cg)
        let scaled = scale(masked ?? CIImage(cgImage: cg), maxSide: 1000) // no subject found (or simulator): keep the full photo
        let ctx = CIContext()
        guard let out = ctx.createCGImage(scaled, from: scaled.extent),
              let png = UIImage(cgImage: out).pngData() else { return nil }
        // Without a cut-out the background would swamp the average, so sample the middle of the photo instead.
        let e = scaled.extent
        let sample = masked != nil ? scaled : scaled.cropped(to: e.insetBy(dx: e.width * 0.3, dy: e.height * 0.3))
        return CutoutResult(png: png, hex: averageHex(sample, ctx) ?? "#808080", didCutOut: masked != nil)
    }

    /// Bakes in EXIF orientation and downsizes so Vision sees an upright, reasonably sized image.
    private static func normalized(_ img: UIImage, maxSide: CGFloat) -> UIImage {
        let s = min(1, maxSide / max(img.size.width, img.size.height))
        let size = CGSize(width: (img.size.width * s).rounded(), height: (img.size.height * s).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            img.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    private static func mask(_ cg: CGImage) -> CIImage? {
        let handler = VNImageRequestHandler(cgImage: cg)
        let request = VNGenerateForegroundInstanceMaskRequest()
        guard (try? handler.perform([request])) != nil,
              let obs = request.results?.first,
              let buffer = try? obs.generateMaskedImage(ofInstances: obs.allInstances, from: handler,
                                                        croppedToInstancesExtent: true)
        else { return nil }
        return trimEdges(CIImage(cvPixelBuffer: buffer))
    }

    /// Vision's mask runs a few pixels past the item, leaving a halo of background: shrink it, then soften it.
    private static func trimEdges(_ img: CIImage) -> CIImage {
        let radius = max(1, max(img.extent.width, img.extent.height) / 500) // ~3px on a 1600px photo
        let alpha = img.applyingFilter("CIMorphologyMinimum", parameters: [kCIInputRadiusKey: radius])
            .applyingGaussianBlur(sigma: 1)
        return img.applyingFilter("CIBlendWithAlphaMask", parameters: [
            kCIInputBackgroundImageKey: CIImage.empty(), kCIInputMaskImageKey: alpha,
        ]).cropped(to: img.extent)
    }

    private static func scale(_ ci: CIImage, maxSide: CGFloat) -> CIImage {
        let s = min(1, maxSide / max(ci.extent.width, ci.extent.height))
        let t = ci.transformed(by: CGAffineTransform(scaleX: s, y: s))
        return t.transformed(by: CGAffineTransform(translationX: -t.extent.minX, y: -t.extent.minY))
    }

    // shortcut: plain average, so a striped shirt reads as one blended color; user can correct it in the editor.
    private static func averageHex(_ ci: CIImage, _ ctx: CIContext) -> String? {
        guard let avg = CIFilter(name: "CIAreaAverage", parameters: [
            kCIInputImageKey: ci, kCIInputExtentKey: CIVector(cgRect: ci.extent),
        ])?.outputImage else { return nil }
        var px = [UInt8](repeating: 0, count: 4)
        ctx.render(avg, toBitmap: &px, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
                   format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
        let a = Double(px[3])
        guard a > 0 else { return nil }
        // Premultiplied average divided by average alpha = mean color of the visible pixels only.
        let c = px[0..<3].map { min(255, Int((Double($0) / a * 255).rounded())) }
        return String(format: "#%02X%02X%02X", c[0], c[1], c[2])
    }
}
