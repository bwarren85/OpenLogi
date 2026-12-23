import SwiftUI

/// MXBar's shared visual pieces. The direction lives in `DESIGN.md`: system
/// materials and SF Pro, cards sized to their content, colour for state.
enum Design {
    /// Corner radius of cards and chips' containers.
    static let cardRadius: CGFloat = 12
    /// Space inside a card.
    static let cardPadding: CGFloat = 12
    /// Corner radius of a glass settings panel.
    static let panelRadius: CGFloat = 16
    /// Space between settings panels.
    static let panelGap: CGFloat = 10
    /// Width of the column of settings panels.
    static let panelColumnWidth: CGFloat = 360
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

    /// A settings panel: content-sized, on glass. Nothing inside one is glass
    /// or a material, and its text is primary: secondary is too faint to read
    /// on glass, so size and weight carry the hierarchy.
    func glassPanel(padding: CGFloat = 14) -> some View {
        self
            .padding(padding)
            .glassEffect(.regular, in: .rect(cornerRadius: Design.panelRadius, style: .continuous))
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

/// A glass panel of settings: a title, rows split by hairlines, and an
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
            HairlineRows { content }
            if let note {
                Text(note)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassPanel(padding: 14)
    }
}

/// Rows split by hairlines, for inside a panel.
private struct HairlineRows<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        Group(subviews: content) { rows in
            ForEach(rows) { row in
                if row.id != rows.first?.id {
                    Divider()
                }
                row.padding(.vertical, 6)
            }
        }
    }
}

