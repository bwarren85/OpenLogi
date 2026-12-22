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
    /// The bar's length.
    var width: CGFloat = 26

    var body: some View {
        HStack(spacing: 6) {
            Text(battery.charge)
                .monospacedDigit()
                .contentTransition(.numericText())
                .foregroundStyle(.secondary)
            ZStack(alignment: .leading) {
                Capsule().fill(.fill.tertiary)
                Capsule()
                    .fill(battery.tint)
                    .frame(width: max(4, width * battery.fraction))
            }
            .frame(width: width, height: width * 0.38)
            .animation(.easeOut(duration: 0.3), value: battery.fraction)
            .overlay {
                if battery.power == .charging {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 7, weight: .bold))
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.35), radius: 1, y: 0.5)
                }
            }
        }
        .animation(.easeOut(duration: 0.3), value: battery.charge)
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
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .background(background, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: isSelected)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var background: AnyShapeStyle {
        if isSelected { return AnyShapeStyle(Color.accentColor) }
        return hovering ? AnyShapeStyle(.fill.secondary) : AnyShapeStyle(.fill.tertiary)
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

// MARK: Pages

/// A group of settings: a symbol and title, rows split by hairlines, and an
/// optional note under them.
struct SettingsCard<Content: View>: View {
    let title: String
    var note: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 4)
            Group(subviews: content) { rows in
                ForEach(rows) { row in
                    if row.id != rows.first?.id {
                        Divider()
                    }
                    row.padding(.vertical, 6)
                }
            }
            if let note {
                Text(note)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 14)
    }
}

/// A row: its name on the leading side, the control on the trailing side.
struct SettingRow<Control: View>: View {
    let title: String
    @ViewBuilder let control: Control

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
            Spacer(minLength: 12)
            control
        }
        .frame(minHeight: 22)
    }
}

/// A row with a switch.
struct SwitchRow: View {
    let title: String
    @Binding var isOn: Bool
    /// The model is writing; the switch shows a spinner while its own
    /// change is among the writes.
    var isWorking = false
    @State private var pending = PendingWrite()

    var body: some View {
        SettingRow(title: title) {
            HStack(spacing: 6) {
                pending.spinner(isWorking: isWorking)
                Toggle(title, isOn: Binding {
                    isOn
                } set: {
                    pending.begin()
                    isOn = $0
                })
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
            }
        }
        .onChange(of: isWorking) { _, working in pending.update(isWorking: working) }
    }
}

/// One control's change, from the user making it until the model's writes
/// finish, so only the control that changed shows a spinner.
struct PendingWrite {
    private var isPending = false

    mutating func begin() { isPending = true }

    mutating func update(isWorking: Bool) {
        if !isWorking { isPending = false }
    }

    @ViewBuilder func spinner(isWorking: Bool) -> some View {
        if isPending, isWorking {
            ProgressView().controlSize(.mini)
        }
    }
}

/// The large name at the top of a page.
struct PageTitle: View {
    let title: String

    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .font(.system(size: 40, weight: .bold))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }
}

/// The top of a device's page: its render (or tile), name, state and battery.
struct DeviceHeader: View {
    @Environment(AgentModel.self) private var model
    let id: DeviceID
    let isPresent: Bool
    let status: String
    var battery: Battery?
    /// How a connected mouse reaches the Mac, shown after the status.
    var transport: Transport?
    /// The camera is streaming: the dot turns red.
    var isLive = false

    var body: some View {
        HStack(spacing: 16) {
            picture
            // The name fills the render's height, as Options+ heads a device.
            PageTitle(id.displayName)
            Spacer(minLength: 12)
            // The status area: state, connection and battery together.
            HStack(spacing: 8) {
                StatusDot(isPresent: isPresent, isLive: isLive)
                Text(status)
                    .foregroundStyle(.secondary)
                if let transport {
                    TransportBadge(transport: transport, size: 15)
                        .foregroundStyle(.secondary)
                }
                if let battery {
                    BatteryMeter(battery: battery, width: 34)
                        .padding(.leading, 8)
                }
            }
            .font(.title3)
            .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }

    /// The device's render when one is cached, its tile otherwise. Dimmed
    /// while the device isn't connected.
    @ViewBuilder private var picture: some View {
        if let image = model.images?[id] {
            DeviceRender(image: image)
                .frame(maxWidth: id == .brio ? 132 : 64, maxHeight: 64)
                .opacity(isPresent ? 1 : 0.6)
        } else {
            DeviceTile(id: id, size: 52, isPresent: isPresent)
        }
    }
}

/// A connected device's render at menu bar panel size, or its tile until one
/// is cached. Every device gets the same width, wide enough for the Brio, so
/// the names line up.
struct MenuDevicePicture: View {
    @Environment(AgentModel.self) private var model
    let id: DeviceID

