import SwiftUI

struct ReleaseNotes: Identifiable {
    let version: String
    let items: [String]

    var id: String { version }
}

enum WhatsNew {
    static var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }

    static let history: [ReleaseNotes] = [
        ReleaseNotes(
            version: "0.4.22",
            items: [
                "Couleurs fidèles : préservation du HDR Gain Map sur les photos iPhone (y compris redimensionnées)",
                "Couleurs vidéo préservées : Full-Range, sRGB, P3, HDR10 (mdcv/clli), 10-bit et métadonnées dynamiques",
                "Progression globale fluide en lot, aperçus avant/après plus rapides et correctifs de cache/arrière-plan",
            ]
        ),
        ReleaseNotes(
            version: "0.4.21",
            items: [
                "Encodage vidéo HEVC accéléré via VideoToolbox en mode vitesse matérielle",
                "Compression photo en parallèle (jusqu'à 4 à la fois) avec enregistrement groupé",
                "Lecture directe des vidéos modifiées et ralentis sans copie temporaire",
            ]
        ),
        ReleaseNotes(
            version: "0.4.20",
            items: [
                "Barre de progression toujours visible et fin de la fausse pause thermique",
                "Réglages de qualité vidéo et photo désormais indépendants",
                "Corrections sur les doublons, l'encombrement et la lecture vidéo",
            ]
        ),
        ReleaseNotes(
            version: "0.4.19",
            items: [
                "Correction du blocage en fin de compression vidéo",
                "Compression vidéo plus rapide et plus fluide",
            ]
        ),
        ReleaseNotes(
            version: "0.4.18",
            items: [
                "Écran Quoi de neuf après chaque mise à jour",
                "Interface traduite en anglais",
            ]
        ),
        ReleaseNotes(
            version: "0.4.17",
            items: [
                "Six niveaux de compression vidéo",
                "Choix de la cadence 30 ou 60 fps",
                "Progression visible partout",
                "Détection de doublons plus fiable",
            ]
        ),
        ReleaseNotes(
            version: "0.4.16",
            items: [
                "Barre de navigation sur tous les écrans",
                "Veille bloquée pendant la compression",
            ]
        ),
    ]
}

struct WhatsNewSheet: View {
    let onDismiss: () -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    header
                    releases
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button {
                dismiss()
                onDismiss()
            } label: {
                Text("Continuer")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Theme.blue, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 12)
            .background(Theme.background)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "sparkles")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(.white)
                .glassCircle(size: 56, fill: Theme.purple)

            Text("Quoi de neuf")
                .font(.system(size: 32, weight: .bold))
                .tracking(-0.6)
                .foregroundStyle(.white)

            Text("Version \(WhatsNew.currentVersion)")
                .font(.subheadline)
                .foregroundStyle(Theme.secondaryText)
        }
    }

    private var releases: some View {
        VStack(alignment: .leading, spacing: 20) {
            ForEach(WhatsNew.history) { release in
                VStack(alignment: .leading, spacing: 12) {
                    Text(release.version)
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.amber)

                    ForEach(release.items, id: \.self) { item in
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Theme.green)
                                .padding(.top, 2)

                            Text(LocalizedStringKey(item))
                                .font(.system(size: 15))
                                .foregroundStyle(.white.opacity(0.85))
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .surfaceCard(cornerRadius: 18)
                .padding(16)
            }
        }
    }
}
