import Foundation
import ImageIO
import CoreGraphics

enum Target: String, CaseIterable {
    case left = "Left", center = "Center", right = "Right"
    var fraction: Double {
        switch self {
        case .left: return 0.2
        case .center: return 0.5
        case .right: return 0.8
        }
    }
}

struct TestFrame {
    let url: URL
    let size: CGSize
    let score: Double
    let brightness: Double
    var recordedPupil: Int?

    // Normalize orientation first. Compare an identical crop in each photograph.
    static func read(_ url: URL, target: Target) throws -> TestFrame {
        let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                        kCGImageSourceCreateThumbnailWithTransform: true,
                                        kCGImageSourceThumbnailMaxPixelSize: 3200]
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let metadata = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let width = metadata[kCGImagePropertyPixelWidth] as? Int,
              let height = metadata[kCGImagePropertyPixelHeight] as? Int,
              let image = CGImageSourceCreateThumbnailAtIndex(src, 0, options as CFDictionary),
              min(image.width, image.height) >= 480 else {
            throw EA9Error("Cannot read \(url.lastPathComponent). Use a full-size JPEG, HEIC, TIFF or PNG.")
        }
        let exif = metadata[kCGImagePropertyExifDictionary] as? [CFString: Any]
        let model = (exif?[kCGImagePropertyExifLensModel] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let tagged = Calibration.slots.first { $0.name == model }?.pupil
        let side = min(image.width, image.height) / 6
        let crop = CGRect(x: Int(Double(image.width) * target.fraction) - side / 2,
                          y: (image.height - side) / 2, width: side, height: side)
        var pixels = [UInt8](repeating: 0, count: side * side)
        try pixels.withUnsafeMutableBytes { storage in
            guard let patch = image.cropping(to: crop),
                  let ctx = CGContext(data: storage.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                      bytesPerRow: side, space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.none.rawValue) else {
                throw EA9Error("Cannot decode the focus target in \(url.lastPathComponent).")
            }
            ctx.draw(patch, in: CGRect(x: 0, y: 0, width: side, height: side))
        }
        let (score, mean) = try measure(pixels, side: side)
        return TestFrame(url: url, size: CGSize(width: width, height: height), score: score,
                         brightness: mean, recordedPupil: tagged)
    }

    // Sobel gradient energy divided by local variance. This is a relative
    // sharpness proxy for repeated shots of ONE textured, stationary target.
    static func measure(_ pixels: [UInt8], side: Int) throws -> (Double, Double) {
        guard side >= 3, pixels.count == side * side else { throw EA9Error("Invalid crop.") }
        let p = pixels.map(Int.init)
        var sum = 0, squared = 0, gradient = 0
        for y in 1..<(side - 1) {
            for x in 1..<(side - 1) {
                let i = y * side + x
                let a = i - side, b = i + side
                let dx = p[a + 1] - p[a - 1] + 2 * (p[i + 1] - p[i - 1]) + p[b + 1] - p[b - 1]
                let dy = p[b - 1] - p[a - 1] + 2 * (p[b] - p[a]) + p[b + 1] - p[a + 1]
                gradient += dx * dx + dy * dy
                sum += p[i]
                squared += p[i] * p[i]
            }
        }
        let n = Double((side - 2) * (side - 2))
        let mean = Double(sum) / n
        let variance = Double(squared) / n - mean * mean
        guard variance >= 64 && mean > 12 && mean < 243 else {
            throw EA9Error("A crop lacks detail or usable exposure. Check the target position and light.")
        }
        return (Double(gradient) / (64 * n * variance), mean)
    }
}

struct Calibration {
    static let pupils = [300, 350, 400]
    static let slots = pupils.map {
        Lens(focal: "35", name: "VM 35mm F1.2 III XPD\(millimetres($0))", pupil: $0)
    } + Array(repeating: Lens(), count: 5)

    private(set) var groups: [Int: [TestFrame]] = [:]

    // Auto import requires the exact names used by the three-slot preset.
    // Cameras and photo editors that omit LensModel can use manual groups.
    mutating func replace(_ pupil: Int?, with frames: [TestFrame]) throws {
        var pending: [Int: [TestFrame]]
        if let pupil {
            for frame in frames {
                if let recorded = frame.recordedPupil, recorded != pupil {
                    throw EA9Error("\(frame.url.lastPathComponent) is labelled XPD\(millimetres(recorded)). Check the group.")
                }
            }
            pending = groups
            pending[pupil] = frames
        } else {
            pending = [:]
            for frame in frames {
                guard let recorded = frame.recordedPupil else {
                    throw EA9Error("Missing the test profile name in \(frame.url.lastPathComponent). Choose photos separately for each group.")
                }
                pending[recorded, default: []].append(frame)
            }
            guard pending.count == Self.pupils.count else {
                throw EA9Error("Select the three test settings together, or choose photos for each group.")
            }
        }
        let all = pending.values.flatMap { $0 }
        guard Set(all.map { $0.url.standardizedFileURL }).count == all.count else {
            throw EA9Error("The same photo appears twice. Each exposure can belong to one group only.")
        }
        guard all.allSatisfy({ $0.size == all.first?.size }) else {
            throw EA9Error("Use photographs with matching image dimensions.")
        }
        groups = pending
    }

    private func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        return (sorted[(sorted.count - 1) / 2] + sorted[sorted.count / 2]) / 2
    }

    struct Result {
        let value: Double
        let spread: Double
    }
    func score(_ pupil: Int) -> Result? {
        guard let group = groups[pupil], !group.isEmpty else { return nil }
        let values = group.map(\.score)
        let middle = median(values)
        return Result(value: middle, spread: median(values.map { abs($0 - middle) }))
    }

    var evaluation: (pupil: Int?, message: String) {
        let counts = Self.pupils.map { groups[$0]?.count ?? 0 }
        guard counts[0] >= 3 && Set(counts).count == 1 else {
            return (nil, "Use the same number of shots for each setting, at least three each.")
        }
        let means = groups.values.flatMap { $0.map(\.brightness) }
        guard means.max()! - means.min()! <= 20 else {
            return (nil, "Exposure or framing changed. Repeat with fixed lighting and exposure.")
        }
        let ranked = Self.pupils.map { ($0, score($0)!) }.sorted { $0.1.value > $1.1.value }
        let (choice, best) = ranked[0]
        for (_, candidate) in ranked.dropFirst() {
            let margin = max(candidate.value * 0.05, 2 * (best.spread + candidate.spread))
            if best.value - candidate.value <= margin {
                return (nil, "No clear winner. Keep 35 mm and repeat if off-center focus still misses.")
            }
        }
        return (choice, "\(millimetres(choice)) mm gave the sharpest median crop. Confirm on another set before changing your everyday profile.")
    }
}
