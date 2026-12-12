import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    static var transferring = false
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        if Self.transferring { NSSound.beep(); return .terminateCancel }
        return .terminateNow
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

enum Page: String, CaseIterable { case updater = "Firmware", compare = "Compare photos" }

@MainActor
final class UpdaterModel: ObservableObject {
    @Published var page = Page.updater
    @Published var draft = Settings()
    @Published var backup: Backup?
    @Published var installed: Settings?
    @Published var pending: Plan?
    @Published var busy = false
    @Published var progress = 0.0
    @Published var message = "Start with a read-only backup. No USB commands are sent on launch."
    @Published var warning = false
    @Published var target = Target.right
    @Published var calibration = Calibration()
    @Published var photoError: String?
    private let catalog: Firmware?

    init() {
        do {
            catalog = try Firmware(directory: Bundle.main.resourceURL!)
        } catch {
            catalog = nil
            message = error.localizedDescription
            warning = true
        }
    }

    var canRead: Bool { catalog != nil && !busy }
    private let folder = URL.applicationSupportDirectory.appending(path: "EA9 Updater/Backups")
    var canReview: Bool { canRead && pending == nil && draft.hardware != 0 }
    var readTitle: String { pending == nil ? "Read & Back Up" : "Read & Verify" }
    var deviceLabel: String {
        guard let backup else { return pending == nil ? "Adapter not checked" : "Waiting for USB reconnect" }
        return "USB record \(backup.record)   ·   " + (installed.map {
            "Matched \($0.release.rawValue)  /  HW \($0.hardware)"
        } ?? "Unrecognized application")
    }

    private func notify(_ text: String, problem: Bool = false) {
        message = text
        warning = problem
    }

