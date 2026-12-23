import SwiftUI

/// The first thing the window has to say, on one line in a glass capsule.
/// Clicking it opens the whole story, and any other notices.
struct WindowBanner: View {
    let notices: [WindowNotice]
    let dismiss: (WindowNotice) -> Void
    @State private var showsAll = false
    /// Off while the banner's page is kept but another device's is showing.
    @Environment(\.isEnabled) private var isEnabled

    init(notices: [WindowNotice], dismiss: @escaping (WindowNotice) -> Void) {
        self.notices = notices
        self.dismiss = dismiss
    }

    var body: some View {
        if let notice = notices.first {
            HStack(spacing: 0) {
                Button { showsAll.toggle() } label: {
                    HStack(spacing: 8) {
                        NoticeSymbol(notice: notice)
                        Text(notice.title)
                            .lineLimit(1)
                        if notices.count > 1 {
                            Text(String(notices.count))
                                .monospacedDigit()
                                .padding(.horizontal, 7)
                                .padding(.vertical, 1)
                                .background(.fill.secondary, in: .capsule)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(notices.count > 1 ? "\(notice.title), 1 of \(notices.count) notices" : notice.title)
                .accessibilityHint("Shows the details")
                NoticeButtons(notice: notice, dismiss: dismiss, onlyFirst: true)
                    .controlSize(.small)
                    .buttonBorderShape(.capsule)
                    .padding(.trailing, 9)
            }
            .glassEffect(.regular.interactive(), in: .capsule)
            .popover(isPresented: $showsAll, arrowEdge: .bottom) {
                NoticeList(notices: notices, dismiss: dismiss)
            }
            .onChange(of: isEnabled) { if !isEnabled { showsAll = false } }
        }
    }
}

extension WindowNotice {
    /// A page's notices: what's wrong with MXBar as a whole, then the
    /// device's own.
    @MainActor
    static func list(model: AgentModel, loginItems: LoginItems,
                     refusedChanges: [String] = [], mouseIsAsleep: Bool = false) -> [WindowNotice] {
        let recovery = model.connection.recovery(agentIsRegistered: loginItems.agentIsRegistered)
        return list(agentRecovery: recovery.map { (model.connection.summary, $0) },
                    agentSetupProblem: loginItems.agentSetupProblem,
                    permission: model.permissions?.notice,
                    needsLoginApproval: loginItems.agentNeedsApproval,
                    refusedChanges: refusedChanges,
                    mouseIsAsleep: mouseIsAsleep)
    }
}

#if DEBUG
#Preview("One notice") {
    WindowBanner(notices: .preview(count: 1)) { _ in }
        .previewStage()
}

#Preview("Three notices") {
    WindowBanner(notices: .preview(count: 3)) { _ in }
        .previewStage()
}

extension [WindowNotice] {
    static func preview(count: Int) -> [WindowNotice] {
        let all = WindowNotice.list(
            agentRecovery: nil, agentSetupProblem: "The operation couldn't be completed.", permission: nil,
            needsLoginApproval: true, refusedChanges: ["The mouse didn't take the change."], mouseIsAsleep: true)
        return Array(all.prefix(count))
    }
}

private extension View {
    func previewStage() -> some View {
        self
            .padding(40)
            .environment(LoginItems())
    }
}
#endif
