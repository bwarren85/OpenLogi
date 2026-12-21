import SwiftUI

/// MXBar's shared visual pieces. The direction lives in
/// `.impeccable/surfaces/mxbar-app.md`: system materials and SF Pro, device
/// tiles as the only ornament, cards sized to their content, colour for state.
enum Design {
    /// Corner radius of cards and chips' containers.
    static let cardRadius: CGFloat = 12
    /// Space inside a card.
    static let cardPadding: CGFloat = 12
}

/// A device's tile: its symbol on a rounded square, tinted while the device
/// is connected.
struct DeviceTile: View {
    let id: DeviceID
    var size: CGFloat = 32
    var isPresent: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
            .fill(isPresent ? AnyShapeStyle(Color.accentColor.gradient) : AnyShapeStyle(.fill.tertiary))
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: id.systemImage)
                    .font(.system(size: size * 0.5, weight: .medium))
                    .foregroundStyle(isPresent ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
            }
            .accessibilityHidden(true)
    }
}

/// A battery's charge as a small bar plus its percentage, coloured by level.
struct BatteryMeter: View {
    let battery: Battery

    var body: some View {
        HStack(spacing: 6) {
            Text(battery.percent.map { "\($0)%" } ?? battery.level.label)
                .monospacedDigit()
                .foregroundStyle(.secondary)
            ZStack(alignment: .leading) {
                Capsule().fill(.fill.tertiary)
                Capsule()
                    .fill(battery.tint)
                    .frame(width: max(4, 26 * battery.fraction))
            }
            .frame(width: 26, height: 10)
            .overlay {
                if battery.power == .charging {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 7, weight: .bold))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.35), radius: 1, y: 0.5)
                }
            }
        }
        .font(.callout)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Battery")
        .accessibilityValue(battery.label)
    }
}

extension Battery {
    /// The charge from 0 to 1, from the percentage or the coarse level.
    var fraction: Double {
        if let percent { return Double(percent) / 100 }
        return switch level {
        case .critical: 0.05
        case .low: 0.2
        case .good: 0.6
        case .full: 1
        case .unknown: 0.5
        }
    }

    /// Green while there's plenty, amber when low, red when nearly empty.
    var tint: Color {
        switch fraction {
        case ..<0.15: .red
        case ..<0.30: .orange
        default: .green
        }
    }
}

extension View {
    /// A card: content-sized, on a quiet fill, no border or shadow.
    func card(padding: CGFloat = Design.cardPadding) -> some View {
        self
            .padding(padding)
            .background(.fill.quaternary, in: .rect(cornerRadius: Design.cardRadius, style: .continuous))
    }
}

/// A selectable capsule, for camera profiles.
struct Chip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .background(
                    isSelected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.fill.tertiary),
                    in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Lays children out in rows, wrapping when a row is full.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(for: subviews, width: proposal.width ?? .infinity)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(for: subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func rows(for subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            if needed > width, !row.indices.isEmpty {
                rows.append(row)
                row = Row()
            }
            row.width = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
        }
        if !row.indices.isEmpty { rows.append(row) }
        return rows
    }
}