    func use(_ slots: [Lens], source: Settings? = nil) {
        if draft.lenses != slots && draft.lenses != Settings().lenses && draft.lenses != Calibration.slots {
            let alert = NSAlert()
            alert.messageText = "Replace the edited lens table?"
            alert.informativeText = "This changes the draft on this Mac only."
            alert.addButton(withTitle: "Replace Draft")
            alert.addButton(withTitle: "Cancel")
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        if let source { draft = source }
        else { draft.lenses = slots }
        page = .updater
    }

    private func transfer(_ text: String, work: @escaping (@escaping (Double) -> Void) throws -> Backup?,
                          completion: @escaping (Backup?) -> Void) {
        busy = true
        progress = 0
        notify(text)
        AppDelegate.transferring = true
        let window = NSApp.keyWindow
        window?.standardWindowButton(.closeButton)?.isEnabled = false
        DispatchQueue.global(qos: .userInitiated).async {
            let token = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled],
                                                              reason: "LM-EA9 USB transfer")
            defer { ProcessInfo.processInfo.endActivity(token) }
            let result = Result {
                try work { value in
                    DispatchQueue.main.async { self.progress = value }
                }
            }
            DispatchQueue.main.async {
                window?.standardWindowButton(.closeButton)?.isEnabled = true
                AppDelegate.transferring = false
                self.busy = false
                switch result {
                case .success(let value): completion(value)
                case .failure(let error): self.notify(error.localizedDescription, problem: true)
                }
            }
        }
    }

    func loadBackup() {
        guard let catalog else { return }
        let panel = NSOpenPanel()
        panel.directoryURL = folder
        panel.message = "Load settings from an EA9 backup. This only updates the draft."
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let bytes = try Data(contentsOf: url, options: .mappedIfSafe)
            guard bytes.count == Bootloader.end - Bootloader.base, let settings = catalog.recognize(bytes) else {
                throw EA9Error("Select a 108 KiB application backup matching the 2.4.0 or 2.5.0 release.")
            }
            use(settings.lenses, source: settings)
            if draft == settings { notify("Draft loaded from \(url.lastPathComponent). No USB changes.") }
        } catch { notify(error.localizedDescription, problem: true) }
    }

    func read() {
        guard canRead, let catalog else { return }
        let directory = folder
        backup = nil
        installed = nil
        transfer("Reading the application over USB. Keep the cable connected.") { progress in
            try MacHID.connected { try Bootloader(channel: $0).backUp(to: directory, progress: progress) }
        } completion: { saved in
            guard let saved else { return }
            self.backup = saved
            self.installed = catalog.recognize(saved.bytes)
            if let expected = self.pending {
                self.pending = nil
                if saved.bytes.starts(with: expected.image) {
                    self.notify("Verified all \(expected.image.count) firmware bytes, including the lens table. USB can be disconnected.")
                } else {
                    self.notify("Read-back mismatch. Keep the adapter off the camera. Check the connection and firmware before recovery.", problem: true)
                }
            } else if self.installed != nil {
                self.notify("Backup saved. Use Load Settings to copy all installed slots and the hardware setting into the draft.")
            } else {
                self.notify("Backup saved. The application differs from the bundled releases. Check the hardware and all lens settings before writing.", problem: true)
            }
        }
    }

    func review() {
        guard canReview, let catalog else { return }
        let plan: Plan
        do { plan = try catalog.prepare(draft) }
        catch { notify(error.localizedDescription, problem: true); return }
        let alert = NSAlert()
        let s = plan.settings
        let same = backup?.bytes.starts(with: plan.image) ?? false
        alert.messageText = backup == nil ? "Offline preview" : same ? "Already installed" : "Write to the LM-EA9?"
        var lines = ["\(s.release.label)   ·   Hardware \(s.hardware)", s.summary]
        if s.release == .preview {
            lines.append("Prerelease. New homing is untested on version 1 hardware.")
        }
        if let current = installed {
            if current.release != s.release { lines.append("Firmware change from \(current.release.rawValue) to \(s.release.rawValue).") }
            if current.hardware != s.hardware { lines.append("Hardware setting changes from \(current.hardware) to \(s.hardware).") }
        } else if backup != nil { lines.append("Existing firmware unrecognized. Confirm this is an LM-EA9.") }
        guard let saved = backup, !same else {
            lines.append(same ? "The exact image and lens table already match. No write needed." :
                           "Read and back up the USB adapter to enable writing.")
            alert.informativeText = lines.joined(separator: "\n\n")
            alert.addButton(withTitle: "Done")
            alert.runModal()
            return
        }
        lines.append("This replaces the application and all eight lens slots. Empty rows clear slots. Confirm the hardware setting. The Mac USB write path is experimental. Do not unplug or close the lid during transfer.")
        alert.alertStyle = .warning
        alert.informativeText = lines.joined(separator: "\n\n")
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Write Firmware").hasDestructiveAction = true
        guard alert.runModal() == .alertSecondButtonReturn else { return }
        backup = nil
        installed = nil
        transfer("Rechecking the backup and writing firmware. Keep USB connected and the Mac awake.") { progress in
            try MacHID.connected { link in
                try Bootloader(channel: link).write(plan, backedUp: saved, willStart: {
                    UserDefaults.standard.set(String(link.id), forKey: "LastWriteConnection")
                }, progress: progress)
            }
            return nil
        } completion: { _ in
            self.pending = plan
            self.notify("All \(plan.wireSize / 64) reports acknowledged. Unplug and reconnect the same adapter, then choose Read & Verify.")
        }
    }

    func choosePhotos(_ pupil: Int?) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.jpeg, .heic, .png, .tiff]
        if let pupil {
            panel.message = "Choose all evaluation shots at \(millimetres(pupil)) mm. Exclude the profile-switch shot."
        } else {
            panel.message = "Replace all three groups using EXIF lens names. Exclude the profile-switch shots."
        }
        guard panel.runModal() == .OK else { return }
        let urls = panel.urls
        let target = target
        busy = true
        photoError = nil
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result {
                try urls.map { url in
                    try autoreleasepool { try TestFrame.read(url, target: target) }
                }
            }
            DispatchQueue.main.async {
                self.busy = false
                do { try self.calibration.replace(pupil, with: result.get()) }
                catch { self.photoError = error.localizedDescription }
            }
        }
    }
}
