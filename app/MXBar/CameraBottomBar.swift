import SwiftUI

/// Under the camera's picture: its profiles, and how the picture is shown.
/// Two glass capsules, for the stage's `GlassEffectContainer`, and under them
/// a line naming the profile that changes to the camera are saved to.
struct CameraBottomBar: View {
    /// Without it there are no profiles to show, but the picture's own
    /// controls don't depend on the camera's settings being read.
    let panel: CameraPanel?
    /// Whether there were profiles of the user's own when the camera's
    /// settings were last read, for while they're being read again.
    var hadOwnProfiles = false

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 12) {
                if let panel {
                    ProfileGroup(panel: panel)
                }
                PictureGroup()
            }
            // Its room is kept while any profile could take changes, so
            // neither choosing another one nor the settings arriving after a
            // reconnect resizes the picture.
            if panel?.hasOwnProfiles ?? hadOwnProfiles {
                SaveLine(profile: panel?.saveTarget)
            }
        }
    }
}

/// Which profile changes to the camera are saved to. Only the camera's: the
/// light, and how the preview is shown, belong to no profile.
private struct SaveLine: View {
    /// `nil` while the selected profile takes no changes.
    let profile: String?

    var body: some View {
        Text(profile.map { "Camera changes save to \($0)" } ?? " ")
            .font(.callout)
            .lineLimit(1)
            .truncationMode(.middle)
            .frame(maxWidth: 420)
            .help(profile.map {
                "Changes to the camera’s settings are saved to “\($0)” as you make them. "
                    + "Resolution and frame rate are kept for the camera, not in a profile."
            } ?? "")
            .accessibilityHidden(profile == nil)
    }
}

private extension View {
    /// One of the bar's groups.
    func bottomBarGroup() -> some View {
        self
            .padding(.horizontal, 6)
            .frame(height: 36)
            .glassEffect(.regular, in: .capsule)
    }
}

// MARK: Profiles

/// The camera's profiles side by side, or in one menu where they don't fit.
private struct ProfileGroup: View {
    /// Optional so the bar can be previewed without starting the bridge.
    @Environment(CameraModel.self) private var camera: CameraModel?
    let panel: CameraPanel

    @State private var naming: Naming?
    @State private var draftName = ""

    private enum Naming {
        case new
        case rename(String)

        var title: String {
            switch self {
            case .new: "Save the camera's current settings as a profile"
            case .rename(let name): "Rename “\(name)”"
            }
        }

