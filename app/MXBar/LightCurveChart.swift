import SwiftUI

/// The day's light as one chart: the curve's height is brightness and its fill
/// is the colour of the light. It draws the same `level(at:sun:)` the light
/// follows. Points can be dragged, moved with the arrow keys and deleted.
struct LightCurveChart: View {
    let curve: LightCurve
    let sun: SunTimes
    /// Minutes after midnight.
    let now: Double
    let selected: Int?
    /// `nil` deselects.
    let select: (Int?) -> Void
    /// A point is picked up, dragged, then let go.
    let begin: () -> Void
    let drag: (LightCurve, LightCurveEdit) -> Void
    let commit: (LightCurve, LightCurveEdit) -> Void
    /// A step from the keyboard or VoiceOver, to save at once.
    let adjust: (LightCurve, LightCurveEdit) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focused: Int?
    @State private var width: CGFloat = 0
    /// From the pointer to the middle of the point it picked up.
    @State private var grip: CGSize?
    /// Where that drag began.
    @State private var dragStart: CGPoint?
    /// The curve as last dragged, to save when the point is let go.
    @State private var dragged: LightCurve?
    /// How far across the plot the pointer is, while it's over it.
    @State private var hover: CGFloat?

    private static let height: CGFloat = 150
    /// Room for the percentages beside the plot.
    private static let gutter: CGFloat = 42
    private static let space = "plot"

