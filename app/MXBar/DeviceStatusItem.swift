import SwiftUI

/// How the open device is doing, in the toolbar: a mouse's battery and
/// connection, or who the camera is streaming to and at what size.
struct DeviceStatusItem: View {
    @Environment(AgentModel.self) private var model
    let id: DeviceID

    var body: some View {
        HStack(spacing: 8) {
            if id == .brio, model.brioLiveLabel != nil {
                StatusDot()
            }
            // Its charge says a mouse is connected.
            if let battery = connectedMouse?.battery {
                BatteryMeter(battery: battery, width: 34)
            } else {
                Text(model.status(of: id))
            }
            if let transport = model.transport(of: id) {
                TransportBadge(transport: transport, size: 13)
            }
            if id == .brio, model.preview.status == .running, let mode = model.preview.activeMode {
                Text(mode.shortLabel)
                    .monospacedDigit()
            }
        }
        // The second style is the battery percentage's, too faint in light
        // appearance as it is.
        .foregroundStyle(.primary, .primary)
        .lineLimit(1)
        .fixedSize()
        .accessibilityElement(children: .combine)
    }

    private var connectedMouse: Mouse? {
        model.mouse(id).flatMap { $0.online ? $0 : nil }
    }
}
