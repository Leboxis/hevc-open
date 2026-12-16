import SwiftUI
import UIKit

struct PermissionView: View {
    let isDenied: Bool
    let onRequest: () async -> Void

    @Environment(\.openURL) private var openURL
    @State private var isRequesting = false

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            VStack(spacing: 22) {
                Spacer()

                Image(systemName: isDenied ? "lock.fill" : "photo.stack")
                    .font(.system(size: 38, weight: .light))
                    .foregroundStyle(.white)
                    .frame(width: 94, height: 94)
                    .background(Theme.surface, in: Circle())
                    .overlay(Circle().stroke(Theme.stroke, lineWidth: 1))

                VStack(spacing: 10) {
                    Text(isDenied ? "Photo access is off" : "Your library, lighter.")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)

                    Text(
                        isDenied
                            ? "Open Settings and allow HEVCut Open to read your photo library."
                            : "HEVCut Open reads your library on this iPhone, estimates what can be saved, then compresses HEVC videos and HEIC photos."
                    )
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondaryText)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
                }

                VStack(alignment: .leading, spacing: 12) {
                    feature(icon: "lock.shield", text: "Nothing leaves this iPhone")
                    feature(icon: "sparkles", text: "HDR, metadata and audio preserved")
                    feature(icon: "arrow.down.circle", text: "Originals only removed after confirmation")
                }
                .padding(20)
                .surfaceCard(cornerRadius: 22)

                Spacer()

                Button {
                    if isDenied {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            openURL(url)
                        }
                    } else {
                        Task {
                            isRequesting = true
                            await onRequest()
                            isRequesting = false
                        }
                    }
                } label: {
                    HStack(spacing: 10) {
                        if isRequesting {
                            ProgressView().tint(.white)
                        } else {
                            Image(systemName: isDenied ? "gearshape.fill" : "checkmark.circle.fill")
                        }
                        Text(isDenied ? "Open Settings" : "Allow photo access")
                    }
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(Theme.blue, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(isRequesting)

                Text("No account · No analytics · No server")
                    .font(.caption)
                    .foregroundStyle(Theme.tertiaryText)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 20)
        }
    }

    private func feature(icon: String, text: LocalizedStringKey) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.blue)
                .frame(width: 24)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.85))
            Spacer(minLength: 0)
        }
    }
}
