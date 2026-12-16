import SwiftUI
import UIKit

struct SettingsView: View {
    var onClose: (() -> Void)? = nil

    @Environment(LibraryStore.self) private var store

    @State private var showClearConfirmation = false
    @State private var didShuffle = false
    @State private var didCopyID = false

    private var appVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.4.7"
    }

    private var installID: String {
        "hevcut-open-v\(appVersion)"
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    troubleshootingCard
                    widgetsCard
                    macCard
                    footer
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 36)
            }
            .scrollIndicators(.hidden)
        }
        .confirmationDialog(
            "Effacer toutes les données locales ?",
            isPresented: $showClearConfirmation,
            titleVisibility: .visible
        ) {
            Button("Effacer toutes les données", role: .destructive) {
                store.clearAllLocalData()
                Task { await store.reload() }
            }
            Button("Annuler", role: .cancel) {}
        } message: {
            Text("Réinitialise le cache local, les filtres et l'historique des médias traités. Vos photos ne sont pas supprimées.")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let onClose {
                CircleIconButton(systemName: "chevron.left", size: 40, action: onClose)
            }

            Text("À propos de HEVCut")
                .font(.system(size: 32, weight: .bold))
                .tracking(-0.6)
                .foregroundStyle(.white)
        }
    }

    private var troubleshootingCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "wrench.and.screwdriver.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Theme.amber)
                    .frame(width: 42, height: 42)
                    .background(Color(hex: 0x3D3426), in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text("Dépannage")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text("Corriger problèmes scan")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                }
            }

            Button {
                showClearConfirmation = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 14, weight: .semibold))
                    Text("Effacer toutes les données")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(Theme.coral, in: Capsule())
            }
            .buttonStyle(.plain)

            Button {
                store.reshuffleRandomOrder()
                didShuffle = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    didShuffle = false
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: didShuffle ? "checkmark" : "shuffle")
                        .font(.system(size: 14, weight: .semibold))
                    Text(didShuffle ? "Ordre mélangé" : "Réorganiser")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(Theme.purple, in: Capsule())
            }
            .buttonStyle(.plain)

            Text("Mélange l'ordre Aléatoire pour que votre bibliothèque apparaisse dans une nouvelle séquence.")
                .font(.caption)
                .foregroundStyle(Theme.secondaryText)
        }
        .padding(16)
        .surfaceCard(cornerRadius: 24)
    }

    private var widgetsCard: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "square.grid.2x2")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Theme.purple)
                .frame(width: 42, height: 42)
                .background(Theme.purple.opacity(0.22), in: Circle())

            VStack(alignment: .leading, spacing: 4) {
                Text("Aperçus sur l'écran d'accueil")
                    .font(.headline)
                    .foregroundStyle(.white)
                Text("Ajoutez HEVCut widgets pour suivre vos économies, la croissance de votre bibliothèque et l'activité de capture en un clin d'œil.")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .surfaceCard(cornerRadius: 24)
    }

    private var macCard: some View {
        Link(destination: URL(string: "https://github.com/Leboxis/hevc-open")!) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: "laptopcomputer")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color(hex: 0x6BB2C8))
                    .frame(width: 42, height: 42)
                    .background(Color(hex: 0x263B42), in: Circle())

                VStack(alignment: .leading, spacing: 4) {
                    Text("HEVCut sur Mac")
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text("Téléchargez la même app ou consultez le code source open-source.")
                        .font(.caption)
                        .foregroundStyle(Theme.secondaryText)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .surfaceCard(cornerRadius: 24)
        }
        .buttonStyle(.plain)
    }

    private var footer: some View {
        VStack(spacing: 8) {
            Text("Fait avec 🤍")
                .font(.footnote)
                .foregroundStyle(Theme.secondaryText)

            HStack(spacing: 6) {
                Link("Politique de confidentialité", destination: URL(string: "https://github.com/Leboxis/hevc-open")!)
                Text("·")
                Link("Conditions d'utilisation", destination: URL(string: "https://github.com/Leboxis/hevc-open/blob/main/LICENSE")!)
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(Theme.blue.opacity(0.9))

            Button {
                UIPasteboard.general.string = installID
                didCopyID = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    didCopyID = false
                }
            } label: {
                HStack(spacing: 6) {
                    Text(didCopyID ? "Copié" : installID)
                        .font(.caption2.monospaced())
                    Image(systemName: didCopyID ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 10))
                }
                .foregroundStyle(Theme.tertiaryText)
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 12)
    }
}