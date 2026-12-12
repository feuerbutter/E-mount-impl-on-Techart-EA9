import Foundation
import CryptoKit

struct EA9Error: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

enum Release: String, CaseIterable {
    case stable = "2.4.0"
    case preview = "2.5.0"

    var label: String { rawValue + (self == .stable ? "  ·  Stable" : "  ·  Prerelease") }
    var declaration: [UInt8] { self == .stable ? [2, 4, 0] : [2, 5, 0] }
    var digest: String {
        switch self {
        case .stable: return "722e8718c3f353433e5ed7359b16c42059ada116090e8da04ccdcbb457e85960"
        case .preview: return "0380f7a6b1a556c8e6fb994fc76b0beac8c36059eef469369265d91335c917ed"
        }
    }
    // Tenths of a millimetre. Match the choices in each Windows release.
    var pupils: [Int] {
        self == .stable ? [250, 300, 350, 400, 450, 500, 550, 600, 700]
                        : Array(stride(from: 200, through: 800, by: 25))
    }
}

func millimetres(_ tenths: Int) -> String {
    tenths % 10 == 0 ? "\(tenths / 10)" : "\(tenths / 10).\(tenths % 10)"
}

struct Lens: Equatable {
    var focal = ""
    var name = ""
    var pupil: Int? = nil  // nil follows the upstream focal-length suggestion
    static let nokton = Lens(focal: "35", name: "Voigtlander VM Nokton 35mm F1.2 III")
    static let selectors = ["f/2.5", "f/2.8", "f/3.2", "f/3.5", "f/4", "f/4.5", "f/5", "f/5.6"]

    var mm: Int? {
        let text = focal.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? 0 : Int(text)
    }
    var suggested: Int? {
        guard let mm, (8...600).contains(mm) else { return nil }
        switch mm {
        case ...30: return 300
        case ...35: return 350
        case ...40: return 400
        case ...50: return 450
        case ...60: return 500
        default: return 600
        }
    }
}

struct Settings: Equatable {
    var release = Release.stable
    var hardware = 0   // require a choice or a recognized configuration
    var lenses = [Lens.nokton] + Array(repeating: Lens(), count: 7)

    func normalized() throws -> Settings {
        guard [1, 2].contains(hardware) else { throw EA9Error("Choose the hardware setting.") }
        guard lenses.count == 8 else { throw EA9Error("Expected eight lens slots.") }
        var result = self
        var active = [Int]()
        for (i, lens) in lenses.enumerated() {
            let label = Lens.selectors[i]
            guard let mm = lens.mm, mm == 0 || (8...600).contains(mm) else {
                throw EA9Error("\(label) needs a whole focal length from 8 to 600 mm.")
            }
            let name = lens.name.trimmingCharacters(in: .whitespacesAndNewlines)
            if mm == 0 {
                guard name.isEmpty && lens.pupil == nil else {
                    throw EA9Error("Enter a focal length or clear the whole \(label) row.")
                }
                result.lenses[i] = Lens()
                continue
            }
            guard name.utf8.count <= 63 && name.utf8.allSatisfy({ (32...126).contains($0) }) else {
                throw EA9Error("\(label) takes up to 63 printable ASCII characters. Use oe for ö.")
            }
            guard let pupil = lens.pupil ?? lens.suggested, release.pupils.contains(pupil) else {
                throw EA9Error("Choose a supported exit pupil for \(label) on \(release.rawValue).")
            }
            active.append(i)
            result.lenses[i] = Lens(focal: String(mm), name: name.isEmpty ? "Community EA9 Adapter" : name, pupil: pupil)
        }
        guard let first = active.first else { throw EA9Error("Enter at least one lens.") }
        // 2.4's single-lens mode always places the only lens in slot zero.
        if release == .stable && active.count == 1 && first != 0 { result.lenses.swapAt(0, first) }
        return result
    }

