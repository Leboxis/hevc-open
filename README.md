# HEVCut Open

An open-source, 100% on-device HEVC and HEIC compressor for iOS 17+. No account, no analytics, no network.

## Features

- HEVC hardware encoding with HDR10/HLG and audio passthrough.
- HEIC photos with EXIF, GPS and orientation preserved; Live Photos keep their motion clip.
- Quality presets, a fine quality slider and live size estimates.
- Actor queue with thermal pause, integrity checks and background processing.
- Duplicate detection with SHA-256 and Vision.
- SideStore and LiveContainer ready (unsigned IPA).
- English and French interface.

## Build

Requirements: macOS, Xcode 16+, XcodeGen.

```sh
./scripts/bootstrap.sh
open HEVCutOpen.xcodeproj
```

The unsigned IPA is built by `.github/workflows/build.yml` or `codemagic.yaml`.

## Install

SideStore source:

```text
https://raw.githubusercontent.com/Leboxis/hevc-open/main/docs/source.json
```

## Privacy

Everything runs locally. No networking code, no third-party SDK.

## License

MIT.