        var confirmLabel: String {
            switch self {
            case .new: "Save"
            case .rename: "Rename"
            }
        }
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            tabs
            menu
        }
        .help("Changes made while a saved profile is selected are saved to it. The camera gets the selected profile back whenever it reconnects.")
        .alert(naming?.title ?? "", isPresented: isNaming, presenting: naming) { mode in
            TextField("Name", text: $draftName)
            Button(mode.confirmLabel) { finish(mode) }
                .keyboardShortcut(.defaultAction)
            Button("Cancel", role: .cancel) {}
        }
    }

    private var tabs: some View {
        HStack(spacing: 4) {
            if panel.activeProfile == nil {
                Chip(title: "Custom", isSelected: true) {}
                    .allowsHitTesting(false)
                    // It only says what's selected.
                    .accessibilityRemoveTraits(.isButton)
                    .accessibilityAddTraits(.isStaticText)
            }
            ForEach(panel.profiles, id: \.id) { profile in
                Chip(title: profile.displayName, isSelected: panel.activeProfile == profile.id) {
                    camera?.applyProfile(profile.id)
                }
            }
            Menu {
                actions
            } label: {
                Label("Profile Actions", systemImage: "ellipsis")
                    .labelStyle(.iconOnly)
                    .frame(width: 24, height: 24)
                    .contentShape(.rect)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
        }
        .fixedSize()
        .bottomBarGroup()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Profile")
    }

    private var menu: some View {
        Menu {
            if panel.activeProfile == nil {
                Toggle("Custom", isOn: .constant(true))
                    .disabled(true)
            }
            ForEach(panel.profiles, id: \.id) { profile in
                Toggle(profile.displayName, isOn: Binding {
                    panel.activeProfile == profile.id
                } set: { _ in camera?.applyProfile(profile.id) })
            }
            Divider()
            actions
        } label: {
            HStack(spacing: 6) {
                Text(activeName)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
            }
            .padding(.horizontal, 8)
            .frame(maxHeight: .infinity)
            .contentShape(.rect)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .bottomBarGroup()
        .accessibilityLabel("Profile, \(activeName)")
    }

    @ViewBuilder private var actions: some View {
        Button("Save as New…") {
            draftName = ""
            naming = .new
        }
        if let active = activeCustom {
            Button("Rename…") {
                draftName = active
                naming = .rename(active)
            }
            Button("Delete", role: .destructive) { camera?.deleteProfile(active) }
        }
    }

    private var activeName: String {
        panel.profiles.first { $0.id == panel.activeProfile }?.displayName ?? "Custom"
    }

    private var activeCustom: String? {
        guard let active = panel.activeProfile,
              panel.profiles.contains(where: { $0.id == active && !$0.builtin }) else { return nil }
        return active
    }

    private var isNaming: Binding<Bool> {
        Binding { naming != nil } set: { if !$0 { naming = nil } }
    }

    private func finish(_ mode: Naming) {
        switch mode {
        case .new: camera?.saveProfile(named: draftName)
        case .rename(let name): camera?.renameProfile(name, to: draftName)
        }
    }
}

// MARK: Picture

/// Mirror, Grid and Pop Out.
private struct PictureGroup: View {
    @Environment(CameraPreview.self) private var preview
    /// Optional because making one takes its keyboard shortcut, which a
    /// preview of the bar shouldn't.
    @Environment(FloatingPreview.self) private var floating: FloatingPreview?

    var body: some View {
        @Bindable var preview = preview
        let isFloating = floating?.isShown == true
        HStack(spacing: 4) {
            Toggle(isOn: $preview.mirrored) {
                label("Mirror", systemImage: "arrow.left.and.right.righttriangle.left.righttriangle.right")
            }
            .help("Mirror the preview")
            Toggle(isOn: $preview.showsGrid) {
                label("Grid", systemImage: "squareshape.split.3x3")
            }
            .help("Show a framing grid")
            Button {
                floating?.toggle()
            } label: {
                label(isFloating ? "Hide Floating Preview" : "Pop Out", systemImage: isFloating ? "pip.exit" : "pip.enter")
            }
            .help(isFloating ? "Hide the floating preview" : "Show the preview in a floating window")
        }
        .toggleStyle(.button)
        .buttonBorderShape(.capsule)
        .labelStyle(.iconOnly)
        .disabled(preview.modes.isEmpty)
        .fixedSize()
        .bottomBarGroup()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Picture")
    }

    /// The symbols differ in size; their buttons don't.
    private func label(_ title: String, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .frame(width: 20)
    }
}

#if DEBUG
#Preview("Three profiles", traits: .fixedLayout(width: 860, height: 90)) {
    PreviewBar(names: ["Default", "Meeting", "Desk"])
}

#Preview("Three profiles, none selected", traits: .fixedLayout(width: 860, height: 90)) {
    PreviewBar(names: ["Default", "Meeting", "Desk"], selected: nil)
}

#Preview("Twelve profiles", traits: .fixedLayout(width: 860, height: 90)) {
    PreviewBar(names: (1...12).map { "Profile number \($0)" })
}

private struct PreviewBar: View {
    let names: [String]
    var selected: Int? = 1

    var body: some View {
        GlassEffectContainer(spacing: 6) {
            CameraBottomBar(panel: CameraPanel(
                controls: [], autos: [], fov: .wide,
                profiles: names.map { Profile(id: $0, builtin: false) },
                activeProfile: selected.map { names[$0] }, previewMode: nil, slowLink: nil))
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(CameraPreview())
    }
}
#endif