    var body: some View {
        Group {
            if let image = model.images?[id] {
                DeviceRender(image: image)
            } else {
                DeviceTile(id: id, size: 30, isPresent: true)
            }
        }
        .frame(width: 44, height: 34)
    }
}

/// A device's Logitech render, scaled to fit. Decorative: the name beside it
/// carries the meaning.
struct DeviceRender: View {
    let image: NSImage

    var body: some View {
        Image(nsImage: image)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .accessibilityHidden(true)
    }
}

/// Why a page has nothing to show yet, and what to do about it.
struct NoticeCard: View {
    let title: String
    let message: String
    let systemImage: String
    var tint: Color = .secondary
    /// A button that fixes it, such as opening System Settings.
    var action: (title: String, perform: () -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: systemImage)
                .foregroundStyle(tint)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(message)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let action {
                    Button(action.title, action: action.perform)
                        .padding(.top, 6)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 14)
        .accessibilityElement(children: .contain)
    }
}

/// A slider row: its name and value above, the track below. Holds the value
/// under the thumb while dragging and until the model's answer to the release
/// arrives, then shows the model's value again.
///
/// A live slider (one with `drag`) has already set each value as it moved, so
/// it always commits on release to save it. Any other slider commits only when
/// the value changed.
struct SliderRow<BeforeValue: View, AfterValue: View>: View {
    let title: String
    let value: Double
    let range: ClosedRange<Double>
    let step: Double
    /// Whether the model is applying a write. The held value clears once it
    /// finishes, and a value that changes while it's running doesn't clear it:
    /// that may be an earlier write's answer.
    let isWorking: Bool
    let format: (Double) -> String
    let drag: ((Double) -> Void)?
    let commit: (Double) -> Void
    let showsValue: Bool
    let showsProgress: Bool
    let isAdjustable: Bool
    let beforeValue: BeforeValue
    let afterValue: AfterValue

    @State private var held: Double?
    @State private var editing = false

    init(title: String,
         value: Double,
         range: ClosedRange<Double>,
         step: Double = 1,
         isWorking: Bool,
         showsValue: Bool = true,
         showsProgress: Bool = false,
         isAdjustable: Bool = true,
         format: @escaping (Double) -> String,
         drag: ((Double) -> Void)? = nil,
         commit: @escaping (Double) -> Void,
         @ViewBuilder beforeValue: () -> BeforeValue = { EmptyView() },
         @ViewBuilder afterValue: () -> AfterValue = { EmptyView() }) {
        self.title = title
        self.value = value
        self.range = range
        self.step = step
        self.isWorking = isWorking
        self.showsValue = showsValue
        self.showsProgress = showsProgress
        self.isAdjustable = isAdjustable
        self.format = format
        self.drag = drag
        self.commit = commit
        self.beforeValue = beforeValue()
        self.afterValue = afterValue()
    }

