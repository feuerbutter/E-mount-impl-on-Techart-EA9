import Foundation
import ImageIO
import CoreGraphics
import UniformTypeIdentifiers

// Synthetic flat targets exercise the actual ImageIO path without using a
// photographer's files. A wider transition acts as increasing defocus.
private func target(_ url: URL, transition: Int, phase: Int, profile: String? = nil) throws {
    let width = 900, height = 600
    func stripe(_ coordinate: Int) -> Int {
        let v = (coordinate + phase) % 32
        let distance = min(v % 16, 15 - (v % 16))
        return (v < 16 ? 1 : -1) * min(100, 100 * (2 * distance + 1) / transition)
    }
    var pixels = [UInt8]()
    for y in 0..<height {
        for x in 0..<width {
            let value = 128 + stripe(x) * stripe(y) / 100
            pixels.append(UInt8(value))
        }
    }
    let provider = CGDataProvider(data: Data(pixels) as CFData)!
    let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 8,
                        bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                        bitmapInfo: [], provider: provider, decode: nil, shouldInterpolate: false,
                        intent: .defaultIntent)!
    let type = profile == nil ? UTType.png : UTType.jpeg
    let destination = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil)!
    var properties: [CFString: Any] = [:]
    if let profile {
        properties[kCGImagePropertyExifDictionary] = [kCGImagePropertyExifLensModel: profile]
    }
    CGImageDestinationAddImage(destination, image, properties as CFDictionary)
    precondition(CGImageDestinationFinalize(destination))
}

func testPhotos(_ output: URL) throws {
    var trial = Calibration()
    for (pupil, transition) in [(300, 9), (350, 1), (400, 5)] {
        var group = [TestFrame]()
        for i in 0..<3 {
            let url = output.appendingPathComponent("XPD\(pupil / 10)-\(i).png")
            try target(url, transition: transition, phase: i)
            group.append(try TestFrame.read(url, target: .right))
        }
        try trial.replace(pupil, with: group)
        print("\(pupil / 10) mm synthetic target, median \(trial.score(pupil)!.value)")
        if pupil != 400 { precondition(trial.evaluation.pupil == nil) }
    }
    precondition(trial.evaluation.pupil == 350)
    expectError("reused files") { try trial.replace(300, with: trial.groups[350]!) }
    expectError("no EXIF profile") { try trial.replace(nil, with: trial.groups[350]!) }
    precondition(trial.evaluation.pupil == 350)
    var tagged = [TestFrame]()
    for (index, pupil) in Calibration.pupils.enumerated() {
        for phase in 0...2 {
            let url = output.appendingPathComponent("tagged-\(index)-\(phase).jpg")
            try target(url, transition: pupil == 400 ? 1 : 9, phase: phase, profile: Calibration.slots[index].name)
            tagged.append(try TestFrame.read(url, target: .left))
        }
    }
    var automatic = Calibration()
    try automatic.replace(nil, with: tagged.reversed())
    precondition(automatic.evaluation.pupil == 400)
    expectError("wrong EXIF group") { try automatic.replace(350, with: [tagged[0]]) }
    print("EXIF import selected 40 mm on the tagged JPEGs. Missing tags preserve manual groups.")
    let blank = Array(repeating: UInt8(100), count: 100)
    expectError("flat crop") { _ = try TestFrame.measure(blank, side: 10) }

    func scores(_ values: [Double], brightness: Double = 128) -> [TestFrame] {
        values.enumerated().map { i, score in
            TestFrame(url: output.appendingPathComponent("trial-\(i)"), size: CGSize(width: 900, height: 600),
                      score: score, brightness: brightness)
        }
    }
    let best = trial.score(350)!.value
    try trial.replace(300, with: scores([best, best, 5 * best]))
    precondition(trial.evaluation.pupil == nil)  // tie despite one outlier
    try trial.replace(300, with: scores([best, 2 * best, 3 * best]))
    precondition(trial.evaluation.pupil == nil)  // large scatter
    try trial.replace(300, with: scores([2 * best, 2 * best, 2 * best], brightness: 60))
    precondition(trial.evaluation.pupil == nil)  // changed exposure
    try trial.replace(300, with: scores([2 * best, 2 * best, 2 * best]))
    precondition(trial.evaluation.pupil == 300)  // a better alternative can win
    print("Photo decoding, ranking, ambiguity, and rejection checks passed.")
}
