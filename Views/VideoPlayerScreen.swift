import AVKit
import SwiftUI

struct VideoPlayerScreen: View {
    let identifier: String

    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?
    @State private var temporaryURL: URL?

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if let player {
                VideoPlayer(player: player)
                    .ignoresSafeArea()
            } else {
                ProgressView()
                    .tint(.white)
            }

            VStack {
                HStack {
                    CircleIconButton(systemName: "xmark") {
                        dismiss()
                    }
                    Spacer()
                }
                Spacer()
            }
            .padding(16)
        }
        .task {
            if let source = await AppServices.library.videoSource(for: identifier) {
                if source.isTemporary {
                    temporaryURL = source.url
                }
                player = AVPlayer(url: source.url)
            }
        }
        .onDisappear {
            player?.pause()
            if let temporaryURL {
                try? FileManager.default.removeItem(at: temporaryURL)
            }
        }
    }
}
