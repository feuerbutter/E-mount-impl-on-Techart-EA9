import Foundation

protocol ReportChannel {
    var id: UInt64 { get }
    func exchange(_ report: Data) throws -> Data
}

struct Backup {
    let id: UInt64
    let record: String
    let bytes: Data
    let file: URL
}

struct Bootloader {
    static let base = 0x5000
    static let end = 0x20000
    let channel: ReportChannel
    private let magic: [UInt8] = [0x95, 0x27, 0x68, 0x18]

    private func exchange(_ report: Data) throws -> Data {
        guard report.count <= 64 else { throw EA9Error("Oversized report.") }
        let reply = try channel.exchange(report + Data(repeating: 0, count: 64 - report.count))
        guard reply.count == 64 else { throw EA9Error("Expected 64 bytes. Received \(reply.count).") }
        return reply
    }

    private func command(_ code: UInt8, _ arguments: [UInt8] = []) throws -> Data {
        let prefix = magic + [code, code]
        let reply = try exchange(Data(prefix + arguments))
        guard reply.starts(with: prefix) else { throw EA9Error("Unexpected LM-EA9 reply for command \(code).") }
        return reply
    }

    func check() throws -> String {
        let reply = try command(2)
        return reply[6...8].map { String($0) }.joined(separator: ".")
    }

    private func read(count: Int, progress: (Double) -> Void) throws -> Data {
        guard (64...(Self.end - Self.base)).contains(count), count % 64 == 0 else {
            throw EA9Error("Invalid application read range.")
        }
        var bytes = Data()
        bytes.reserveCapacity(count)
        for offset in stride(from: 0, to: count, by: 64) {
            var address = UInt32(Self.base + offset).littleEndian
            let request = Data(magic + [3, 3]) + withUnsafeBytes(of: &address) { Data($0) }
            // READ returns 64 raw bytes, without a command echo.
            bytes += try exchange(request)
            if bytes.count == 64 {
                let sp = bytes.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
                let reset = bytes.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self) }
                guard sp > 0x20000000, sp <= 0x20004000, sp % 8 == 0,
                      reset & 1 == 1, reset >= Self.base, reset < Self.end else {
                    throw EA9Error("The installed application vectors do not match an LM-EA9. Stopped before writing.")
                }
            }
            progress(Double(bytes.count) / Double(count))
        }
        return bytes
    }

    func backUp(to directory: URL, progress: (Double) -> Void) throws -> Backup {
        let record = try check()
        let bytes = try read(count: Self.end - Self.base, progress: progress)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let file = directory.appendingPathComponent("EA9-\(stamp)-\(UUID().uuidString.prefix(8)).bin")
        try bytes.write(to: file, options: .withoutOverwriting)
        return Backup(id: channel.id, record: record, bytes: bytes, file: file)
    }

    // Caller presents the immutable plan for confirmation before entering here.
    // Once START is attempted, do not send any more commands until a USB replug.
    func write(_ plan: Plan, backedUp backup: Backup, willStart: () -> Void,
               progress: (Double) -> Void) throws {
        guard channel.id == backup.id else { throw EA9Error("USB connection changed. Read and back up again.") }
        guard plan.wireSize <= 0x16000 - Self.base,
              backup.bytes.count == Self.end - Self.base,
              try Data(contentsOf: backup.file) == backup.bytes else {
            throw EA9Error("Cannot validate the backup or transfer size. No write started.")
        }
        _ = try check()
        let current = try read(count: plan.wireSize) { progress($0 * 0.25) }
        guard backup.bytes.starts(with: current) else { throw EA9Error("Adapter contents changed. Read again.") }
        guard !current.starts(with: plan.image) else { throw EA9Error("The exact firmware and settings are already installed.") }
        willStart()
        var sent = 0
        do {
            _ = try command(1, plan.settings.release.declaration)
            while sent < plan.wireSize {
                let chunk = Data(plan.image.dropFirst(sent).prefix(64))
                _ = try exchange(chunk)  // one complete ACK per report, no retries
                sent += 64
                progress(0.25 + 0.75 * Double(sent) / Double(plan.wireSize))
            }
        } catch {
            throw EA9Error("Write interrupted after \(sent) of \(plan.wireSize) acknowledged bytes. \(error.localizedDescription) The application may be incomplete. Keep it off the camera and reconnect by USB before recovery.")
        }
    }
}