    var body: some View {
        let shown = held ?? value
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(title)
                Spacer(minLength: 8)
                if showsProgress, held != nil, !editing, isWorking {
                    ProgressView().controlSize(.mini)
                }
                beforeValue
                if showsValue {
                    Text(format(shown))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                afterValue
            }
            // No `step:` here: it draws a tick for every step. Snap instead.
            Slider(value: Binding {
                shown
            } set: { newValue in
                let snapped = snap(newValue)
                held = snapped
                drag?(snapped)
            }, in: range) { isEditing in
                editing = isEditing
                guard !isEditing, let held else { return }
                if held != value || drag != nil {
                    commit(held)
                } else {
                    self.held = nil
                }
            }
            .labelsHidden()
            .disabled(!isAdjustable)
            .accessibilityLabel(title)
            .accessibilityValue(format(shown))
        }
        .onChange(of: isWorking) { _, working in
            if !working, !editing { held = nil }
        }
        .onChange(of: value) { _, _ in
            if !editing, !isWorking { held = nil }
        }
    }

    private func snap(_ raw: Double) -> Double {
        let steps = ((raw - range.lowerBound) / step).rounded()
        return min(range.upperBound, range.lowerBound + steps * step)
    }
}

/// A device page: header, then content, in a scrolling column of readable width.
struct DevicePage<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                content
            }
            .padding(24)
            .frame(maxWidth: 1040)
            .frame(maxWidth: .infinity)
        }
        .toolbar(removing: .title)
    }
}

/// Something went wrong, with a way to dismiss it.
struct ProblemBanner: View {
    let message: String
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
                .frame(width: 20)
            Text(message)
            Spacer(minLength: 8)
            Button("Dismiss", action: dismiss)
                .controlSize(.small)
        }
        .card(padding: 14)
    }
}

/// Green while connected, red while a camera is streaming, grey otherwise.
struct StatusDot: View {
    let isPresent: Bool
    var isLive = false

    var body: some View {
        Circle()
            .fill(fill)
            .frame(width: 7, height: 7)
            .animation(.easeOut(duration: 0.2), value: isLive)
    }

    private var fill: AnyShapeStyle {
        if isLive { return AnyShapeStyle(.red) }
        if isPresent { return AnyShapeStyle(.green) }
        return AnyShapeStyle(.tertiary)
    }
}

/// How a mouse reaches the Mac: the Logi Bolt or Bluetooth mark, as Options+
/// shows them. Takes the surrounding text colour.
struct TransportBadge: View {
    let transport: Transport
    /// The Bolt mark's height; about the cap height of the text beside it.
    var size: CGFloat = 12

    var body: some View {
        Group {
            switch transport {
            case .bolt: BoltMark()
            case .bluetooth: BluetoothMark()
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel(transport.label)
        .help(transport.label)
    }
}

/// The Logi Bolt mark: two interlocking chevrons. Traced from upstream's
/// `openlogi-ui/action-icons/bolt.svg` (MIT/Apache), whose 32-unit view box
/// starts at (7, 7).
struct BoltMark: Shape {
    private static let polygons: [[CGPoint]] = [
        [(25.5367, 36.4498), (15.7592, 21.831), (22.9999, 21.831), (15.7911, 10.772),
         (7.66663, 23.3069), (16.1851, 36.4498)],
        [(29.8498, 36.3957), (38.3333, 23.3069), (29.8148, 10.1641), (20.0492, 10.1641),
         (29.3888, 24.9927), (22.361, 24.9927)],
    ].map { $0.map { CGPoint(x: $0.0 - 7, y: $0.1 - 7) } }

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 32
        let origin = CGPoint(x: rect.midX - 16 * scale, y: rect.midY - 16 * scale)
        var path = Path()
        for polygon in Self.polygons {
            path.addLines(polygon.map { CGPoint(x: origin.x + $0.x * scale, y: origin.y + $0.y * scale) })
            path.closeSubpath()
        }
        return path
    }
}

/// The Bluetooth mark: the joined runes, drawn as a stroke with sharp
/// corners on a 24-unit grid, then filled so it takes a colour like text.
struct BluetoothMark: Shape {
    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 24
        let origin = CGPoint(x: rect.midX - 12 * scale, y: rect.midY - 12 * scale)
        let point = { (x: CGFloat, y: CGFloat) in CGPoint(x: origin.x + x * scale, y: origin.y + y * scale) }
        var path = Path()
        path.addLines([point(6.5, 7), point(17, 16.5), point(12, 21.5), point(12, 2.5),
                       point(17, 7.5), point(6.5, 17)])
        return path.strokedPath(StrokeStyle(lineWidth: 2.2 * scale, lineCap: .round, lineJoin: .miter))
    }
}
