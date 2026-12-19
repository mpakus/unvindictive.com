# Working on Unvindictive

@/Users/mpak/.codex/RTK.md

Use English for app copy, accessibility labels, exports, permission messages, tests, printable sheets, scripts and project documentation. Keep the display name **Unvindictive** and the application ID `com.unvindictive.target` consistent across platforms.

## Start here

- Read [README.md](README.md) for the current local beta, installation steps and known limits.
- [The development plan](tasks/plan.md) and [checklist](tasks/todo.md) describe the intended field trials and future architecture. The shipped beta uses Dart for detection, JSON for records and JPEG for frames. C++, OpenCV, SQLite and video are proposals.
- Check `rtk git status --short --branch` before editing. Preserve existing changes, signing settings and local training data. Prefix shell commands with `rtk`. Use `rtk proxy` when a tool needs unfiltered output.

## Code map

| Area | Files | Key behavior |
|---|---|---|
| Home, series and editing | `lib/main.dart`, `lib/session.dart`, `lib/board.dart` | Demo mode works without camera access. Pending hits stay out of the score until confirmed. |
| Camera and frames | `lib/camera_feed.dart`, `lib/frames.dart` | CameraX and AVFoundation supply YUV. Respect row stride, pixel stride and rotation. A Dart isolate processes one frame at a time. |
| Detection | `lib/vision.dart` | Build a reference, align small shifts, require persistent changes and avoid duplicate hits. |
| Layouts and scoring | `lib/targets.dart` | Rings, 4 centers, Zones and Custom target share normalized coordinates. Keep printed layouts and scoring boundaries in sync. |
| Records and sharing | `lib/records.dart`, `lib/history.dart` | Versioned JSON, relative frame paths, serialized saves and annotated PNG previews. |

Use normalized coordinates from 0 to 1 in the upright square for detection, touch input, scoring and export. Test the full path when changing rotation, zoom or cropping. A new series must capture a fresh reference so previous holes stay out of the count. Reject stale frames after a reset or camera change.

Preserve stored enum names, JSON keys and versions when changing labels. Keep zero, unscored and pending results distinct. Include a read test for existing records when changing storage. Use synthetic or anonymized fixtures. Keep sharing user-initiated and exclude the surrounding scene and location metadata from exports.

## Verification

Run checks from the project root. Format the files you touched. Use focused tests while iterating, then run the full suite.

```sh
rtk proxy flutter pub get
rtk proxy dart format --output=none --set-exit-if-changed lib test integration_test tool/check_sheets.dart
rtk proxy flutter analyze
rtk proxy flutter test
rtk proxy dart run tool/check_sheets.dart
rtk proxy flutter devices
rtk proxy flutter test -d SIMULATOR_ID integration_test/beta_test.dart
```

- For UI changes, check a compact display, enlarged text, the numeric keyboard and English labels. Display decimals with a point and keep comma input working.
- For printed material, run `rtk proxy python3 tool/generate_sheets.py` and `rtk proxy python3 tool/generate_camera_test.py` with ReportLab available. Inspect the rendered A4 pages. Verify the 170 mm frame, 100 mm scale lines and 4.5, 5.6 and 9 mm dots. The sheet check needs Poppler.
- Run Android and iOS builds one at a time using the [README commands](README.md#development-and-verification). Flutter rewrites shared plugin registration files. If a release build picks up the integration test plugin, rebuild it on its own with dependency resolution enabled.
- Local APKs use a test key. Tagged releases use isolated Android and TestFlight signing environments. Read [the release guide](docs/releases.md) before changing delivery. Manual workflow runs never publish. Keep credentials, certificates, provisioning profiles, device IDs and local binaries out of Git.
- Report synthetic tests, simulator checks and physical-device observations separately. A passing replay or simulator run cannot establish 10 m accuracy. Include the phone, lens, scale, lighting and independent hit count with any field result.
