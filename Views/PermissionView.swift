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
                    Text(isDenied ? "L'accès aux photos est désactivé" : "Votre bibliothèque, plus légère.")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)

                    Text(
                        isDenied
                            ? "Ouvrez Réglages et autorisez HEVCut Open à lire votre photothèque."
                            : "HEVCut Open lit votre bibliothèque sur cet iPhone, estime ce qui peut être économisé, puis compresse les vidéos HEVC et les photos HEIC."
                    )
                    .font(.subheadline)
                    .foregroundStyle(Theme.secondaryText)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
                }

                VStack(alignment: .leading, spacing: 12) {
                    feature(icon: "lock.shield", text: "Rien ne quitte cet iPhone")
                    feature(icon: "sparkles", text: "HDR, métadonnées et audio préservés")
                    feature(icon: "arrow.down.circle", text: "Originaux supprimés seulement après confirmation")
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
                        Text(isDenied ? "Ouvrir Réglages" : "Autoriser l'accès aux photos")
                    }
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(Theme.blue, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(isRequesting)

                Text("Sans compte · Sans analytics · Sans serveur")
                    .font(.caption)
                    .foregroundStyle(Theme.tertiaryText)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 20)
        }
    }

    private func feature(icon: String, text: String) -> some View {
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