import SwiftUI

/// Every notice in full, each with the buttons that fix the problem: what the
/// window's banner opens. The menu bar panel only mentions a problem.
struct NoticeList: View {
    let notices: [WindowNotice]
    let dismiss: (WindowNotice) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(notices) { notice in
                if notice.id != notices.first?.id {
                    Divider()
                }
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    NoticeSymbol(notice: notice)
                        .frame(width: 20)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(notice.title)
                            .font(.headline)
                        if let message = notice.message {
                            Text(message)
                        }
                        HStack(spacing: 8) {
                            NoticeButtons(notice: notice, dismiss: dismiss)
                        }
                        .controlSize(.small)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .contain)
            }
        }
        .frame(width: 320, alignment: .leading)
        .padding(16)
    }
}

/// Yellow for what needs fixing, plain for a mouse that's only asleep.
struct NoticeSymbol: View {
    let notice: WindowNotice

    var body: some View {
        Image(systemName: notice.isProblem ? "exclamationmark.triangle.fill" : "moon.zzz.fill")
            .foregroundStyle(notice.isProblem ? AnyShapeStyle(.yellow) : AnyShapeStyle(.primary))
            .accessibilityHidden(true)
    }
}

/// What can be done about a notice from here, most useful first.
struct NoticeButtons: View {
    /// Optional so the banner can be previewed without starting the bridge.
    @Environment(AgentModel.self) private var model: AgentModel?
    @Environment(LoginItems.self) private var loginItems
    @Environment(\.openURL) private var openURL
    let notice: WindowNotice
    let dismiss: (WindowNotice) -> Void
    /// Only the first, where there's room for one.
    var onlyFirst = false

    var body: some View {
        switch notice.kind {
        case .agentSetup, .loginApproval:
            Button("Open Login Items") { loginItems.openLoginItemsSettings() }
        case .permission:
            let permission = model?.permissions?.notice
            if let url = permission?.settingsURL {
                Button("Open Privacy & Security") { openURL(url) }
            }
            if permission?.kind == .accessibility, !onlyFirst {
                Button("Ask Again") { model?.askForAccessibility() }
            }
        case .refusedChange:
            Button("Dismiss") { dismiss(notice) }
        case .agentNotRunning, .asleep:
            EmptyView()
        }
    }
}
