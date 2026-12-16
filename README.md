# HEVCut Open

An open-source, 100% on-device HEVC and HEIC compressor for iOS 17+. No account, no analytics, no network.

## Features

- HEVC hardware encoding with HDR10/HLG and audio passthrough.
- HEIC photos with EXIF, GPS and orientation preserved.
- Quality presets, a fine quality slider and live size estimates.
- Six compression levels plus a 30/60 fps frame rate selector for videos.
- Actor queue with thermal pause, integrity checks and background processing.
- Duplicate detection with SHA-256 and Vision.
- SideStore and LiveContainer ready (unsigned IPA).

## Build

Requirements: macOS, Xcode 16+, XcodeGen.

```sh
./scripts/bootstrap.sh
open HEVCutOpen.xcodeproj
```

The unsigned IPA is built by `.github/workflows/build.yml` or `codemagic.yaml`.

Releases are version driven: bump `MARKETING_VERSION` in `project.yml` in the commit that
ships a new build. The workflow publishes the release and rewrites `docs/source.json` for
that version. A push that changes the app without a bump fails on purpose instead of
overwriting the IPA that is already published.

## Install

SideStore source:

```text
https://raw.githubusercontent.com/Leboxis/hevc-open/main/docs/source.json
```

## Privacy

Everything runs locally. No networking code, no third-party SDK.

## License

MIT.

<!-- build-trigger -->

<!-- retry -->
