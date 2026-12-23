import SwiftUI

/// The picture shown while the camera starts, in Settings: take one, see it,
/// or go back to none.
struct LoadingPictureSettings: View {
    @Environment(CameraPreview.self) private var preview

    var body: some View {
        Section {
            LabeledContent("Loading picture") {
                HStack(spacing: 10) {
                    if let picture = preview.loadingPicture {
                        Image(decorative: picture, scale: 1)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 64, height: 36)
                            .clipShape(.rect(cornerRadius: 5))
                            .accessibilityLabel("The loading picture")
                        Button("Remove") { preview.removeLoadingPicture() }
                            .disabled(preview.isTakingLoadingPicture)
                    }
                    Button(preview.loadingPicture == nil ? "Take Picture" : "Retake") {
                        preview.takeLoadingPicture()
                    }
                    .disabled(preview.isTakingLoadingPicture)
                }
            }
        } header: {
            Text("Camera")
        } footer: {
            Text(preview.isTakingLoadingPicture
                ? "Taking the picture…"
                : "Shown while the camera starts, in place of an empty frame. It's taken about two seconds after you click, then blurred before it's saved, so only the shape of the room is kept.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }
}
