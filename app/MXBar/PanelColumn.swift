import SwiftUI

/// The settings beside a device: glass panels in a column that scrolls.
struct PanelColumn<Content: View>: View {
    @ViewBuilder let content: Content

    /// Room around the panels for the glass's edge and shadow, which the
    /// scroll view would clip, and at the top for the fade.
    private static var margin: CGFloat { 24 }

    var body: some View {
        ScrollView {
            PanelStack { content }
                .padding(Self.margin)
        }
        .frame(width: Design.panelColumnWidth + 2 * Self.margin)
        // Panels fade out below the toolbar. The system's edge effect draws a
        // band as wide as the column instead, with hard sides over a picture.
        .scrollEdgeEffectHidden(true, for: .top)
        .mask {
            VStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
                    .frame(height: Self.margin)
                Color.black
            }
        }
        .padding(.horizontal, -Self.margin)
        .anchorPreference(key: PanelColumnBounds.self, value: .bounds) { $0 }
    }
}

/// The settings beside a device as one glass surface, the column's full
/// height: a header that stays put, and a section that scrolls under it.
/// What's inside is rows and quiet fills, never glass.
struct InspectorColumn<Header: View, Content: View>: View {
    /// Changes when another section is shown, which starts from its top.
    let section: AnyHashable
    @ViewBuilder let header: Header
    @ViewBuilder let content: Content

    /// Rows have gone under the header.
    @State private var isScrolled = false

    /// A page with one section has nothing to put above it.
    private var hasHeader: Bool { Header.self != EmptyView.self }

    /// Between the surface's edge and what's in it.
    private static var padding: CGFloat { 14 }
    /// Between one group of rows and the next.
    private static var groupGap: CGFloat { 18 }
    /// From the header to the line under it, which the rows stop at.
    private static var headerGap: CGFloat { 8 }

    var body: some View {
        VStack(spacing: 0) {
            if hasHeader {
                header
                    .padding([.horizontal, .top], Self.padding)
                    .padding(.bottom, Self.headerGap)
                // Only once there's something under it to set the header
                // apart from. A mask that fades the rows out instead flattens
                // the quiet fills among them to plain black or white.
                Divider()
                    .padding(.horizontal, Self.padding)
                    .opacity(isScrolled ? 1 : 0)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: Self.groupGap) { content }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding([.horizontal, .bottom], Self.padding)
                    .padding(.top, hasHeader ? Self.padding - Self.headerGap : Self.padding)
            }
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y > 0.5 } action: { isScrolled = $1 }
            .id(section)
            // The system's edge effect is for rows passing under a bar.
            .scrollEdgeEffectHidden(true, for: .top)
        }
        // A section starts from its top, with nothing under the header.
        .onChange(of: section) { isScrolled = false }
        .frame(width: Design.panelColumnWidth)
        .frame(maxHeight: .infinity)
        // Rows scrolled to the surface's edge stop at its corners.
        .clipShape(.rect(cornerRadius: Design.panelRadius, style: .continuous))
        .glassEffect(.regular, in: .rect(cornerRadius: Design.panelRadius, style: .continuous))
        // In line with the banner above the stage and the bar under it.
        .padding(.top, 12)
        .padding(.bottom, 24)
        .anchorPreference(key: PanelColumnBounds.self, value: .bounds) { $0 }
    }
}

/// Where the page's `PanelColumn` is, for the light behind it.
private struct PanelColumnBounds: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = value ?? nextValue()
    }
}

extension View {
    /// A `StillLight` behind the `PanelColumn` in this page. It goes on the
    /// page, not the column: the light spills past the column, and a column's
    /// own background would draw over the picture or mouse beside it.
    func stillLightBehindPanels() -> some View {
        backgroundPreferenceValue(PanelColumnBounds.self) { bounds in
            GeometryReader { page in
                if let bounds {
                    let column = page[bounds]
                    StillLight()
                        .frame(width: column.width, height: column.height)
                        .offset(x: column.minX, y: column.minY)
                }
            }
        }
    }
}

