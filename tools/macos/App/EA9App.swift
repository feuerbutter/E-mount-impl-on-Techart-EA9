import SwiftUI
import AppKit

@main
struct EA9App: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        Window("EA9 Updater", id: "updater") { UpdaterWindow() }
            .windowResizability(.contentSize)
            .commands { CommandGroup(replacing: .newItem) {} }
    }
}

private struct UpdaterWindow: View {
    @StateObject private var model = UpdaterModel()

    var body: some View {
        VStack(spacing: 18) {
            HStack(spacing: 12) {
                Image(systemName: "camera.aperture")
                    .font(.system(size: 36, weight: .medium)).foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Techart LM-EA9").font(.title2.bold())
                    Text("Community firmware  /  Leica M → Sony E").font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Picker("View", selection: $model.page) {
                    ForEach(Page.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented).labelsHidden().frame(width: 260)
            }
            if model.page == .updater { UpdaterView(model: model) }
            else { CompareView(model: model) }
        }
        .padding(.horizontal, 24).padding(.vertical, 18)
        .frame(width: 824, height: 650, alignment: .top)
        .disabled(model.busy)
    }
}

struct Panel<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        content().padding(14).frame(maxWidth: .infinity, alignment: .leading)
            .background(.background, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(.quaternary))
    }
}

struct UpdaterView: View {
    @ObservedObject var model: UpdaterModel
    @State private var hardwareHelp = false
    @State private var opticalHelp = false

    var body: some View {
        VStack(spacing: 14) {
            Panel {
                HStack(spacing: 12) {
                    Image(systemName: model.backup == nil ? "cable.connector" : "checkmark.circle.fill")
                        .font(.title2).foregroundStyle(model.backup == nil ? Color.secondary : Color.green)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(model.deviceLabel).font(.headline)
                        if let url = model.backup?.file {
                            Button("Show backup in Finder") {
                                NSWorkspace.shared.activateFileViewerSelecting([url])
                            }.buttonStyle(.link).font(.callout)
                        } else {
                            Text("Connect the USB cap with the camera and lens removed.")
                                .font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if let source = model.installed {
                        Button("Load Settings") { model.use(source.lenses, source: source) }
                    }
                    Button(model.readTitle) { model.read() }
                        .buttonStyle(.borderedProminent).controlSize(.large).disabled(!model.canRead)
                }
            }
            HStack(spacing: 10) {
                Picker("Firmware", selection: $model.draft.release) {
                    ForEach(Release.allCases, id: \.self) { Text($0.label).tag($0) }
                }.fixedSize()
                Spacer()
                Picker("Hardware setting", selection: $model.draft.hardware) {
                    Text("Choose…").tag(0)
                    Text("Version 2").tag(2)
                    Text("Version 1").tag(1)
                }.fixedSize()
                Button { hardwareHelp.toggle() } label: { Image(systemName: "questionmark.circle") }
                    .buttonStyle(.plain).accessibilityLabel("Identify adapter hardware")
                    .popover(isPresented: $hardwareHelp) {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Which hardware setting?").font(.headline)
                            if let path = Bundle.main.url(forResource: "hw_version", withExtension: "jpg"),
                               let image = NSImage(contentsOf: path) {
                                Image(nsImage: image).resizable().scaledToFit().frame(maxHeight: 290)
                            }
                            Text("Keep the setting that worked on Windows. Upstream defaults to Version 2 and suggests Version 1 only for an early unit that cannot focus at infinity. USB cannot tell the two revisions apart.")
                                .fixedSize(horizontal: false, vertical: true)
                        }.frame(width: 420).padding(18)
                    }
            }
            Panel {
                VStack(spacing: 7) {
                    HStack {
                        Text("Lens slots").font(.headline)
                        Button { opticalHelp.toggle() } label: { Image(systemName: "info.circle") }
                            .buttonStyle(.plain).accessibilityLabel("About exit pupil distance")
                            .popover(isPresented: $opticalHelp) {
                                VStack(alignment: .leading, spacing: 10) {
                                    Text("Exit pupil distance  /  出瞳距").font(.headline)
                                    Text("Look into the rear of a lens. The aperture appears at a certain depth. This setting gives its apparent distance from the sensor with the lens focused at infinity.")
                                    Text("Auto follows the Windows focal-length estimate. The mechanical lens cannot report its optics. The camera uses the profile for phase detection, particularly away from the center.")
                                    Text("A camera aperture in the left column selects a slot when you take a shot. Return the camera to its widest setting afterward. The lens aperture ring controls exposure.")
                                }.frame(width: 350).fixedSize(horizontal: false, vertical: true).padding(18)
                            }
                        Spacer()
                        Button("Load Backup…") { model.loadBackup() }.disabled(model.pending != nil)
                        Button("Nokton 35 III") { model.use(Settings().lenses) }
                        Button("30 / 35 / 40 mm test") { model.use(Calibration.slots) }
                    }
                    HStack(spacing: 10) {
                        Text("Select with").frame(width: 82, alignment: .leading)
                        Text("Focal (mm)").frame(width: 82, alignment: .leading)
                        Text("Exit pupil (mm)").frame(width: 140, alignment: .leading)
                        Text("Lens name  ·  ASCII").frame(maxWidth: .infinity, alignment: .leading)
                    }.font(.callout).foregroundStyle(.secondary)
                    Divider()
                    ForEach(0..<8, id: \.self) { i in
                        SlotRow(slot: $model.draft.lenses[i], index: i, release: model.draft.release)
                    }
                    Divider()
                    HStack {
                        Text("Auto estimates 出瞳距 from focal length.").foregroundStyle(.secondary)
                        Spacer()
                        Text(model.draft.release == .stable ? "Use AF-C. AF-S can miss focus." :
                                "AF-C only. f/6.3 resets homing. HW1 homing untested.")
                            .foregroundStyle(model.draft.release == .stable ? Color.secondary : Color.orange)
                    }.font(.callout)
                }
            }
            Spacer(minLength: 0)
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(model.message).foregroundStyle(model.warning ? Color.orange : Color.primary)
                        .font(.callout).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                    if model.busy { ProgressView(value: model.progress) }
                }
                Spacer()
                Button(model.backup == nil ? "Preview…" : "Review Write…") { model.review() }
                    .controlSize(.large).disabled(!model.canReview)
            }.frame(minHeight: 46)
        }
    }
}