    var summary: String {
        lenses.enumerated().compactMap { i, lens in
            guard let x = lens.pupil, let mm = lens.mm, mm != 0 else { return nil }
            return "\(Lens.selectors[i])   \(mm) mm   ·   XPD \(millimetres(x)) mm   ·   \(lens.name)"
        }.joined(separator: "\n")
    }
}

struct Plan {
    let settings: Settings
    let image: Data
    // Flasher.cs sends THROUGH limit, including one final 64-byte report.
    var wireSize: Int { (image.count / 1024 + 1) * 1024 + 64 }
}

struct Firmware {
    private static let magic = Data("CfgAnchor\0".utf8)
    private static let blockSize = 2908
    private let templates: [Release: Data]
    private let optics: Data
    private let blocks: [Release: Range<Int>]

    init(directory: URL) throws {
        func load(_ name: String, _ digest: String) throws -> Data {
            let data = try Data(contentsOf: directory.appendingPathComponent(name))
            let actual = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            guard actual == digest else { throw EA9Error("Damaged resource \(name). Rebuild the app.") }
            return data
        }
        optics = try load("optics.bin", "6253f7575f340f2b0d4cd0089a399c528a3d11b1f30d56e42dc83968318fa72f")
        var images = [Release: Data]()
        var ranges = [Release: Range<Int>]()
        for release in Release.allCases {
            let data = try load("\(release.rawValue).bin", release.digest)
            guard let anchor = data.range(of: Self.magic),
                  data[anchor.upperBound...].range(of: Self.magic) == nil,
                  anchor.lowerBound + Self.blockSize <= data.count else {
                throw EA9Error("Missing or ambiguous configuration in \(release.rawValue).")
            }
            images[release] = data
            ranges[release] = anchor.lowerBound..<(anchor.lowerBound + Self.blockSize)
        }
        templates = images
        blocks = ranges
    }

    func prepare(_ draft: Settings) throws -> Plan {
        let settings = try draft.normalized()
        var image = templates[settings.release]!
        var table = Self.magic + Data([UInt8(settings.hardware), 0])
        for lens in settings.lenses {
            guard let mm = lens.mm, let pupil = lens.pupil else {
                table += Data(repeating: 0, count: 362)
                continue
            }
            table += [UInt8(mm & 255), UInt8(mm >> 8)]
            table += lens.name.utf8
            table += Data(repeating: 0, count: 64 - lens.name.utf8.count)
            let index = ((mm - 8) * 25 + (pupil - 200) / 25) * 296
            table += optics[index..<(index + 296)]
        }
        guard table.count == Self.blockSize else { throw EA9Error("Incorrect lens table size.") }
        image.replaceSubrange(blocks[settings.release]!, with: table)
        return Plan(settings: settings, image: image)
    }

    // Only identify an installed release when re-encoding every slot reproduces
    // the complete image, including every non-config byte. CHECK can be 0.0.0.
    func recognize(_ snapshot: Data) -> Settings? {
        for release in Release.allCases {
            let range = blocks[release]!
            guard snapshot.count >= templates[release]!.count else { continue }
            let block = snapshot.subdata(in: range)
            guard block.starts(with: Self.magic) else { continue }
            var slots = [Lens]()
            for i in 0..<8 {
                let base = 12 + i * 362
                let mm = Int(block[base]) + Int(block[base + 1]) * 256
                if mm == 0 { slots.append(Lens()); continue }
                let raw = block[(base + 2)..<(base + 66)].prefix { $0 != 0 }
                let name = String(decoding: raw, as: UTF8.self)
                // ED type 0, infinity row. See cfgblock.xpd_of.
                let offset = base + 66 + 54
                let value = Int(block[offset]) + 256 * Int(block[offset + 1])
                let pupil = release.pupils.first { Int((Double($0) * 1.5).rounded(.toNearestOrEven)) == value }
                slots.append(Lens(focal: String(mm), name: name, pupil: pupil))
            }
            let candidate = Settings(release: release, hardware: Int(block[10]), lenses: slots)
            if let plan = try? prepare(candidate), snapshot.starts(with: plan.image) { return plan.settings }
        }
        return nil
    }
}
