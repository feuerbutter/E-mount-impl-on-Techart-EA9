import SwiftUI

struct LensReview: View {
    enum Action: String {
        case add = "Add", change = "Change", clear = "Clear", unchanged = "Unchanged"
        case unknown = "Unknown", mayClear = "May clear"

        var tint: Color {
            switch self {
            case .add: return .green
            case .change: return .blue
            case .clear: return .red
            case .mayClear: return .orange
            case .unchanged, .unknown: return .clear
            }
        }
    }

    struct Row: Identifiable {
        let id: String
        let existing: Lens?
        let proposed: Lens

        var action: Action {
            guard let existing else { return proposed.mm == 0 ? .mayClear : .unknown }
            if existing == proposed { return .unchanged }
            if proposed.mm == 0 { return .clear }
            return existing.mm == 0 ? .add : .change
        }

        static func description(_ lens: Lens?) -> String {
            guard let lens, let mm = lens.mm else { return "Unknown" }
            guard mm != 0 else { return "Empty" }
            let pupil = lens.pupil.map { "\(millimetres($0)) mm" } ?? "Unknown"
            return "\(lens.name)\n\(mm) mm  ·  Exit pupil \(pupil)"
        }

        var accessibilityText: String {
            "\(id), \(action.rawValue). Existing, \(Self.description(existing)). Proposed, \(Self.description(proposed))."
        }
    }

    let rows: [Row]

    init(existing: Settings?, plan: Plan) {
        // The prepared table resolves Auto, blank names and 2.4 single-lens placement.
        rows = Lens.selectors.enumerated().map { index, selector in
            Row(id: selector, existing: existing?.lenses[index], proposed: plan.settings.lenses[index])
        }
    }

    // Keep all affected selectors in sight even when long names wrap and scroll.
    var changes: String {
        [Action.clear, .mayClear, .change, .add].compactMap { action in
            let selectors = rows.filter { $0.action == action }.map(\.id)
            return selectors.isEmpty ? nil : "\(action.rawValue) \(selectors.joined(separator: ", "))"
        }.joined(separator: "   ·   ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !changes.isEmpty {
                Text(changes).fontWeight(.semibold).padding(.horizontal, 8).padding(.bottom, 4)
            }
            columns("Selector", "Existing", "Proposed", "Result")
                .font(.callout.bold())
                .padding(.vertical, 6)
            Divider()
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(rows) { row in
                        columns(row.id, Row.description(row.existing), Row.description(row.proposed),
                                row.action.rawValue, action: row.action)
                            .frame(minHeight: 36)
                            .background(row.action.tint.opacity(0.10))
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(row.accessibilityText)
                        Divider()
                    }
                }
            }
            .frame(height: 296)
        }
        .frame(width: 650)
        .font(.callout)
        .monospacedDigit()
    }

    private func columns(_ selector: String, _ existing: String, _ proposed: String,
                         _ result: String, action: Action? = nil) -> some View {
        HStack(spacing: 12) {
            Text(selector).frame(width: 56, alignment: .leading)
            Text(existing).frame(maxWidth: .infinity, alignment: .leading)
            Text(proposed).frame(maxWidth: .infinity, alignment: .leading)
            Text(result)
                .fontWeight(action == .unchanged || action == .unknown ? .regular : .bold)
                .frame(width: 86, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 8)
        .padding(.vertical, action == nil ? 0 : 2)
    }
}
