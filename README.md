# Unvindictive

[Website](https://mpakus.github.io/unvindictive.com/) · [Try the scoring demo](https://mpakus.github.io/unvindictive.com/app/) · [Download on the App Store](https://apps.apple.com/us/app/unvindictive/id6849673732) · [Download Android releases](https://github.com/mpakus/unvindictive.com/releases)

Unvindictive tracks visible hits on a stationary paper target, scores them and saves marked images for sharing. Mount one phone upright next to the shooter. At 10 m, the lens, lighting and contrast of the paper determine how much detail the camera can capture. This beta is ready for device testing.

[Development plan](tasks/plan.md) · [Task checklist](tasks/todo.md) · [Agent guide](AGENTS.md) · [Support](docs/support.md) · [Privacy policy](docs/privacy.md)

## 3D print a phone stand

[Upright 90°](https://unvindictive.com/#upright90) holds a flat-backed phone 8–14 mm thick, including its case. See the photos and fitting instructions on the website. Both Bambu Lab P2S projects include the base and sliding wedge. Download the [single-color plate](https://unvindictive.com/upright90/Upright90-Plate.3mf) or the [two-color AMS project](https://unvindictive.com/upright90/Upright90-P2S-AMS.3mf).

## Screenshots

Choose a target, mark hits, correct a score, preview a shareable image and review past series. These screenshots use demo data on an iPhone 17 Pro simulator. Select any image to see it at full size.

<p align="center">
  <a href="docs/screenshots/new-series.png" title="Start a series"><img src="docs/screenshots/new-series.png" width="250" alt="New series with a 170 mm ring target and options to open the camera or try demo mode"></a>
  <a href="docs/screenshots/target-settings.png" title="Choose a target"><img src="docs/screenshots/target-settings.png" width="250" alt="Four-center layout with a 4.5 mm hole diameter and line touches enabled"></a>
  <a href="docs/screenshots/demo-series.png" title="Track hits"><img src="docs/screenshots/demo-series.png" width="250" alt="Five numbered hits on a ring target with a total score of 39"></a>
  <a href="docs/screenshots/edit-hit.png" title="Edit a hit"><img src="docs/screenshots/edit-hit.png" width="250" alt="Editor for hit 3 with seven points selected and options to move or delete the marker"></a>
  <a href="docs/screenshots/share-preview.png" title="Preview before sharing"><img src="docs/screenshots/share-preview.png" width="250" alt="Annotated target ready to share as a full series or an individual hit"></a>
  <a href="docs/screenshots/history.png" title="Review history"><img src="docs/screenshots/history.png" width="250" alt="Saved demo series with target thumbnails, hit counts and scores"></a>
</p>

## Installation

Tagged releases publish a signed Android APK to [GitHub Releases](https://github.com/mpakus/unvindictive.com/releases). The iOS build goes to TestFlight once the Apple team key and app record are configured. See [Release setup and recovery](docs/releases.md) for signing, tag formats and preview builds.

### Browser

Open the [web app](https://mpakus.github.io/unvindictive.com/app/) on a computer, iPhone, iPad or Android device. Choose a layout, select **Start a series** and tap the target. Review hits and save or share an image. Camera detection runs in the native app.

By default, demo history lasts until you leave or reload the page. Choose **Allow saving** in **Cookie settings** to keep series between visits in this browser. Turning saving off preserves earlier records and hides them until you enable it again. Clearing site data removes your choice and saved demo history. Read the [website privacy policy](https://unvindictive.com/privacy.html).

### iPhone and iPad

[Download Unvindictive for free from the U.S. App Store](https://apps.apple.com/us/app/unvindictive/id6849673732).

#### Install a local build on iPhone

Requires iOS 15 or later. The local arm64 build is unsigned. Sign the project in Xcode to install it on your iPhone. See the [Flutter guide to pairing and code signing](https://docs.flutter.dev/platform-integration/ios/setup).

1. Connect your unlocked iPhone to the Mac. Tap **Trust** and, if prompted, enable **Developer Mode** under **Settings → Privacy & Security**.
2. Open [Runner.xcworkspace](ios/Runner.xcworkspace). Add your Apple Account in Xcode settings if you have not already done so.
3. Select the **Runner** project, then the **Runner** target. Under **Signing & Capabilities**, leave **Automatically manage signing** enabled and choose your **Team**. The default bundle ID is `com.unvindictive.target`. If Xcode reports it is taken, use an ID unique to your team.
4. Select your iPhone as the destination. To run the app independently of the Mac, go to **Product → Scheme → Edit Scheme → Run** and set **Build Configuration** to **Release**. Choose **Product → Run**. Trust the certificate on the phone if iOS asks.

Once signing is set up, double-click [Install-iPhone.command](tool/Install-iPhone.command) in Finder. The script builds and launches the release when exactly one physical iPhone is available. Alternatively, use `rtk proxy flutter devices` to find the device ID, then run `rtk proxy flutter run --release -d DEVICE_ID`. The simulator can exercise the interface and file storage. Camera performance requires a physical phone.

### Android

Download the signed universal APK from [Releases](https://github.com/mpakus/unvindictive.com/releases) and open it on your phone. If Android asks for permission to install from this source, grant it only for a file you trust.

The app supports Android API 24 and later on arm64-v8a, armeabi-v7a and x86_64. Export any training images you need before removing a local debug build. The public APK uses a different signing key and removing the debug build deletes local records.

To install from this Mac over USB, connect one Android device with USB debugging enabled. See the [Android Debug Bridge guide](https://developer.android.com/tools/adb).

```sh
rtk proxy adb install -r Unvindictive-v0.1.0-beta.1.apk
```

## First test without shooting

1. On **New series**, choose **Rings** and tap **Try without a camera**. Tap the center for 10 points and add another hit. Tap a hit card to change its score or move the marker. Press and hold to add a second hit in the same spot. An **M** next to the hit number indicates a manual entry or edit.
2. Tap **Share** and switch between **Full series** and individual hits. The preview stays on the phone until you choose **Share image** and select a destination. Tap the circular arrow to start a new series. The previous series remains in **History** on the home screen. Changes are saved after each edit.
3. Print the [Rings sheet](output/pdf/training-sheets.pdf) on A4 at 100% with page fitting off. Check the 100 mm line with a ruler. Secure the sheet in good light. Start close to the sheet, then repeat at 10 m. Use the [two camera test sheets](output/pdf/camera-test-10m.pdf) to compare detail across lenses.
4. Choose **Rings** with a diameter of 170 mm, then **Open camera**. Keep the phone and sheet still and parallel. Select a rear lens if several are available. Zoom until the full pattern fits in the frame. **Auto** looks for dark printing on light paper, zooms and focuses. Check the alignment by eye. Tap to reposition the frame and focus, drag to move it, or use the **Frame** slider to resize it.
5. Align the four corners of the frame with the marks on the paper. Tap **Start series** and wait for **Detecting hits**. Add a dark dot about 5–6 mm across on a white area and move your hand away. Look for one marker. Repeat with a light sticker on a dark area. Reset the series with the same sheet in place. Existing dots should stay out of the new count.
6. A question mark indicates a hit that needs review. It contributes no points until confirmed. Tap **Pause** to add a missed hit manually. Hold to mark a repeat. If the camera moves, use **Pause → Frame** to realign the guide. Review uncertain hits before finishing. You can view, export and delete archived series.
7. At 10 m, record the phone model, lens, zoom, frame width in pixels, actual mark diameter, lighting, missed hits, duplicates and scoring errors. Record dark areas and hits near scoring lines separately.

## Features and limits

- **Four practice layouts.** Rings has ten equal scoring rings. 4 centers has four circles. Zones scores three octagons at 10, 7 and 4 points. Custom target allows manual scores on arbitrary paper. Turn on **Count line touches** to use the edge of a hole for scoring. By default, the center determines the score. These are practice rules.
- **Offline storage.** The app saves JSON records and grayscale JPEG crops in its own folder. Sharing creates an annotated PNG. Empty series are discarded. This build records neither video nor audio.
- **Detection.** The app counts visible changes in the paper. It can miss a shot that leaves no new visible trace, a miss outside the sheet or a hole too small to resolve. Check the frame after using **Auto**. The current square guide has no independent four-corner perspective adjustment.
- **Interruptions.** Realign the sheet when returning from the background. Tracking stops during pauses and while the app is in the background. With stable lighting and a steady image, the detector uses three frames to establish the reference and three to confirm a change.
- **Implementation.** Flutter camera plugins use AVFoundation and CameraX. A Dart isolate processes the YUV luminance channel in a 448 × 448 analysis area. Frames are sampled at least 125 ms apart. The pixel count on the setup screen refers to the input stream, which can include digital enlargement. The [plan](tasks/plan.md) explores C++ with OpenCV, SQLite and video after device measurements.

## Development and verification

The local setup uses Flutter 3.47.0, Dart 3.13.0, Xcode 27.3, Android SDK 36 and JDK 17. Commands use the local RTK wrapper. Build Android and iOS sequentially because Flutter updates shared plugin registration files.

```sh
rtk proxy flutter pub get
rtk proxy flutter analyze
rtk proxy flutter test
rtk proxy flutter test --platform chrome test/browser_history_test.dart
rtk proxy dart run tool/check_sheets.dart
rtk proxy flutter test -d SIMULATOR_ID integration_test/beta_test.dart
rtk proxy flutter build apk --release
rtk proxy flutter build ios --release --no-codesign
rtk proxy flutter build ios --debug --simulator
```

The sheet check uses Poppler's `pdftoppm`. Regenerate the [practice sheets](tool/generate_sheets.py) and [camera test sheets](tool/generate_camera_test.py) with Python and ReportLab. Both scripts accept `TARGET_FONT_DIR` for a folder containing Arial.ttf and Arial Bold.ttf.

The digital sheet check found eight of nine synthetic changes. Three of the eight required review. The missed dot fell on a black background near a thin light marking. This check measures behavior on digital images. Accuracy on real paper at 10 m remains unverified.

Local checks passed for 33 tests and one iPhone simulator integration scenario. Physical cameras, sustained latency and heat, sharing to another app, and actual hole detection still need device testing.
