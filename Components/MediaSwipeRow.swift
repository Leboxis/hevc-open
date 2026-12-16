import SwiftUI

struct MediaSwipeRow: View {
    let item: MediaItem
    let estimate: CompressionEstimate
    let job: CompressionJob?

    private var compressionProgress: Double? {
        guard let job else { return nil }
        switch job.phase {
        case .queued, .preparing: return 0
        case .compressing(let progress): return progress
        case .verifying: return 1
        case .completed, .keptOriginal, .failed, .cancelled: return nil
        }
    }

    private var badge: String? {
        if item.isVideo {
            return item.durationLabel.isEmpty ? nil : item.durationLabel
        }
        if let hdr = item.hdrFormat {
            return hdr.displayName
        }
        if item.isLivePhoto {
            return "LIVE"
        }
        return nil
    }

    var body: some View {
        HStack(spacing: 12) {
            thumbnail

            VStack(alignment: .leading, spacing: 4) {
                Text(item.originalFilename ?? (item.isVideo ? "Vidéo" : "Photo"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .truncationMode(.middle)

                Text(item.detailSubtitle)
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryText)
                    .lineLimit(1)

                HStack(spacing: 5) {
                    Text(item.byteCountLabel)
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.white)

                    Image(systemName: "arrow.right")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Theme.tertiaryText)

                    Text(estimate.estimatedSizeLabel)
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .foregroundStyle(estimate.hasSavings ? Theme.green : Theme.secondaryText)
                }
            }

            Spacer(minLength: 6)

            VStack(alignment: .trailing, spacing: 6) {
                Text(estimate.hasSavings ? "\(estimate.savingsPercent)%" : "—")
                    .font(.system(size: 11, weight: .bold).monospacedDigit())
                    .foregroundStyle(estimate.hasSavings ? .white : Theme.secondaryText)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(
                        estimate.hasSavings ? Theme.blue : Color.white.opacity(0.08),
                        in: Capsule()
                    )

                if item.isFavorite {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.red)
                }
            }
        }
        .padding(10)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Theme.stroke, lineWidth: 1)
        )
        .overlay(alignment: .bottom) {
            if let compressionProgress {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.10))
                        Capsule()
                            .fill(Theme.amber)
                            .frame(width: max(4, proxy.size.width * min(max(compressionProgress, 0), 1)))
                    }
                }
                .frame(height: 3)
                .padding(.horizontal, 12)
                .padding(.bottom, 5)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(item.detailSubtitle), \(estimate.savingsLabel)")
    }

    private var thumbnail: some View {
        MediaThumbnail(identifier: item.id, targetSize: CGSize(width: 180, height: 180))
            .frame(width: 58, height: 58)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(alignment: .topLeading) {
                if item.isInCloud {
                    Image(systemName: "icloud.fill")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(4)
                        .background(.black.opacity(0.55), in: Circle())
                        .padding(3)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if let badge {
                    Text(badge)
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 3)
                        .background(.black.opacity(0.6), in: Capsule())
                        .padding(3)
                }
            }
    }
}