    var body: some View {
        let samples = Samples(curve: curve, sun: sun)
        VStack(alignment: .leading, spacing: 0) {
            nowTag
            plot(samples)
                .frame(height: Self.height)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
                .padding(.trailing, Self.gutter)
                .overlay(alignment: .topTrailing) { percentages }
            axis
                .padding(.top, 8)
        }
        // A click anywhere but on a point. Behind them, so it never competes
        // with their drags.
        .background {
            Color.clear
                .contentShape(.rect)
                .onTapGesture { select(nil) }
        }
        // The keyboard goes with the selection, such as to a point just added.
        .onChange(of: selected) { _, id in
            if let id, focused != nil { focused = id }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Light through the day")
        .accessibilityAction(.escape) { select(nil) }
    }

    private func x(_ minute: Double) -> CGFloat { width * minute / LightCurve.dayMinutes }
    private func y(_ brightness: Double) -> CGFloat { Self.height * (1 - brightness / 100) }

    // MARK: The plot

    private func plot(_ samples: Samples) -> some View {
        let area = CurveShape(samples: samples, isClosed: true)
        let tint = samples.tint
        let points = curve.placed(sun)
        return ZStack(alignment: .topLeading) {
            Group {
                gridlines(.primary.opacity(0.1))
                ForEach([sun.sunrise, sun.sunset], id: \.self) { minute in
                    VerticalLine().stroke(.primary.opacity(0.28), style: StrokeStyle(lineWidth: 1, dash: [2, 3]))
                        .frame(width: 1)
                        .offset(x: x(minute))
                }
                area.fill(tint)
                    .mask(LinearGradient(colors: [.white.opacity(0.96), .white.opacity(0.76)],
                                         startPoint: .top, endPoint: .bottom))
                gridlines(.black.opacity(0.16)).clipShape(area)
                // Pale light needs an edge against a light card.
                CurveShape(samples: samples, isClosed: false)
                    .stroke(.black.opacity(0.25), style: StrokeStyle(lineWidth: 3.5, lineJoin: .round))
                CurveShape(samples: samples, isClosed: false)
                    .stroke(tint, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                Rectangle().fill(.primary)
                    .frame(width: 1.5)
                    // Up to the tag above, without making the plot taller.
                    .padding(.top, -6)
                    .offset(x: x(now) - 0.75)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            // Behind the points, so it never competes with their drags.
            Color.clear
                .contentShape(.rect)
                .onTapGesture { select(nil) }
                .onContinuousHover(coordinateSpace: .named(Self.space)) { phase in
                    switch phase {
                    case .active(let location): hover = location.x
                    case .ended: hover = nil
                    }
                }
            ForEach(points, id: \.point.id) { placed in
                handle(placed)
            }
            underPointer
                .allowsHitTesting(false)
                // VoiceOver reads each point's values from the point.
                .accessibilityHidden(true)
            if let selected, let placed = points.first(where: { $0.point.id == selected }) {
                values(of: placed, among: points, samples)
            }
        }
        .coordinateSpace(.named(Self.space))
    }

    private func gridlines(_ color: Color) -> some View {
        ZStack(alignment: .top) {
            ForEach([0.0, 50, 100], id: \.self) { percent in
                Rectangle().fill(color).frame(height: 1).offset(y: y(percent) - 0.5)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// The curve under the pointer: a mark on it and its time and values,
    /// above the curve where there's room and below it where there isn't.
    @ViewBuilder private var underPointer: some View {
        if let hover, grip == nil, width > 0 {
            let minute = min(LightCurve.dayMinutes, max(0, Double(hover / width) * LightCurve.dayMinutes))
            let level = curve.level(at: minute, sun: sun)
            let spot = CGPoint(x: x(minute), y: y(level.brightness))
            Circle().fill(.primary)
                .frame(width: 5, height: 5)
                .position(spot)
            Text(verbatim: "\(Self.clock(minute)) · \(level.percent)% · \(level.steppedKelvin) K")
                .font(.callout)
                .monospacedDigit()
                .fixedSize()
                .chartTag()
                .position(x: min(max(Self.hoverTagHalfWidth, spot.x), max(Self.hoverTagHalfWidth, width - Self.hoverTagHalfWidth)),
                          y: spot.y > 34 ? spot.y - 22 : spot.y + 22)
        }
    }

    /// Half the pointer's tag at its widest.
    private static let hoverTagHalfWidth: CGFloat = 84

    // MARK: Points

    private func handle(_ placed: LightCurve.Placed) -> some View {
        let point = placed.point, isSelected = point.id == selected
        return Circle()
            .fill(LightTint.color(kelvin: Double(point.kelvin)))
            .frame(width: isSelected ? 9 : 6, height: isSelected ? 9 : 6)
            .padding(1.5)
            .background(Color(white: 0.13), in: .circle)
            .overlay {
                if isSelected { Circle().stroke(Color.accentColor, lineWidth: 2).padding(-1) }
            }
            .overlay {
                if isSelected, focused == point.id {
                    Circle().stroke(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 3).padding(-5)
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: isSelected)
            .frame(width: 26, height: 26)
            .contentShape(.circle)
            .pointerStyle(grip == nil ? .grabIdle : .grabActive)
            .gesture(dragging(placed))
            .focusable()
            .focusEffectDisabled()
            .focused($focused, equals: point.id)
            // A Mac's Delete key sends U+007F, which `.delete` isn't.
            .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow, .delete, "\u{7F}", .deleteForward],
                        phases: [.down, .repeat]) { press in
                // Focus can be on a point that isn't selected, unseen.
                guard isSelected else { return .ignored }
                switch press.key {
                case .leftArrow: move(placed, by: -LightCurve.placeStep)
                case .rightArrow: move(placed, by: LightCurve.placeStep)
                case .upArrow: brighten(point, by: 1)
                case .downArrow: brighten(point, by: -1)
                default: delete(point)
                }
                return .handled
            }
            .onKeyPress(keys: [.space, .return]) { _ in
                guard !isSelected else { return .ignored }
                select(point.id)
                return .handled
            }
            .onChange(of: focused == point.id) { _, isFocused in
                if isFocused, Self.isTabbing { select(point.id) }
            }
            .accessibilityElement()
            .accessibilityLabel("Light point")
            .accessibilityValue(point.spoken)
            .accessibilityHint("Adjusts brightness. Actions move or delete it.")
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: brighten(point, by: 5)
                case .decrement: brighten(point, by: -5)
                @unknown default: break
                }
            }
            .accessibilityAction { select(point.id) }
            .accessibilityAction(named: "Move Earlier") { move(placed, by: -LightCurve.placeStep) }
            .accessibilityAction(named: "Move Later") { move(placed, by: LightCurve.placeStep) }
            .accessibilityAction(named: "Delete") { delete(point) }
            .position(x: x(placed.minute), y: y(Double(point.brightness)))
    }

    /// The keyboard is moving focus. The window also gives it to a point by
    /// itself as the page opens, which shouldn't select that one.
    private static var isTabbing: Bool {
        guard let event = NSApp.currentEvent, event.type == .keyDown else { return false }
        return event.specialKey == .tab || event.specialKey == .backTab
    }

    private func dragging(_ placed: LightCurve.Placed) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
            .onChanged { value in
                // One that comes back to where it began is still the same drag.
                if grip == nil || value.translation == .zero && value.startLocation != dragStart {
                    dragStart = value.startLocation
                    grip = CGSize(width: x(placed.minute) - value.startLocation.x,
                                  height: y(Double(placed.point.brightness)) - value.startLocation.y)
                    dragged = nil
                    begin()
                    focused = placed.point.id
                    select(placed.point.id)
                }
                guard value.translation != .zero || dragged != nil, let grip, width > 0 else { return }
                let minute = (value.location.x + grip.width) / width * LightCurve.dayMinutes
                let brightness = (1 - (value.location.y + grip.height) / Self.height) * 100
                var next = curve
                next.move(placed.point.id, to: LightCurve.snapped(minute, sun: sun), sun: sun)
                next.setBrightness(Int(max(0, min(100, brightness)).rounded()), of: placed.point.id)
                guard next != curve else { return }
                dragged = next
                drag(next, .movePoint(placed.point.id))
            }
            .onEnded { _ in
                if let dragged { commit(dragged, .movePoint(placed.point.id)) }
                grip = nil
                dragStart = nil
                dragged = nil
            }
    }

    private func move(_ placed: LightCurve.Placed, by minutes: Double) {
        change(.movePoint(placed.point.id)) { $0.move(placed.point.id, to: placed.minute + minutes, sun: sun) }
    }

    private func brighten(_ point: LightCurve.Point, by percent: Int) {
        change(.changeBrightness(point.id)) { $0.setBrightness(point.brightness + percent, of: point.id) }
    }

    private func delete(_ point: LightCurve.Point) { change(.deletePoint) { $0.remove(point.id) } }

    private func change(_ edit: LightCurveEdit, _ change: (inout LightCurve) -> Void) {
        var next = curve
        change(&next)
        if next != curve { adjust(next, edit) }
    }

    /// The selected point's values, off the other points and the line where
    /// there's room.
    private func values(of selected: LightCurve.Placed, among points: [LightCurve.Placed], _ samples: Samples) -> some View {
        func middle(_ placed: LightCurve.Placed) -> CGPoint {
            CGPoint(x: x(placed.minute), y: y(Double(placed.point.brightness)))
        }
        let line = samples.levels.enumerated().map { index, level in
            CGPoint(x: x(Double(index) * Samples.step), y: y(level.brightness))
        }
        let center = ChartTagPlacement(plot: CGSize(width: width, height: Self.height))
            .center(for: middle(selected), others: points.filter { $0 != selected }.map(middle), line: line)
        return Text(verbatim: "\(selected.point.brightness)% · \(selected.point.kelvin) K")
            .font(.callout)
            .monospacedDigit()
            .fixedSize()
            .chartTag()
            .position(center)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    // MARK: Around it

    private var nowTag: some View {
        let level = curve.level(at: now, sun: sun)
        return Text(verbatim: "Now · \(level.percent)% · \(level.steppedKelvin) K")
            .font(.callout)
            .monospacedDigit()
            .fixedSize()
            .chartTag()
            .accessibilityLabel("Now, \(level.percent) percent, \(level.steppedKelvin) Kelvin")
            // Over the line, and never past either end of the chart.
            .position(x: min(width + Self.gutter - 66, max(66, x(now))), y: 11)
            .frame(height: 28, alignment: .top)
            .allowsHitTesting(false)
    }

    private var percentages: some View {
        ZStack(alignment: .topLeading) {
            ForEach([100, 50, 0], id: \.self) { percent in
                Text("\(percent)%")
                    .fixedSize()
                    .offset(y: y(Double(percent)) - 6.5)
            }
        }
        .font(.caption)
        .monospacedDigit()
        .frame(width: Self.gutter - 6, height: Self.height, alignment: .topLeading)
        .accessibilityHidden(true)
    }

    /// Midnight and noon give way to a sunrise or sunset next to them.
    private var axis: some View {
        let suns = [x(sun.sunrise), x(sun.sunset)].map { min(width - 8, max(30, $0)) }
        func hasRoom(_ x: CGFloat) -> Bool { suns.allSatisfy { abs($0 - x) > 50 } }
        return ZStack {
            if hasRoom(15) { Text(Self.hour(0)).position(x: 15, y: 7) }
            if hasRoom(width / 2) { Text("Noon").position(x: width / 2, y: 7) }
            if hasRoom(width + 6) { Text(Self.hour(0)).position(x: width + 6, y: 7) }
            sunMark("sunrise.fill", "Sunrise", sun.sunrise).position(x: suns[0], y: 7)
            sunMark("sunset.fill", "Sunset", sun.sunset).position(x: suns[1], y: 7)
        }
        .fixedSize(horizontal: false, vertical: true)
        .font(.caption)
        .monospacedDigit()
        .frame(height: 14)
        // The location row under the chart says the sun's times.
        .accessibilityHidden(true)
    }

    private func sunMark(_ symbol: String, _ name: String, _ minute: Double) -> some View {
        HStack(spacing: 3) {
            Image(systemName: symbol)
            Text(Self.clock(minute))
        }
        .fixedSize()
        .help(name)
    }

    private static func date(_ minute: Double) -> Date {
        Calendar.current.date(bySettingHour: Int(minute) / 60, minute: Int(minute) % 60, second: 0, of: .now) ?? .now
    }

    static func clock(_ minute: Double) -> String { date(minute).formatted(date: .omitted, time: .shortened) }
    private static func hour(_ hour: Int) -> String { date(Double(hour * 60)).roughTime() }
}

private extension View {
    /// A value over the chart. It can cover the curve, so it's opaque: a plain
    /// colour, as the `.background` style lets the curve through on glass. The
    /// grey sets it apart from the glass.
    func chartTag() -> some View {
        self
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(Color(nsColor: .windowBackgroundColor).mix(with: .gray, by: 0.4), in: .capsule)
    }
}

/// The curve every few minutes, as drawn.
private struct Samples: Equatable {
    let levels: [LightCurve.Level]
    static let step = 5.0

    init(curve: LightCurve, sun: SunTimes) {
        levels = stride(from: 0, through: LightCurve.dayMinutes, by: Self.step).map { curve.level(at: $0, sun: sun) }
    }

    /// The light's colour at each time of day.
    var tint: LinearGradient {
        let stops = stride(from: 0, to: levels.count, by: 3).map { index in
            Gradient.Stop(color: LightTint.color(kelvin: levels[index].kelvin),
                          location: Double(index) / Double(levels.count - 1))
        }
        return LinearGradient(stops: stops, startPoint: .leading, endPoint: .trailing)
    }
}

private struct CurveShape: Shape {
    let samples: Samples
    let isClosed: Bool

    func path(in rect: CGRect) -> Path {
        let across = rect.width / CGFloat(samples.levels.count - 1)
        var path = Path()
        path.addLines(samples.levels.enumerated().map { index, level in
            CGPoint(x: rect.minX + CGFloat(index) * across, y: rect.minY + rect.height * (1 - level.brightness / 100))
        })
        if isClosed {
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
        return path
    }
}

private struct VerticalLine: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        }
    }
}
