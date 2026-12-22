import SwiftUI

// The home page's notices, each with the buttons that fix the problem. The
// menu bar panel only mentions a problem, and opens the home page.

/// macOS is waiting for the user to allow MXBar's login items.
struct ApprovalNotice: View {
    @Environment(LoginItems.self) private var loginItems

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
            VStack(alignment: .leading, spacing: 6) {
                Text("MXBar needs to be allowed in Login Items")
                Text("Until then the mice keep their default buttons after you log in.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Button("Open Login Items") { loginItems.openLoginItemsSettings() }
                    .controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 10)
    }
}

/// Registering MXBar Agent failed.
struct AgentSetupNoticeView: View {
    @Environment(LoginItems.self) private var loginItems
    let message: String

    var body: some View {
        ActionNotice(title: "MXBar Agent couldn't be set up", message: message) {
            Button("Open Login Items") { loginItems.openLoginItemsSettings() }
        }
    }
}

/// A permission MXBar Agent lacks, and what to do about it.
struct PermissionNoticeView: View {
    @Environment(AgentModel.self) private var model
    @Environment(\.openURL) private var openURL
    let notice: PermissionNotice

    var body: some View {
        ActionNotice(title: notice.title, message: notice.message) {
            HStack(spacing: 8) {
                if let url = notice.settingsURL {
                    Button("Open Privacy & Security") { openURL(url) }
                }
                if notice.kind == .accessibility {
                    Button("Ask Again") { model.askForAccessibility() }
                }
            }
        }
    }
}

/// A warning with the buttons that fix it.
private struct ActionNotice<Actions: View>: View {
    let title: String
    let message: String
    @ViewBuilder let actions: Actions

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                actions
                    .controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(padding: 10)
    }
}
