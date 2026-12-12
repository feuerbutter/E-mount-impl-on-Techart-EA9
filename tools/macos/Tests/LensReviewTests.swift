import Foundation

@MainActor
func testLensReview(_ resources: URL) throws {
    let catalog = try Firmware(directory: resources)
    let original = Settings(release: .preview, hardware: 2, lenses: [
        Lens(focal: "35", name: "Sample 35"), Lens(), Lens(focal: "20", name: "Sample 20"),
        Lens(focal: "40", name: "Sample 40"), Lens(focal: "85", name: "Sample tele"),
        Lens(), Lens(focal: "16", name: "Sample wide"), Lens(focal: "600", name: "Sample long")
    ])
    let saved = try catalog.prepare(original)
    var snapshot = saved.image + Data(repeating: 0xff, count: 108 * 1024 - saved.image.count)
    guard let existing = catalog.recognize(snapshot) else { fatalError("Unrecognized sample backup") }

    var draft = original
    draft.lenses[0] = Lens(focal: "035", name: " Sample 35 ", pupil: 350)
    draft.lenses[1] = Lens(focal: "50")
    draft.lenses[2] = Lens()
    draft.lenses[3].pupil = 375
    draft.lenses[4].name = String(repeating: "A", count: 63)
    draft.lenses[6].focal = "18"
    draft.lenses[7] = Lens()
    let proposal = try catalog.prepare(draft)
    let table = LensReview(existing: existing, plan: proposal)
    let rows = table.rows
    precondition(rows.map(\.id) == ["f/2.5", "f/2.8", "f/3.2", "f/3.5", "f/4", "f/4.5", "f/5", "f/5.6"])
    precondition(rows.map(\.action) == [.unchanged, .add, .clear, .change, .change, .unchanged, .change, .clear])
    precondition(rows.map(\.existing) == existing.lenses && rows.map(\.proposed) == proposal.settings.lenses)
    precondition(rows[1].proposed == Lens(focal: "50", name: "Community EA9 Adapter", pupil: 450))
    precondition(rows[3].accessibilityText.contains("37.5 mm"))
    precondition(rows[4].accessibilityText.contains(draft.lenses[4].name))
    precondition(table.changes.contains("Clear f/3.2, f/5.6"))
    precondition(LensReview(existing: existing, plan: saved).rows.allSatisfy { $0.action == .unchanged })

    snapshot[512] ^= 1
    let unknown = LensReview(existing: catalog.recognize(snapshot), plan: proposal)
    precondition(unknown.rows.allSatisfy { $0.existing == nil && $0.accessibilityText.contains("Unknown") })
    precondition(unknown.rows.map(\.action) == [.unknown, .unknown, .mayClear, .unknown,
                                                .unknown, .mayClear, .unknown, .mayClear])

    let onlyLast = Array(repeating: Lens(), count: 7) + [original.lenses[7]]
    let single = try catalog.prepare(Settings(hardware: 2, lenses: onlyLast))
    let moved = LensReview(existing: existing, plan: single).rows
    precondition(moved[0].proposed.mm == 600 && moved[7].action == .clear)
    print("Eight lens slots, normalized proposals, unknown backup and single-slot placement passed.")
}
