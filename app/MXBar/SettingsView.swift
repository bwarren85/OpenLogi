import AppKit
import Carbon.HIToolbox
import SwiftUI

/// MXBar's settings window.
struct SettingsView: View {
    @Environment(FloatingPreview.self) private var floating

    var body: some View {
        @Bindable var floating = floating
        Form {
            Section {
                LabeledContent("Show or hide") {
                    ShortcutRecorder()
                }
                Toggle("Snap to screen corners", isOn: $floating.snapsToCorners)
            } header: {
                Text("Floating preview")
            } footer: {
                Text("The shortcut works from any app. To use a mouse button, give it the same keyboard shortcut in the mouse's button settings.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Shows the floating preview's shortcut; click to record a new one.
private struct ShortcutRecorder: View {
    @Environment(FloatingPreview.self) private var floating
    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        HStack(spacing: 6) {
            Button {
                recording ? stopRecording() : startRecording()
            } label: {
                Text(recording ? "Type a shortcut…" : (floating.shortcut?.label ?? "None"))
                    .monospacedDigit()
                    .frame(minWidth: 110)
            }
            .help(recording ? "Press Esc to cancel" : "Click, then type a new shortcut")
            if floating.shortcut != nil, !recording {
                Button("Clear") { floating.setShortcut(nil) }
            }
            if floating.shortcut != .defaultFloatingPreview, !recording {
                Button("Reset") { floating.setShortcut(.defaultFloatingPreview) }
            }
        }
        .onDisappear(perform: stopRecording)
    }

    private func startRecording() {
        recording = true
        floating.suspendShortcut()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if Int(event.keyCode) == kVK_Escape {
                stopRecording()
                return nil
            }
            guard let combo = KeyCombo(event: event) else {
                NSSound.beep()
                return nil
            }
            floating.setShortcut(combo)
            stopRecording(resume: false)
            return nil
        }
    }

    private func stopRecording() {
        stopRecording(resume: true)
    }

    private func stopRecording(resume: Bool) {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if recording, resume { floating.resumeShortcut() }
        recording = false
    }
}
