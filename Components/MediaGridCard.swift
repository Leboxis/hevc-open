import SwiftUI

struct MediaGridCard: View {
    let item: MediaItem
    let estimate: CompressionEstimate
    let job: CompressionJob?
    let onInfo: () -> Void
    let onTap: () -> Void

    private var compressionProgress: Double? {
        guard let job else { return nil }
        switch job.phase {
        case .queued, .preparing: return 0
        case .compressing(let progress): return progress
        case .verifying: return 1
        case .completed, .failed, .cancelled: return nil
        }
    }

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay { layers }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(Theme.stroke, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .onTapGesture(perform: onTap)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(item.detailSubtitle), \(estimate.savingsLabel)")
    }

    private var layers: some View {
        ZStack {
            MediaThumbnail(identifier: item.id)

            LinearGradient(
                colors: [.black.opacity(0.42), .clear, .black.opacity(0.62)],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack {
                HStack(alignment: .top) {
                    badges
                    Spacer()
                    Button(action: onInfo) {
                        Image(systemName: "info")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(.white)
                            .glassCircle(size: 30)
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                HStack(alignment: .bottom) {
                    if item.isVideo, !item.durationLabel.isEmpty {
                        Text(item.durationLabel)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(.black.opacity(0.55), in: Capsule())
                    }

                    Spacer(minLength: 6)

                    VStack(alignment: .trailing, spacing: 6) {
                        Text("\(item.byteCountLabel) → \(estimate.estimatedSizeLabel)")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.65)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(.black.opacity(0.58), in: Capsule())

                        if estimate.savingsPercent > 0 {
                            Text(estimate.savingsLabel)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(Theme.blue, in: Capsule())
                        }
                    }
                }
            }
            .padding(9)

            if let compressionProgress {
                ZStack {
                    Theme.amber.opacity(0.34)

                    VStack(spacing: 7) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 22, weight: .semibold))
                        Text(L10n.format("Compressing %lld%%", Int(compressionProgress * 100)))
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(.black.opacity(0.32), in: Capsule())
                }
            }
        }
    }

    private var badges: some View {
        HStack(spacing: 6) {
            if item.isFavorite {
                Image(systemName: "heart.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
            }
            if item.isInCloud {
                Image(systemName: "icloud.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
            }
            if let hdr = item.hdrFormat {
                badge(hdr.displayName)
            } else if item.isVideo, item.codec?.isHEVC == true {
                badge("HEVC")
            }
        }
    }

    private func badge(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 8, weight: .bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(.black.opacity(0.55), in: Capsule())
    }
}
