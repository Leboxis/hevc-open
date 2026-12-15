# HEVCut Open

An MIT-licensed, 100% on-device HEVC/H.265 and HEIC compressor for iOS 17+, built as an open-source recreation of HEVCut.

No account, no analytics, no network calls.

## Status

| Step | Scope | State |
| --- | --- | --- |
| 1 | Project skeleton, models, PhotoKit service | Done |
| 2 | HEVC and HEIC encoders, HDR and audio passthrough | Next |
| 3 | Queue actor, thermal guard, duplicate detection | Planned |
| 4 | SwiftUI design system and screens | Planned |
| 5 | Release documentation and privacy manifest | Planned |

The current build opens a placeholder screen: the library engine exists, the interface comes with step 4.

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

- **GitHub Actions** — every push to `main` runs `.github/workflows/build.yml` and uploads `HEVCutOpen.ipa` as a build artifact.
- **CodeMagic** — connect the repository in CodeMagic and run the `ios-unsigned` workflow defined in `codemagic.yaml`.

The IPA is unsigned on purpose: SideStore and LiveContainer sign it locally.

## SideStore source

`docs/source.json` follows the AltStore source format. Point SideStore at:

```text
https://raw.githubusercontent.com/Leboxis/hevc-open/main/docs/source.json
```

After publishing a new IPA, update `versions[0].downloadURL`, `size` (exact byte count) and `date`. The `size` is currently a placeholder until the first release is uploaded.

## Privacy

- The photo library is read with `PHPhotoLibrary` read-write access.
- Compression runs locally with `AVFoundation`, `VideoToolbox` and `ImageIO`.
- No networking code, no third-party SDK, no telemetry.

## License

MIT — see [LICENSE](LICENSE).

HEVCut Open is an independent project, not affiliated with the original HEVCut.
