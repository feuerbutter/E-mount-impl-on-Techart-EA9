import SwiftUI

struct CompareView: View {
    @ObservedObject var model: UpdaterModel

    var body: some View {
        VStack(spacing: 14) {
            Panel {
                VStack(alignment: .leading, spacing: 9) {
                    HStack {
                        Text("Nokton 35 mm F1.2 III  ·  AF-C test").font(.headline)
                        Spacer()
                        Button("Prepare three slots…") { model.use(Calibration.slots) }
                    }
                    Text("1. Install the three-slot test once. On the camera, select the listed f-stop and take one shot to switch. Return the camera to its widest setting. Exclude that switch shot.")
                    Text("2. Use a tripod, a flat detailed target, fixed exposure and a fixed lens aperture. Keep the lens focus ring at infinity. Refocus with AF-C on the same target for every shot.")
                    Text("3. Take at least three independent shots per setting. Use identical image processing. Select the crop that contains your focus point, then load each group.")
                }.fixedSize(horizontal: false, vertical: true)
            }
            Panel {
                VStack(spacing: 12) {
                    HStack(spacing: 16) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 6).fill(.quaternary)
                            ForEach(Target.allCases, id: \.self) { region in
                                Image(systemName: "viewfinder").font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(region == model.target ? Color.accentColor : Color.secondary.opacity(0.35))
                                    .offset(x: 92 * (region.fraction - 0.5))
                            }
                        }.frame(width: 92, height: 48)
                        Picker("Focus area", selection: $model.target) {
                            ForEach(Target.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                        }.pickerStyle(.segmented).frame(width: 300)
                            .disabled(!model.calibration.groups.isEmpty)
                        Spacer()
                        if model.busy { ProgressView().controlSize(.small) }
                        Button("Import by EXIF…") { model.choosePhotos(nil) }
                            .help("Group all test photos by the LensModel names saved by the camera.")
                        Button("Reset photos") {
                            model.calibration = Calibration()
                            model.photoError = nil
                        }.disabled(model.calibration.groups.isEmpty && model.photoError == nil)
                    }
                    Divider()
                    ForEach(Calibration.pupils.indices, id: \.self) { index in
                        let x = Calibration.pupils[index]
                        let frames = model.calibration.groups[x] ?? []
                        let score = model.calibration.score(x)
                        HStack(spacing: 14) {
                            Text(Lens.selectors[index]).foregroundStyle(.secondary).frame(width: 50, alignment: .leading)
                            Text("\(millimetres(x)) mm").font(.headline).frame(width: 65, alignment: .leading)
                            Text("\(frames.count) shots").frame(width: 58, alignment: .leading)
                                .help(frames.map { $0.url.lastPathComponent }.joined(separator: "\n"))
                            if let score {
                                let top = Calibration.pupils.compactMap { model.calibration.score($0)?.value }.max() ?? 0
                                ProgressView(value: score.value / max(0.000001, top))
                                    .tint(model.calibration.evaluation.pupil == x ? .green : .accentColor)
                                Text(String(format: "%.4f  ±  %.4f", score.value, score.spread))
                                    .monospacedDigit().frame(width: 132)
                            } else {
                                Text("No photos selected").foregroundStyle(.secondary)
                                Spacer()
                            }
                            Button(frames.isEmpty ? "Choose Photos…" : "Replace Photos…") { model.choosePhotos(x) }
                                .accessibilityLabel("Choose \(millimetres(x)) mm photos")
                        }.frame(height: 30)
                    }
                    Divider()
                    Text("Scores show median sharpness ± median absolute deviation. Bars compare the same crop across groups.")
                        .font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            Spacer(minLength: 0)
            let result = model.calibration.evaluation
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.photoError ?? result.message).font(.headline)
                        .foregroundStyle(model.photoError == nil ? Color.primary : Color.orange)
                    Text("This compares autofocus performance. It cannot measure the physical exit pupil.")
                        .font(.callout).foregroundStyle(.secondary)
                }.fixedSize(horizontal: false, vertical: true)
                Spacer()
                if let pupil = result.pupil, model.photoError == nil {
                    Button("Use \(millimetres(pupil)) mm in Draft") {
                        var lenses = Settings().lenses
                        lenses[0].pupil = pupil
                        model.use(lenses)
                    }.buttonStyle(.borderedProminent).controlSize(.large)
                }
            }.frame(minHeight: 58)
        }
    }
}
