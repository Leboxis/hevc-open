# HEVCut Open

An MIT-licensed, 100% on-device HEVC/H.265 and HEIC compressor for iOS 17+, built as an open-source recreation of HEVCut.

No account, no analytics, no network calls.

## What it does

- Scans the photo library and reports real file sizes, codecs, HDR formats and potential savings.
- Compresses videos with the hardware HEVC encoder (`AVAssetReader` / `AVAssetWriter` + VideoToolbox), including 10-bit HLG/HDR10, the source transform, and audio passthrough (spatial audio included, AAC fallback when a track cannot pass through).
- Compresses photos to HEIC with ImageIO while preserving EXIF, GPS and orientation.
- Exposes a clean compression panel: quality presets, a fine quality slider, and a live estimated size for the largest video. Every grid card and the details sheet show the estimate for the current settings.
- Runs compression through a dedicated actor queue with progress, cancellation, a thermal pause (`.serious` / `.critical`) and integrity checks before saving.
- Finds exact duplicates with SHA-256 and similar media with on-device Vision feature prints, with a swipe review screen and deletion through Recently Deleted.
- Includes the `BGProcessingTask` structure for background batches on power.

## Compression settings

The quality slider maps to the HEVC target bits-per-pixel and to the HEIC quality; the presets are quick starting points:

| Preset | Quality | Video bpp | HEIC quality |
| --- | --- | --- | --- |
| High quality | 85% | 0.100 | 87% |
| Balanced | 60% | 0.060 | 62% |
| Maximum savings | 40% | 0.028 | 42% |

The estimate uses the source resolution, frame rate, duration, HDR flag and the selected quality. The encoder applies the same target, capped below the source bitrate, so the estimate and the output stay aligned. The final file is always verified smaller and playable before it is saved.

## Status

| Step | Scope | State |
| --- | --- | --- |
| 1 | Models and PhotoKit library service | Done |
| 2 | HEVC and HEIC encoders | Done |
| 3 | Queue actor, thermal guard, duplicate detection | Done |
| 4 | SwiftUI design system and screens | Done |
| 5 | Release documentation and metadata | In progress |

Current build: **0.3.0**.

## Requirements

- macOS 14 or later
- Xcode 16 or later
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)
- An iPhone on iOS 17+

## Build

```sh
./scripts/bootstrap.sh
open HEVCutOpen.xcodeproj
```

`project.yml` is the source of truth; the generated `.xcodeproj` stays out of git.

## Unsigned IPA

Two pipelines produce the same unsigned IPA:

- **CodeMagic** — connect the repository in CodeMagic and run the `ios-unsigned` workflow defined in `codemagic.yaml`.
- **GitHub Actions** — every push to `main` (or a manual dispatch) runs `.github/workflows/build.yml` and uploads `HEVCutOpen.ipa`.

The IPA is unsigned on purpose: SideStore and LiveContainer sign it locally.

## SideStore source

`docs/source.json` follows the AltStore source format. Point SideStore at:

```text
https://raw.githubusercontent.com/Leboxis/hevc-open/main/docs/source.json
```

After publishing a new IPA, update `versions[0].downloadURL`, `size` (exact byte count) and `date`.

## Privacy

- The photo library is accessed with `PHPhotoLibrary` read-write permission.
- Compression runs locally with `AVFoundation`, `VideoToolbox`, `ImageIO` and `Vision`.
- No networking code, no third-party SDK, no telemetry.

## Known limitations

- Dolby Vision sources are preserved instead of re-encoded, to avoid tone-mapping artifacts.
- AVIF encoding is disabled until the `libavif` XCFramework is integrated; the `ImageEncoding` protocol is ready for it.
- The similarity scan compares the 300 largest items to keep the on-device Vision pass bounded.
- HDR gain maps in HEIC photos are not guaranteed to survive re-encoding; HDR video color metadata is preserved.

## License

MIT — see [LICENSE](LICENSE).

HEVCut Open is an independent project, not affiliated with the original HEVCut.
