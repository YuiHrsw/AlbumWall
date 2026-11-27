import AppKit
import AVFoundation
import CoreGraphics
import ImageIO
import iTunesLibrary

struct ArtworkLoadResult {
    let images: [CGImage]
    let statusMessage: String
    let isFallback: Bool
}

final class ArtworkProvider {
    private static let targetSize: Int = 512
    private static let maxImages: Int = 250

    private static let supportedImageExtensions: Set<String> = [
        "jpg", "jpeg", "png", "webp", "heic", "heif", "tiff", "tif", "bmp"
    ]

    private static let supportedAudioExtensions: Set<String> = [
        "mp3", "m4a", "aac", "flac", "aiff", "aif", "wav"
    ]

    static func loadArtworks(
        source: ArtworkSourceType,
        folderPath: String?,
        completion: @escaping (ArtworkLoadResult) -> Void
    ) {
        DispatchQueue.global(qos: .userInitiated).async {
            let result: ArtworkLoadResult
            switch source {
            case .appleMusic:
                result = loadFromAppleMusic()
            case .localFolder:
                if let path = folderPath {
                    result = loadFromFolder(URL(fileURLWithPath: path))
                } else {
                    result = ArtworkLoadResult(
                        images: generateDemoArtworks(count: 36),
                        statusMessage: "未选择文件夹，已显示内置封面",
                        isFallback: true
                    )
                }
            case .builtInDemo:
                result = ArtworkLoadResult(
                    images: generateDemoArtworks(count: 36),
                    statusMessage: "内置艺术封面 (36 张)",
                    isFallback: false
                )
            }

            DispatchQueue.main.async {
                completion(result)
            }
        }
    }

    // MARK: - Apple Music Library

    private static func loadFromAppleMusic() -> ArtworkLoadResult {
        do {
            let library = try ITLibrary(apiVersion: "1.0")
            var seenAlbums = Set<String>()
            var images: [CGImage] = []

            let shuffledItems = library.allMediaItems.shuffled()
            for item in shuffledItems {
                if images.count >= maxImages { break }
                guard item.hasArtworkAvailable, let artwork = item.artwork else { continue }

                let albumTitle = item.album.title ?? item.title
                let artistName = item.artist?.name ?? ""
                let dedupKey = "\(albumTitle)||\(artistName)"
                if seenAlbums.contains(dedupKey) { continue }

                if let data = artwork.imageData,
                   let square = loadAndSquareCropImage(data: data, size: targetSize) {
                    seenAlbums.insert(dedupKey)
                    images.append(square)
                } else if let nsImage = artwork.image,
                          let square = squareCropAndResize(nsImage: nsImage, size: targetSize) {
                    seenAlbums.insert(dedupKey)
                    images.append(square)
                }
            }

            if images.isEmpty {
                return ArtworkLoadResult(
                    images: generateDemoArtworks(count: 36),
                    statusMessage: "Apple Music 曲库无本地封面，已回退到内置封面",
                    isFallback: true
                )
            }

            return ArtworkLoadResult(
                images: images.shuffled(),
                statusMessage: "Apple Music 曲库 (\(images.count) 张)",
                isFallback: false
            )
        } catch {
            return ArtworkLoadResult(
                images: generateDemoArtworks(count: 36),
                statusMessage: "无法读取 Apple Music 曲库，已回退到内置封面",
                isFallback: true
            )
        }
    }

    // MARK: - Local Folder (Images + Embedded Audio Art)

    private static func loadFromFolder(_ url: URL) -> ArtworkLoadResult {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return ArtworkLoadResult(
                images: generateDemoArtworks(count: 36),
                statusMessage: "无法读取文件夹，已回退到内置封面",
                isFallback: true
            )
        }

        var imageURLs: [URL] = []
        var audioURLs: [URL] = []

        for case let fileURL as URL in enumerator {
            let ext = fileURL.pathExtension.lowercased()
            if supportedImageExtensions.contains(ext) {
                imageURLs.append(fileURL)
            } else if supportedAudioExtensions.contains(ext) {
                audioURLs.append(fileURL)
            }
        }

