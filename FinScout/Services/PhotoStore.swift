import FinScoutCore
import ImageIO
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Catch photos on this device. Every photo is re-encoded on the way in, which drops all metadata including its GPS position.
final class PhotoStore: Sendable {
    let directory: URL
    init(directory: URL) { self.directory = directory }

    struct Imported: Sendable {
        var jpeg: Data
        /// When the camera says the photo was taken, if it says.
        var takenAt: Date?
        var problems: [PhotoQuality.Problem]
    }

    enum ImportError: Error { case unreadable }

    static func prepare(_ data: Data) throws -> Imported {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let image = downsample(source, to: 2_048) else { throw ImportError.unreadable }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.jpeg.identifier as CFString, 1, nil) else { throw ImportError.unreadable }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw ImportError.unreadable }
        return Imported(jpeg: out as Data, takenAt: captureDate(source), problems: quality(image))
    }

    /// Applies the orientation flag and limits the size without decoding the full image.
    static func downsample(_ source: CGImageSource, to pixels: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: pixels,
        ] as CFDictionary)
    }

    private static func captureDate(_ source: CGImageSource) -> Date? {
        guard let p = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any], let exif = p[kCGImagePropertyExifDictionary] as? [CFString: Any],
              let text = exif[kCGImagePropertyExifDateTimeOriginal] as? String else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        if let offset = exif[kCGImagePropertyExifOffsetTimeOriginal] as? String {
            f.dateFormat = "yyyy:MM:dd HH:mm:ssXXXXX"
            if let d = f.date(from: text + offset) { return d }
        }
        f.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return f.date(from: text)
    }

    static func quality(_ image: CGImage) -> [PhotoQuality.Problem] {
        let scale = min(1, 320 / Double(max(image.width, image.height)))
        let w = Int(Double(image.width) * scale), h = Int(Double(image.height) * scale)
        guard w > 0, h > 0 else { return [.tooSmall] }
        var pixels = [UInt8](repeating: 0, count: w * h)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let c = CGContext(data: buffer.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return drawn ? PhotoQuality.problems(pixels: pixels, width: w, height: h) : []
    }

    private func url(_ id: String) -> URL { directory.appending(path: id + ".jpg") }

    func save(_ jpeg: Data) throws -> String {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let id = UUID().uuidString
        try jpeg.write(to: url(id), options: [.atomic, .completeFileProtectionUnlessOpen])
        return id
    }
    func data(_ id: String) -> Data? { try? Data(contentsOf: url(id)) }
    func delete(_ id: String) { try? FileManager.default.removeItem(at: url(id)) }
    func deleteAll() { try? FileManager.default.removeItem(at: directory) }

    func image(_ id: String, pixels: Int) -> UIImage? {
        guard let s = CGImageSourceCreateWithURL(url(id) as CFURL, nil), let i = Self.downsample(s, to: pixels) else { return nil }
        return UIImage(cgImage: i)
    }
}

/// A catch photo at the size it is shown, loaded off the main thread.
struct CatchPhoto: View {
    @Environment(AppModel.self) private var model
    var id: String?
    var pixels = 700
    /// Shows the whole picture over a soft copy of itself, for the large view of a catch.
    var isWhole = false
    @State private var image: UIImage?
    var body: some View {
        ZStack {
            Palette.teal.opacity(0.12)
            if let image {
                if isWhole {
                    Color.clear.overlay { Image(uiImage: image).resizable().scaledToFill().blur(radius: 30, opaque: true) }.clipped()
                    Image(uiImage: image).resizable().scaledToFit()
                } else {
                    Image(uiImage: image).resizable().scaledToFill()
                }
            } else {
                Image(systemName: "fish").font(.title).foregroundStyle(Palette.teal.opacity(0.7))
            }
        }
        .clipped().contentShape(.rect)
        .task(id: id) {
            guard let id else { image = nil; return }
            let store = model.photos, pixels = pixels
            image = await Task.detached { store.image(id, pixels: pixels) }.value
        }
        .accessibilityHidden(true)
    }
}