/// The column's panels, one above another, in one glass container.
struct PanelStack<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        // Closer than the gap, so the panels never merge.
        GlassEffectContainer(spacing: Design.panelGap / 2) {
            VStack(spacing: Design.panelGap) { content }
        }
    }
}

/// A soft grey light behind a `PanelColumn`, so its glass has something to
/// pick up. It stays put while the panels scroll over it.
struct StillLight: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var scheme

    /// How far it spills past the column before it's gone.
    private static let spill: CGFloat = 90

    var body: some View {
        if !reduceTransparency {
            EllipticalGradient(colors: [light, light.opacity(0)], center: .center)
                .padding(-Self.spill)
                .ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private var light: Color {
        scheme == .dark ? Color(white: 0.62).opacity(0.225) : Color(white: 0.45).opacity(0.175)
    }
}

#if DEBUG
#Preview("Still light, dark") {
    PreviewColumn(scheme: .dark) { StillLight() }
}

#Preview("Still light, light") {
    PreviewColumn(scheme: .light) { StillLight() }
}

#Preview("Bright picture, dark") {
    PreviewColumn(scheme: .dark) { BrightPicture() }
}

#Preview("Bright picture, light") {
    PreviewColumn(scheme: .light) { BrightPicture() }
}

/// The kinds of row the panels hold, over what can be behind them.
private struct PreviewColumn<Backdrop: View>: View {
    let scheme: ColorScheme
    @ViewBuilder let backdrop: Backdrop
    @State private var isOn = true
    @State private var isAuto = true
    @State private var choice = 1
    @State private var isExpanded = true

    var body: some View {
        PanelColumn {
            SettingsCard(title: "Framing", note: "Drag the preview to move the picture once zoomed in. Double-click it to reset.") {
                SettingRow(title: "Field of view") {
                    Picker("Field of view", selection: $choice) {
                        Text("90°").tag(0)
                        Text("78°").tag(1)
                        Text("65°").tag(2)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
                slider("Zoom", 40)
                slider("Pan", 50).disabled(true)
                Button("Reset Framing") {}
                    .controlSize(.small)
            }
            SettingsCard(title: "Exposure") {
                SliderRow(title: "Exposure", value: 30, range: 0...100, isWorking: false, isAdjustable: false,
                          format: { "\(Int($0))%" }, commit: { _ in }, afterValue: {
                              Toggle("Auto", isOn: $isAuto)
                                  .toggleStyle(.button)
                                  .controlSize(.small)
                          })
                SwitchRow(title: "Low-light compensation", isOn: $isOn)
            }
            DisclosureCard(title: "Advanced", isExpanded: $isExpanded) {
                SettingRow(title: "Presets") {
                    HStack(spacing: 6) {
                        Chip(title: "800", isSelected: false) {}
                        Chip(title: "1600", isSelected: true) {}
                        Button("Reset") {}.buttonStyle(.borderless)
                    }
                }
            }
        }
        .background { backdrop }
        .frame(width: 560, height: 620)
        .background(.windowBackground)
        .environment(\.colorScheme, scheme)
        .preferredColorScheme(scheme)
    }

    private func slider(_ title: String, _ value: Double) -> some View {
        SliderRow(title: title, value: value, range: 0...100, isWorking: false,
                  format: { "\(Int($0))%" }, commit: { _ in })
    }
}

/// The hardest thing to read over: bright, colourful and uneven.
private struct BrightPicture: View {
    var body: some View {
        MeshGradient(width: 3, height: 3, points: [
            [0, 0], [0.5, 0], [1, 0], [0, 0.4], [0.6, 0.5], [1, 0.6], [0, 1], [0.4, 1], [1, 1],
        ], colors: [
            .white, .cyan, .blue, .yellow, .white, .orange, .green, .black, .pink,
        ])
        .padding(-100)
    }
}
#endif