        imageURLs.shuffle()
        audioURLs.shuffle()

        var images: [CGImage] = []
        var seenHashes = Set<Int>()

        for imgURL in imageURLs {
            if images.count >= maxImages { break }
            if let cg = loadAndSquareCropImage(at: imgURL, size: targetSize) {
                images.append(cg)
            }
        }

        // Also extract embedded album art from audio files if available
        if images.count < maxImages {
            for audioURL in audioURLs {
                if images.count >= maxImages { break }
                if let data = extractAudioArtworkData(from: audioURL) {
                    let hash = data.hashValue
                    if seenHashes.contains(hash) { continue }
                    if let cg = loadAndSquareCropImage(data: data, size: targetSize) {
                        seenHashes.insert(hash)
                        images.append(cg)
                    }
                }
            }
        }

        if images.isEmpty {
            return ArtworkLoadResult(
                images: generateDemoArtworks(count: 36),
                statusMessage: "文件夹内未找到图片或音频封面，已显示内置封面",
                isFallback: true
            )
        }

        let folderName = url.lastPathComponent
        return ArtworkLoadResult(
            images: images.shuffled(),
            statusMessage: "\(folderName) (\(images.count) 张)",
            isFallback: false
        )
    }

    private static func extractAudioArtworkData(from url: URL) -> Data? {
        let asset = AVURLAsset(url: url)
        for item in asset.commonMetadata {
            if item.commonKey == .commonKeyArtwork, let data = item.dataValue {
                return data
            }
        }
        return nil
    }

    // MARK: - Image Processing

    private static func loadAndSquareCropImage(at url: URL, size: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return thumbnailSquareCrop(from: source, size: size)
    }

    private static func loadAndSquareCropImage(data: Data, size: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return thumbnailSquareCrop(from: source, size: size)
    }

    private static func thumbnailSquareCrop(from source: CGImageSource, size: Int) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: size * 2
        ]
        guard let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return squareCropAndResize(cgImage: thumb, size: size)
    }

    private static func squareCropAndResize(nsImage: NSImage, size: Int) -> CGImage? {
        var rect = NSRect(origin: .zero, size: nsImage.size)
        guard let cg = nsImage.cgImage(forProposedRect: &rect, context: nil, hints: nil) else {
            return nil
        }
        return squareCropAndResize(cgImage: cg, size: size)
    }

    private static func squareCropAndResize(cgImage: CGImage, size: Int) -> CGImage? {
        let w = cgImage.width
        let h = cgImage.height
        guard w > 0 && h > 0 else { return nil }

        let side = min(w, h)
        let cropRect = CGRect(
            x: (w - side) / 2,
            y: (h - side) / 2,
            width: side,
            height: side
        )

        guard let cropped = cgImage.cropping(to: cropRect) else { return nil }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return cropped
        }

        ctx.interpolationQuality = .high
        ctx.draw(cropped, in: CGRect(x: 0, y: 0, width: size, height: size))
        return ctx.makeImage()
    }

    // MARK: - Built-in Generative Album Covers

    private static func generateDemoArtworks(count: Int) -> [CGImage] {
        // Curated modern album-art palettes (bg1, bg2, accent1, accent2)
        let palettes: [(NSColor, NSColor, NSColor, NSColor)] = [
            (hex(0x141E30), hex(0x243B55), hex(0xF2994A), hex(0xF2C94C)),
            (hex(0x2B1055), hex(0x7597DE), hex(0xFF6CAB), hex(0xFFE53B)),
            (hex(0x0F2027), hex(0x2C5364), hex(0x00F5A0), hex(0x00D9F5)),
            (hex(0x3A1C71), hex(0xD76D77), hex(0xFFAF7B), hex(0xFFF3E2)),
            (hex(0x1A1A2E), hex(0x16213E), hex(0xE94560), hex(0xF5F5F5)),
            (hex(0x232526), hex(0x414345), hex(0xD4AF37), hex(0xF7E7CE)),
            (hex(0x134E5E), hex(0x71B280), hex(0xF8FFAE), hex(0x2C3E50)),
            (hex(0x42275A), hex(0x734B6D), hex(0xF4E2D8), hex(0xE85D75)),
            (hex(0x1D2B64), hex(0xF8CDDA), hex(0xFF5F6D), hex(0xFFC371)),
            (hex(0x000428), hex(0x004E92), hex(0x43C6AC), hex(0xF8FFAE)),
            (hex(0x3E5151), hex(0xDECBA4), hex(0xC0392B), hex(0x1E272E)),
            (hex(0x200122), hex(0x6F0000), hex(0xFF9A9E), hex(0xFAD0C4)),
            (hex(0x114357), hex(0xF29492), hex(0xFCEABB), hex(0x2B5876)),
            (hex(0x2C3E50), hex(0xFD746C), hex(0xFF9068), hex(0xECF0F1)),
            (hex(0x0B486B), hex(0xF56217), hex(0xFFE259), hex(0x1A2980)),
            (hex(0x1F1C2C), hex(0x928DAB), hex(0xE0C3FC), hex(0x8EC5FC)),
            (hex(0x16222A), hex(0x3A6073), hex(0xE65C00), hex(0xF9D423)),
            (hex(0x283048), hex(0x859398), hex(0xFF4E50), hex(0xF9D423))
        ]

        var result: [CGImage] = []
        let size = targetSize

        for i in 0..<count {
            let palette = palettes[i % palettes.count]
            let motif = i % 6
            if let img = renderArtwork(size: size, palette: palette, motif: motif, seed: i) {
                result.append(img)
            }
        }
        return result
    }

    private static func renderArtwork(
        size: Int,
        palette: (NSColor, NSColor, NSColor, NSColor),
        motif: Int,
        seed: Int
    ) -> CGImage? {
        let s = CGFloat(size)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        // Background gradient
        let colors = [palette.0.cgColor, palette.1.cgColor] as CFArray
        if let grad = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 1.0]) {
            let angle = CGFloat((seed * 47) % 360) * .pi / 180.0
            let start = CGPoint(x: s * 0.5 - cos(angle) * s * 0.7, y: s * 0.5 - sin(angle) * s * 0.7)
            let end = CGPoint(x: s * 0.5 + cos(angle) * s * 0.7, y: s * 0.5 + sin(angle) * s * 0.7)
            ctx.drawLinearGradient(grad, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }

        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)

        switch motif {
        case 0:
            // Vinyl record motif
            let center = CGPoint(x: s * 0.5, y: s * 0.5)
            ctx.setFillColor(NSColor.black.withAlphaComponent(0.75).cgColor)
            ctx.fillEllipse(in: CGRect(x: s * 0.14, y: s * 0.14, width: s * 0.72, height: s * 0.72))

            ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.08).cgColor)
            ctx.setLineWidth(1.5)
            for r in stride(from: s * 0.18, to: s * 0.35, by: s * 0.025) {
                ctx.strokeEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
            }

            ctx.setFillColor(palette.2.cgColor)
            ctx.fillEllipse(in: CGRect(x: s * 0.37, y: s * 0.37, width: s * 0.26, height: s * 0.26))

            ctx.setFillColor(palette.0.cgColor)
            ctx.fillEllipse(in: CGRect(x: s * 0.47, y: s * 0.47, width: s * 0.06, height: s * 0.06))

        case 1:
            // Bauhaus overlapping circles & split bar
            ctx.setFillColor(palette.2.withAlphaComponent(0.88).cgColor)
            ctx.fillEllipse(in: CGRect(x: s * 0.15, y: s * 0.22, width: s * 0.55, height: s * 0.55))

            ctx.setFillColor(palette.3.withAlphaComponent(0.78).cgColor)
            ctx.fillEllipse(in: CGRect(x: s * 0.38, y: s * 0.14, width: s * 0.45, height: s * 0.45))

            ctx.setFillColor(palette.0.withAlphaComponent(0.85).cgColor)
            ctx.fill(CGRect(x: 0, y: s * 0.08, width: s, height: s * 0.06))

        case 2:
            // Concentric geometric arcs
            let center = CGPoint(x: s * 0.5, y: s * 0.5)
            let radii: [CGFloat] = [0.40, 0.32, 0.24, 0.16, 0.08]
            for (idx, frac) in radii.enumerated() {
                let r = s * frac
                ctx.setFillColor((idx % 2 == 0 ? palette.2 : palette.3).withAlphaComponent(0.82 - CGFloat(idx) * 0.08).cgColor)
                ctx.fillEllipse(in: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
            }

        case 3:
            // Diagonal Swiss stripes
            ctx.saveGState()
            ctx.translateBy(x: s * 0.5, y: s * 0.5)
            ctx.rotate(by: .pi / 4)
            let stripeW = s * 0.12
            for idx in -6...6 {
                if idx % 2 == 0 {
                    ctx.setFillColor(palette.2.withAlphaComponent(0.35).cgColor)
                    ctx.fill(CGRect(x: CGFloat(idx) * stripeW, y: -s, width: stripeW * 0.65, height: s * 2))
                }
            }
            ctx.restoreGState()

            ctx.setFillColor(palette.3.withAlphaComponent(0.92).cgColor)
            ctx.fill(CGRect(x: s * 0.18, y: s * 0.18, width: s * 0.64, height: s * 0.64))
            ctx.setFillColor(palette.0.withAlphaComponent(0.9).cgColor)
            ctx.fillEllipse(in: CGRect(x: s * 0.28, y: s * 0.28, width: s * 0.44, height: s * 0.44))

        case 4:
            // Sunset horizon bars
            ctx.setFillColor(palette.2.withAlphaComponent(0.92).cgColor)
            ctx.fillEllipse(in: CGRect(x: s * 0.22, y: s * 0.30, width: s * 0.56, height: s * 0.56))

            ctx.setFillColor(palette.0.cgColor)
            for idx in 0..<5 {
                let y = s * (0.12 + CGFloat(idx) * 0.07)
                let h = s * (0.045 - CGFloat(idx) * 0.006)
                ctx.fill(CGRect(x: 0, y: y, width: s, height: h))
            }

        default:
            // Minimalist quadrant grid
            let half = s * 0.5
            ctx.setFillColor(palette.2.withAlphaComponent(0.85).cgColor)
            ctx.fill(CGRect(x: s * 0.1, y: half, width: s * 0.4, height: s * 0.4))

            ctx.setFillColor(palette.3.withAlphaComponent(0.85).cgColor)
            ctx.fillEllipse(in: CGRect(x: half, y: s * 0.1, width: s * 0.4, height: s * 0.4))

            ctx.setStrokeColor(palette.3.withAlphaComponent(0.6).cgColor)
            ctx.setLineWidth(s * 0.025)
            ctx.stroke(CGRect(x: s * 0.12, y: s * 0.12, width: s * 0.36, height: s * 0.36))
        }

        // Subtle inner border sheen like a physical album sleeve
        ctx.setStrokeColor(NSColor.white.withAlphaComponent(0.10).cgColor)
        ctx.setLineWidth(2.0)
        ctx.stroke(CGRect(x: 1, y: 1, width: s - 2, height: s - 2))

        return ctx.makeImage()
    }

    private static func hex(_ rgb: UInt32) -> NSColor {
        let r = CGFloat((rgb >> 16) & 0xFF) / 255.0
        let g = CGFloat((rgb >> 8) & 0xFF) / 255.0
        let b = CGFloat(rgb & 0xFF) / 255.0
        return NSColor(calibratedRed: r, green: g, blue: b, alpha: 1.0)
    }
}
