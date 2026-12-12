import Foundation
import IOKit.hid

// A synchronous session on one worker thread. The same run loop owns the
// callbacks, input buffer, and the entire CHECK / READ / START / DATA sequence.
final class MacHID: ReportChannel {
    let id: UInt64
    private let device: IOHIDDevice
    private let mode = "org.ea9.usb" as CFString
    private var response: Data?
    private var failure: EA9Error?

    private init(_ device: IOHIDDevice, id: UInt64) {
        self.device = device
        self.id = id
    }

    static func connected<T>(_ action: (MacHID) throws -> T) throws -> T {
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, 0)
        let match: [String: Any] = [kIOHIDVendorIDKey: 0x0483, kIOHIDProductIDKey: 0x575a,
                                    kIOHIDTransportKey: "USB"]
        IOHIDManagerSetDeviceMatching(manager, match as CFDictionary)
        let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> ?? []
        guard let device = devices.first else {
            throw EA9Error("No LM-EA9 detected. Remove the camera and lens, attach the USB cap and use a data cable.")
        }
        guard devices.count == 1 else { throw EA9Error("Connect just one LM-EA9 at a time.") }
        var id: UInt64 = 0
        guard IORegistryEntryGetRegistryEntryID(IOHIDDeviceGetService(device), &id) == KERN_SUCCESS else {
            throw EA9Error("Could not identify the USB connection.")
        }
        guard UserDefaults.standard.string(forKey: "LastWriteConnection") != String(id) else {
            throw EA9Error("Disconnect and reconnect the adapter by USB before checking it again.")
        }
        let link = MacHID(device, id: id)
        let result = IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeSeizeDevice))
        guard result == kIOReturnSuccess else {
            throw EA9Error(String(format: "Cannot open the adapter (0x%08x). Close other updaters.", result))
        }
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
        let context = Unmanaged.passUnretained(link).toOpaque()
        IOHIDDeviceRegisterInputReportCallback(device, buffer, 64, { context, result, _, _, reportID, data, length in
            guard let context else { return }
            let link = Unmanaged<MacHID>.fromOpaque(context).takeUnretainedValue()
            guard result == kIOReturnSuccess, reportID == 0, length == 64, link.response == nil else {
                link.failure = EA9Error("Unexpected USB input report (ID \(reportID), \(length) bytes).")
                return
            }
            link.response = Data(bytes: data, count: length)
        }, context)
        IOHIDDeviceRegisterRemovalCallback(device, { context, _, _ in
            guard let context else { return }
            Unmanaged<MacHID>.fromOpaque(context).takeUnretainedValue().failure = EA9Error("USB disconnected.")
        }, context)
        IOHIDDeviceScheduleWithRunLoop(device, CFRunLoopGetCurrent(), link.mode)
        defer {
            IOHIDDeviceUnscheduleFromRunLoop(device, CFRunLoopGetCurrent(), link.mode)
            IOHIDDeviceRegisterInputReportCallback(device, buffer, 64, nil, nil)
            IOHIDDeviceRegisterRemovalCallback(device, nil, nil)
            IOHIDDeviceClose(device, 0)
            buffer.deallocate()
        }
        return try withExtendedLifetime(manager) { try action(link) }
    }

    func exchange(_ report: Data) throws -> Data {
        guard report.count == 64 else { throw EA9Error("Invalid output length.") }
        response = nil
        // IOHIDDeviceSetReport takes the unnumbered report ID separately.
        // Do not prepend the extra byte used by the Windows HID API.
        let result = report.withUnsafeBytes {
            IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, 0, $0.bindMemory(to: UInt8.self).baseAddress!, 64)
        }
        guard result == kIOReturnSuccess else {
            throw EA9Error(String(format: "USB send failed (0x%08x).", result))
        }
        let deadline = ProcessInfo.processInfo.systemUptime + 5
        while response == nil && failure == nil {
            let left = deadline - ProcessInfo.processInfo.systemUptime
            guard left > 0, CFRunLoopRunInMode(CFRunLoopMode(mode), left, true) != .finished else {
                throw EA9Error("No USB response within five seconds.")
            }
        }
        if let failure { throw failure }
        return response!
    }
}
