import Foundation

func expectError(_ note: String, _ action: () throws -> Void) {
    do {
        try action()
        fatalError("Unexpected success: \(note)")
    } catch {}
}

private final class TestAdapter: ReportChannel {
    var id: UInt64 = 42
    var bytes: Data
    var reports = [Data]()
    var declared: Data?
    var sent = Data()
    var badCheck = false
    var shortRead = false
    var stopAfter: Int?

    init(_ image: Data) {
        bytes = image + Data(repeating: 0xff, count: 110592 - image.count)
    }

    func exchange(_ report: Data) throws -> Data {
        precondition(report.count == 64)
        reports.append(report)
        if declared != nil {
            if sent.count == stopAfter { throw EA9Error("simulated timeout") }
            sent += report
            return Data(repeating: 0, count: 64)
        }
        precondition(report.starts(with: [0x95, 0x27, 0x68, 0x18]))
        switch (report[4], report[5]) {
        case (2, 2):
            precondition(report.dropFirst(6).allSatisfy { $0 == 0 })
            return badCheck ? Data(repeating: 0, count: 64) : report  // CHECK 0.0.0
        case (3, 3):
            let addr = report.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 6, as: UInt32.self) }
            let offset = Int(addr) - 0x5000
            return bytes.subdata(in: offset..<(offset + (shortRead ? 63 : 64)))
        case (1, 1):
            declared = report.subdata(in: 6..<9)
            return report
        default: fatalError("Unrecognized command")
        }
    }
}

func testUSB(_ resources: URL, _ output: URL) throws {
    let catalog = try Firmware(directory: resources)
    for release in Release.allCases {
        let source = try Data(contentsOf: resources.appendingPathComponent(release.rawValue + ".bin"))
        let original = catalog.recognize(source)
        precondition(original?.release == release && original?.lenses[3].pupil == 350)
        var draft = Settings(release: release, hardware: 2)
        let nokton = try catalog.prepare(draft)
        precondition(nokton.settings.lenses[0].pupil == 350)
        try nokton.image.write(to: output.appendingPathComponent("\(release.rawValue)-nokton.bin"))
        draft.lenses[0] = Lens()
        draft.lenses[3] = .nokton
        let single = try catalog.prepare(draft)
        precondition(single.settings.lenses[release == .stable ? 0 : 3].mm == 35)
        draft.hardware = 1
        draft.lenses[7] = Lens(focal: "600", name: String(repeating: "a", count: 63),
                               pupil: release == .preview ? 375 : 700)
        draft.lenses[1] = Lens(focal: "8", name: "", pupil: 300)
        let plan = try catalog.prepare(draft)
        try plan.image.write(to: output.appendingPathComponent("\(release.rawValue)-multi.bin"))
        precondition(catalog.recognize(plan.image) == plan.settings)
        var damaged = plan.image
        damaged[512] ^= 1
        precondition(catalog.recognize(damaged) == nil)
        let link = TestAdapter(source)
        let boot = Bootloader(channel: link)
        let saved = try boot.backUp(to: output) { _ in }
        let reopened = try Data(contentsOf: saved.file)
        precondition(catalog.recognize(reopened) == original)
        let sweep = try catalog.prepare(Settings(release: release, hardware: 2, lenses: Calibration.slots))
        precondition(catalog.recognize(sweep.image)?.lenses == Calibration.slots)
        try sweep.image.write(to: output.appendingPathComponent("\(release.rawValue)-sweep.bin"))
        precondition(saved.bytes == link.bytes && saved.record == "0.0.0" && link.declared == nil)
        precondition(link.reports.count == 1729 && link.reports[1][6...9].elementsEqual([0, 0x50, 0, 0]))
        precondition(link.reports.last![6...9].elementsEqual([0xc0, 0xff, 1, 0]))
        var progress = 0.0
        var started = false
        try boot.write(plan, backedUp: saved, willStart: { started = true }) {
            precondition($0 >= progress && $0 <= 1)
            progress = $0
        }
        precondition(started && progress == 1 && link.declared == Data([2, release == .stable ? 4 : 5, 0]))
        precondition(link.sent.count == 28736)  // both releases fall in the same 1 KiB interval
        precondition(link.sent.starts(with: plan.image) && link.sent.dropFirst(plan.image.count).allSatisfy { $0 == 0 })
        print("\(release.rawValue)   \(plan.image.count) image bytes   \(link.sent.count / 64) acknowledged reports")
    }

    var draft = Settings(hardware: 2)
    let plan = try catalog.prepare(draft)
    for invalid in [Lens(focal: "601"), Lens(focal: "7"), Lens(focal: "35.0"), Lens(),
                    Lens(focal: "35", name: "ö"), Lens(focal: "35", name: String(repeating: "Z", count: 64)),
                    Lens(focal: "35", pupil: 325)] {
        draft.lenses[0] = invalid
        expectError("invalid settings") { _ = try catalog.prepare(draft) }
    }
    expectError("unset hardware") { _ = try catalog.prepare(Settings()) }

    let link = TestAdapter(plan.image)
    let boot = Bootloader(channel: link)
    link.badCheck = true
    expectError("wrong CHECK echo") { _ = try boot.check() }
    link.badCheck = false
    link.shortRead = true
    expectError("short READ") { _ = try boot.backUp(to: output) { _ in } }
    link.shortRead = false
    let saved = try boot.backUp(to: output) { _ in }
    func send(_ requested: Plan) throws {
        try boot.write(requested, backedUp: saved, willStart: {}, progress: { _ in })
    }
    expectError("already installed") { try send(plan) }
    let other = try catalog.prepare(Settings(release: .preview, hardware: 1))
    link.id = 18
    expectError("different device") { try send(other) }
    link.id = saved.id
    link.bytes[700] ^= 1
    expectError("different contents") { try send(other) }
    link.bytes[700] ^= 1
    precondition(link.declared == nil)
    link.stopAfter = 128
    expectError("interrupted transfer") { try send(other) }
    precondition(link.sent.count == 128 && link.reports.last == other.image.subdata(in: 128..<192))
    print("Configuration, full backup, validation and interruption checks passed.")
}