/// A settings panel that opens and closes from its title, for what's set once.
struct DisclosureCard<Content: View>: View {
    let title: String
    @Binding var isExpanded: Bool
    @ViewBuilder let content: Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2)) { isExpanded.toggle() }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "chevron.forward")
                        .font(.callout.weight(.semibold))
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .frame(width: 12)
                    Text(title)
                        .font(.headline)
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(title)
            .accessibilityValue(isExpanded ? "Expanded" : "Collapsed")
            .accessibilityAddTraits(.isHeader)
            if isExpanded {
                HairlineRows { content }
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // The rows, as the panel closes over them. Not the glass, whose edge
        // and shadow go past its bounds.
        .clipped()
        .glassPanel(padding: 14)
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
/// finish, so only the control that changed shows a spinner, and only if it
/// takes a while.
struct PendingWrite {
    private var isPending = false

    mutating func begin() { isPending = true }

    mutating func update(isWorking: Bool) {
        if !isWorking { isPending = false }
    }

    @MainActor @ViewBuilder func spinner(isWorking: Bool) -> some View {
        if isPending, isWorking {
            WriteSpinner()
        }
    }
}

/// A small spinner for a write in flight, from the moment it starts. Most
/// finish before it would show, and showing it for those is only a flicker.
private struct WriteSpinner: View {
    private static let delay: Duration = .seconds(0.3)
    @State private var isSlow = false

    var body: some View {
        ProgressView()
            .controlSize(.mini)
            .opacity(isSlow ? 1 : 0)
            .accessibilityHidden(!isSlow)
            .task {
                try? await Task.sleep(for: Self.delay)
                if !Task.isCancelled { isSlow = true }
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
///
/// With `typed`, which reads a value from text, the value can be clicked and
/// typed over.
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
    let typed: ((String) -> Double?)?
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
         showsProgress: Bool = false,
         isAdjustable: Bool = true,
         format: @escaping (Double) -> String,
         drag: ((Double) -> Void)? = nil,
         commit: @escaping (Double) -> Void,
         typed: ((String) -> Double?)? = nil,
         @ViewBuilder beforeValue: () -> BeforeValue = { EmptyView() },
         @ViewBuilder afterValue: () -> AfterValue = { EmptyView() }) {
        self.title = title
        self.value = value
        self.range = range
        self.step = step
        self.isWorking = isWorking
        self.showsProgress = showsProgress
        self.isAdjustable = isAdjustable
        self.format = format
        self.drag = drag
        self.commit = commit
        self.typed = typed
        self.beforeValue = beforeValue()
        self.afterValue = afterValue()
    }

    var body: some View {
        let shown = held ?? value
        let steps = SliderSteps(range: range, step: step)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(title)
                Spacer(minLength: 8)
                if showsProgress, held != nil, !editing, isWorking {
                    WriteSpinner()
                }
                beforeValue
                if let typed {
                    TypeableValue(title: title, text: format(shown), read: typed) { value in
                        guard value != shown else { return }
                        held = value
                        commit(value)
                    }
                } else {
                    Text(format(shown))
                        .font(.callout)
                        .monospacedDigit()
                }
                afterValue
            }
            // No `step:` here: it draws a tick for every step. Snap instead.
            Slider(value: Binding {
                shown
            } set: { newValue in
                let snapped = steps.snap(newValue)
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
}

/// A value that turns into a text field when it's clicked. Return sets what
/// was typed; Escape, or going anywhere else, leaves it as it was.
private struct TypeableValue: View {
    let title: String
    let text: String
    /// The value in what was typed, or `nil` if there isn't one.
    let read: (String) -> Double?
    let commit: (Double) -> Void

    @State private var draft: String?
    @State private var hovering = false
    @FocusState private var isFocused: Bool
    @AccessibilityFocusState private var isSpoken: Bool

    var body: some View {
        if let draft {
            TextField(title, text: Binding { draft } set: { self.draft = $0 })
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
                .labelsHidden()
                .frame(width: 84)
                // No taller than the text it stands in for.
                .padding(.vertical, -3)
                .focused($isFocused)
                .onAppear { isFocused = true }
                .onSubmit(submit)
                .onExitCommand(perform: stop)
                .onChange(of: isFocused) { _, isFocused in
                    if !isFocused { self.draft = nil }
                }
                .accessibilityHint("Return sets it, Escape cancels")
        } else {
            Button {
                draft = text
            } label: {
                Text(text)
                    .font(.callout)
                    .monospacedDigit()
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(hovering ? AnyShapeStyle(.fill.tertiary) : AnyShapeStyle(.clear),
                                in: .rect(cornerRadius: 5, style: .continuous))
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            // The text stays in line with the values in other rows.
            .padding(.horizontal, -6)
            .padding(.vertical, -2)
            .onHover { hovering = $0 }
            .pointerStyle(.horizontalText)
            .help("Click to type a value")
            .accessibilityLabel(title)
            .accessibilityValue(text)
            .accessibilityHint("Type a value")
            .accessibilityFocused($isSpoken)
        }
    }

    private func submit() {
        guard let draft, let value = read(draft) else {
            NSSound.beep()
            isFocused = true
            return
        }
        commit(value)
        stop()
    }

    private func stop() {
        draft = nil
        hovering = false
        isSpoken = true
    }
}

// MARK: Light

/// The colour of light at a temperature, from the light's warmest to its
/// coolest, with a deeper amber than life so it reads as a fill.
enum LightTint {
    private static let stops: [(kelvin: Double, red: Double, green: Double, blue: Double)] = [
        (2900, 255, 132, 28), (3400, 255, 160, 62), (4200, 255, 200, 128),
        (5000, 255, 234, 204), (5600, 246, 248, 255), (7000, 150, 192, 255),
    ]

    static func color(kelvin: Double) -> Color {
        let upper = max(1, stops.firstIndex { $0.kelvin >= kelvin } ?? stops.count - 1)
        let from = stops[upper - 1], to = stops[upper]
        let share = min(1, max(0, (kelvin - from.kelvin) / (to.kelvin - from.kelvin)))
        func mix(_ from: Double, _ to: Double) -> Double { (from + (to - from) * share) / 255 }
        return Color(.sRGB, red: mix(from.red, to.red), green: mix(from.green, to.green), blue: mix(from.blue, to.blue))
    }

    /// Warm to cool across the light's whole range.
    static let gradient: LinearGradient = {
        let range = KeyLightCommand.temperatureRange.asDoubles
        let span = range.upperBound - range.lowerBound
        return LinearGradient(
            stops: stops.map { .init(color: color(kelvin: $0.kelvin), location: ($0.kelvin - range.lowerBound) / span) },
            startPoint: .leading, endPoint: .trailing)
    }()
}

extension ClosedRange<Int> {
    /// For a slider, which works in `Double`.
    var asDoubles: ClosedRange<Double> { Double(lowerBound)...Double(upperBound) }
}

/// The thick slider for the key light: brightness as a white fill, or
/// temperature as a knob on the colours it can take. It has the system
/// slider's behaviour: drag from anywhere on it, arrow keys, VoiceOver.
///
/// `drag` gets each value while it's dragged and `commit` the last one.
/// `adjust` gets each step made without a drag, to set and save at once.
struct CapsuleSlider: View {
    enum Look {
        case brightness, temperature
    }

    let title: String
    let look: Look
    let value: Double
    let range: ClosedRange<Double>
    var step: Double = 1
    /// The value as VoiceOver reads it.
    let spokenValue: String
    /// Grey while the light is off.
    var isLit = true
    let drag: (Double) -> Void
    let adjust: (Double) -> Void
    let commit: (Double) -> Void

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var scheme
    @FocusState private var isFocused: Bool
    @State private var width: CGFloat = 0
    /// How far from the knob's middle it was picked up, while it's dragged,
    /// and where that drag began.
    @State private var grip: CGFloat?
    @State private var dragStart: CGPoint?
    /// The drag has changed the value. A click on the knob alone doesn't, so
    /// it doesn't take over from Auto.
    @State private var hasMoved = false

    private static let height: CGFloat = 26

    var body: some View {
        ZStack(alignment: .leading) {
            switch look {
            case .brightness: brightness
            case .temperature: temperature
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: Self.height)
        .overlay {
            if isFocused {
                Capsule()
                    .stroke(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 3)
                    .padding(-2.5)
            }
        }
        .opacity(isEnabled ? 1 : 0.5)
        .contentShape(.capsule)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .gesture(dragging)
        // As the system's slider: Tab reaches it with keyboard navigation on.
        .focusable(isEnabled, interactions: .activate)
        .focusEffectDisabled()
        .focused($isFocused)
        .onKeyPress(keys: [.leftArrow, .downArrow, .rightArrow, .upArrow], phases: [.down, .repeat]) { press in
            move(by: press.key == .rightArrow || press.key == .upArrow ? step : -step)
            return .handled
        }
        .accessibilityElement()
        .accessibilityLabel(title)
        .accessibilityValue(spokenValue)
        .accessibilityAdjustableAction { direction in
            // About a twentieth of the range, so it doesn't take a hundred.
            let stride = steps.snap(range.lowerBound + (range.upperBound - range.lowerBound) / 20) - range.lowerBound
            switch direction {
            case .increment: move(by: stride)
            case .decrement: move(by: -stride)
            @unknown default: break
            }
        }
    }

    private var steps: SliderSteps { SliderSteps(range: range, step: step) }

    private func move(by amount: Double) {
        let next = steps.snap(value + amount)
        if next != value { adjust(next) }
    }

    // MARK: Dragging

    private var travel: CGFloat { max(1, width - Self.height) }
    /// The knob's middle, measured from the leading end of its travel.
    private var knob: CGFloat {
        let share = (value - range.lowerBound) / (range.upperBound - range.lowerBound)
        return travel * min(1, max(0, share))
    }

    private var dragging: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { drag in
                let start = drag.startLocation.x - Self.height / 2
                // One that comes back to where it began is still the same drag.
                if drag.translation == .zero, drag.startLocation != dragStart {
                    // A drag that was interrupted never ended.
                    dragStart = drag.startLocation
                    self.grip = nil
                    hasMoved = false
                }
                // Picked up by the knob it stays under the pointer; anywhere
                // else it comes to the pointer.
                let grip = grip ?? (abs(start - knob) <= Self.height / 2 ? start - knob : 0)
                self.grip = grip
                let next = value(at: drag.location.x - Self.height / 2 - grip)
                guard next != value else { return }
                hasMoved = true
                self.drag(next)
            }
            .onEnded { drag in
                if hasMoved { commit(value(at: drag.location.x - Self.height / 2 - (grip ?? 0))) }
                grip = nil
                dragStart = nil
                hasMoved = false
            }
    }

    private func value(at position: CGFloat) -> Double {
        steps.snap(range.lowerBound + (range.upperBound - range.lowerBound) * position / travel)
    }

    // MARK: Drawing

    @ViewBuilder private var brightness: some View {
        Capsule().fill(.fill.secondary)
        // White on a light card needs an edge.
        let needsEdge = isLit && scheme == .light
        Capsule()
            .fill(isLit ? Color.white.opacity(0.95) : scheme == .dark ? .white.opacity(0.35) : .gray.opacity(0.45))
            .padding(needsEdge ? 0.5 : 0)
            .background(.black.opacity(needsEdge ? 0.2 : 0), in: .capsule)
            .frame(width: Self.height + knob)
            .overlay(alignment: .leading) {
                glyph("sun.max.fill").frame(width: Self.height, height: Self.height)
            }
    }

    @ViewBuilder private var temperature: some View {
        Capsule().fill(LightTint.gradient).opacity(isLit ? 1 : 0.28)
        Circle()
            .fill(.white.opacity(isLit ? 1 : 0.6))
            .padding(2)
            .shadow(color: .black.opacity(0.35), radius: 1.5, y: 0.5)
            .overlay { glyph("thermometer.medium") }
            .frame(width: Self.height, height: Self.height)
            .offset(x: knob)
    }

    private func glyph(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.black.opacity(isLit ? 0.62 : 0.7))
    }
}

/// A capsule slider under its name and value.
struct CapsuleSliderRow<BeforeValue: View>: View {
    /// As shown beside the name, such as "Auto · 42%".
    let value: String
    let slider: CapsuleSlider
    /// Primary on a glass panel, where secondary is too faint.
    var valueStyle = HierarchicalShapeStyle.secondary
    @ViewBuilder let beforeValue: BeforeValue

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(slider.title)
                Spacer(minLength: 8)
                beforeValue
                Text(value)
                    .monospacedDigit()
                    .foregroundStyle(valueStyle)
                    .accessibilityHidden(true)
            }
            slider
        }
    }
}

extension CapsuleSlider {
    /// The key light's brightness, 1 to 100%.
    static func brightness(_ percent: Int, isLit: Bool = true, spokenPrefix: String = "",
                           drag: @escaping (Int) -> Void, adjust: @escaping (Int) -> Void,
                           commit: @escaping (Int) -> Void) -> CapsuleSlider {
        CapsuleSlider(title: "Brightness", look: .brightness, value: Double(percent),
                      range: KeyLightAutomation.brightnessRange.asDoubles,
                      spokenValue: "\(spokenPrefix)\(percent) percent", isLit: isLit,
                      drag: { drag(Int($0)) }, adjust: { adjust(Int($0)) }, commit: { commit(Int($0)) })
    }

    /// The key light's temperature, 2900 to 7000 K.
    static func temperature(_ kelvin: Int, isLit: Bool = true, spokenPrefix: String = "",
                            drag: @escaping (Int) -> Void, adjust: @escaping (Int) -> Void,
                            commit: @escaping (Int) -> Void) -> CapsuleSlider {
        CapsuleSlider(title: "Temperature", look: .temperature, value: Double(kelvin),
                      range: KeyLightCommand.temperatureRange.asDoubles, step: Double(KeyLightCommand.temperatureStep),
                      spokenValue: "\(spokenPrefix)\(kelvin) Kelvin", isLit: isLit,
                      drag: { drag(Int($0)) }, adjust: { adjust(Int($0)) }, commit: { commit(Int($0)) })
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
