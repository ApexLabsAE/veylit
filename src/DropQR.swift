// A one-use Android Quick Share invitation. No local HTTP server.
import AppKit
import CoreImage.CIFilterBuiltins

enum DropQR {
    static func qrImage(for url: URL, size: CGFloat) -> NSImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(url.absoluteString.utf8)
        f.correctionLevel = "M"
        guard let out = f.outputImage else { return nil }
        let scale = max(1, floor(size * 2 / out.extent.width))
        let scaled = out.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let rep = NSCIImageRep(ciImage: scaled)
        let img = NSImage(size: NSSize(width: scaled.extent.width / 2, height: scaled.extent.height / 2))
        img.addRepresentation(rep)
        return img
    }
}
