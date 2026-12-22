import AppKit
import Carbon.HIToolbox
import SwiftUI

/// MXBar's settings window.
struct SettingsView: View {
    @Environment(FloatingPreview.self) private var floating
    @Environment(LoginItems.self) private var loginItems

    var body: some View {
        @Bindable var floating = floating
        Form {
            Section {
                Toggle("Open MXBar at login", isOn: Binding {
                    loginItems.opensAtLogin
                } set: { loginItems.setOpensAtLogin($0) })
                .disabled(!loginItems.isInstalled)
                if loginItems.agentNeedsApproval {
                    LabeledContent("Allow MXBar Agent so your buttons work") {
                        Button("Open Login Items") { loginItems.openLoginItemsSettings() }
                    }
                } else if loginItems.appIsOffInLoginItems {
                    LabeledContent("MXBar is switched off in Login Items") {
                        Button("Open Login Items") { loginItems.openLoginItemsSettings() }
                    }
                }
            } header: {
                Text("General")
            } footer: {
                Text(loginFooter)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Section {
                LabeledContent("Show or hide") {
                    ShortcutRecorder()
                }
                if let problem = floating.shortcutProblem {
                    Text(problem)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Toggle("Snap to screen corners", isOn: $floating.snapsToCorners)
            } header: {
                Text("Floating preview")
            } footer: {
                Text("The shortcut works from any app. To use a mouse button, give it the same keyboard shortcut in the mouse's button settings.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            KeyLightSettings()
        }
        .formStyle(.grouped)
        .onAppear { loginItems.refresh() }
        // Scrolls: the whole form is over 800 pt, too tall for a laptop's
        // screen with the Dock showing.
        .frame(width: 460, height: 680)
    }
}

extension SettingsView {
    private var loginFooter: String {
        if !loginItems.isInstalled {
            return "Only the copy of MXBar in Applications opens at login."
        }
        if let problem = loginItems.agentProblem ?? loginItems.problem {
            return problem
        }
        return "MXBar opens in the menu bar. Your mouse buttons work from login either way."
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