private struct SlotRow: View {
    @Binding var slot: Lens
    let index: Int
    let release: Release
    var body: some View {
        let selector = Lens.selectors[index]
        HStack(spacing: 10) {
            Text(selector).monospacedDigit().frame(width: 82, alignment: .leading)
                .foregroundStyle(slot.mm == 0 ? Color.secondary : Color.primary)
            TextField("—", text: $slot.focal).frame(width: 82).accessibilityLabel("\(selector) focal length")
            Picker("\(selector) exit pupil", selection: $slot.pupil) {
                Text(slot.suggested.map { "Auto · \(millimetres($0))" } ?? "Auto").tag(nil as Int?)
                Divider()
                ForEach(release.pupils, id: \.self) { x in Text(millimetres(x)).tag(Optional(x)) }
                if let x = slot.pupil, !release.pupils.contains(x) {
                    Text("\(millimetres(x)) unavailable").tag(Optional(x))
                }
            }.labelsHidden().frame(width: 140).disabled(slot.mm == 0 && slot.pupil == nil)
            TextField(slot.mm == 0 ? "" : "Community EA9 Adapter", text: $slot.name)
                .accessibilityLabel("\(selector) name")
            Button { slot = Lens() } label: { Image(systemName: "xmark.circle.fill") }
                .buttonStyle(.plain).foregroundStyle(.secondary)
                .accessibilityLabel("Clear \(selector)").disabled(slot == Lens())
        }.textFieldStyle(.roundedBorder)
    }
}
