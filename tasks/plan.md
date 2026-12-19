# Scoring paper targets with a phone at 10 m

Android and iOS development plan · [Tasks and acceptance criteria](todo.md) · [A4 camera test](../output/pdf/camera-test-10m.pdf)

This document describes the proposed design and field trials. The [local beta README](../README.md) documents the current Flutter implementation, its Dart detector, local files and test results. The estimates and thresholds below are planning targets.

## The training experience

The shooter mounts a phone 10 m from the target, selects the target type, points the camera at the sheet and starts a series. The app locates the sheet, adjusts the zoom, focuses and checks image quality. For each visible hit it saves a frame, numbers the hole and updates the score. The shooter can correct uncertain results. At the end of the series, the app offers an image with all the markers, a history view and a Share action.

**First objective.** Establish which phones and paper targets work at 10 m. Start with one phone on a tripod, one stationary sheet in view and several printed layouts. Process everything on the device. Confirm the actual hole diameters, layouts and scoring rules with samples. Electronic and metal targets need separate testing because the visible trace may disappear.

## 1. Check the optics first

A large preview can hide a lack of detail in the camera feed. At high zoom, the camera may enlarge a cropped image. [Apple documents the upscaling threshold for each video format](https://developer.apple.com/documentation/avfoundation/avcapturedevice/format/videozoomfactorupscalethreshold). On Android, check [the actual stream sizes available when preview and analysis run together](https://developer.android.com/media/camera/camerax/architecture).

### Estimate how many pixels span a hole

Measure the width of the scene at the plane of the target. Use the same physical units for the hole diameter and the scene width.

**Estimated hole diameter in pixels = frame width in pixels × hole diameter ÷ scene width.**

This estimates the geometry before any additional digital enlargement. See [how field of view relates to focal length](https://www.edmundoptics.com/knowledge-center/application-notes/imaging/understanding-focal-length-and-field-of-view/).

| Scene width at 10 m | Frame width | 4.5 mm | 5.6 mm | 9 mm |
|---|---:|---:|---:|---:|
| 15 m | 3840 px | 1.2 px | 1.4 px | 2.3 px |
| 3 m | 1920 px | 2.9 px | 3.6 px | 5.8 px |
| 3 m | 3840 px | 5.8 px | 7.2 px | 11.5 px |
| 1.5 m | 3840 px | 11.5 px | 14.3 px | 23.0 px |

A 15 m scene and a 3 m scene roughly correspond to 24 mm and 120 mm equivalent lenses in landscape orientation. The [iPhone 16 Pro Max](https://support.apple.com/en-us/121032) has this combination. The selected lens, video format, stabilization and cropping affect the actual field of view. Test each device separately before claiming compatibility.

**Quick scale check.** If the 100 mm reference line spans 130 pixels in the source frame, a 4.5 mm dot spans about 5.9 pixels. The dot may be visible yet too blurred to tell whether it touches a scoring line.

### First ten working days

1. **Days 1–2.** Print the [A4 test pair](../output/pdf/camera-test-10m.pdf) at 100% and verify the 100 mm line with a ruler. Record each sheet in the same position from 10 m. Test the main camera and any telephoto lens in normal and low light. Compare the dots against all three backgrounds in the original video frames. Start with one iPhone and one Android phone. Include a phone without a telephoto lens if available.
2. **Days 3–5.** Use small test apps to collect frames directly from CameraX and AVFoundation. Save the actual buffer dimensions, lens, mode, zoom and an unscaled crop. Compare these with footage from the system camera app. Repeat with real paper and holes, especially in dark areas.
3. **Days 6–9.** Align frames in Python with OpenCV and isolate persistent changes. For each promising configuration, reserve at least 30 distinct visible holes and 10 minutes without new hits for independent evaluation. Use other recordings to tune handling of shadows, vibration and pauses.
4. **Day 10.** Present an annotated recording and a table of results by device. For automatic detection on both platforms, identify at least one working configuration per platform. The preliminary goal per configuration is at least 27 of 30 visible holes, at most one extra marker in the series and zero false scores during the control interval. Report scoring errors near lines and the share of hits requiring manual correction separately.

If a hole is visible at 10 m but its position relative to a line is uncertain, mark it automatically and ask for score confirmation. If the trace disappears, try a telephoto lens or an optical attachment at the shooter's position. A fallback is to review a close-up photo after the series and correct it manually. A single photo cannot recover the order of hits. A second phone would require a separate decision and falls outside this estimate.

## 2. Support different targets

Detecting a new hole and assigning points are separate operations. As long as holes remain visible on the paper, a new layout can be added without retraining the detector.

| Target type | Configuration | Result |
|---|---|---|
| Single center | Center, radii, scores and line-touch rule | Hit number, coordinates, score and total |
| Multiple centers | Location, rings and boundaries of each scoring area | Subtotals by center and a sheet total |
| Shaped zones | Contours, point values and overlap priority | Scores for the defined zones |
| Custom sheet | Four corners and physical size if known | Markers, count and manual scores |

Include one verified sample of each of the first three types and a custom mode. The shooter selects a thumbnail and the app locates the pattern in the frame. If detection fails, let the shooter mark four corners. Consider a custom zone editor and automatic target identification after assessing demand.

**Template format.** Store sheet dimensions in millimeters, reference points, scoring areas, values and boundary rules in versioned JSON. When print scale changes, use an actual measured reference length. A saved series refers to a specific template version. If the dimensions are unknown, custom mode stores relative coordinates and skips millimeter-based line-touch calculations.

**Scoring rules.** A practice template can score by the hole center or by edge contact. With a 20 mm zone radius, a hole center 21 mm away and a 4.5 mm hole diameter, the center lies outside the zone while the edge extends 1.25 mm into it. If measurement uncertainty exceeds that margin, show an enlarged crop for confirmation. Verify the rules and reference examples for each discipline separately. Scores are for training.

## 3. Proposed technology stack

| Component | Technology | Purpose |
|---|---|---|
| Feasibility study | Python, OpenCV and NumPy on a computer | Replay identical footage with different settings and compare errors |
| App | Flutter and Dart | Share screens, series state, scoring rules, history and image export |
| iOS camera | Swift and [AVFoundation](https://developer.apple.com/documentation/avfoundation/avcapturevideodataoutput) | Access video frames and control [focus](https://developer.apple.com/documentation/avfoundation/avcapturedevice/focuspointofinterest) and [zoom](https://developer.apple.com/documentation/avfoundation/avcapturedevice/videozoomfactor) |
| Android camera | Kotlin and [CameraX ImageAnalysis](https://developer.android.com/media/camera/camerax/analyze) | Show a preview, control [focus and zoom](https://developer.android.com/media/camera/camerax/configuration) and analyze the latest frame |
| Detector | Shared C++ library with OpenCV, [Android NDK and JNI](https://developer.android.com/studio/projects/add-native-code), Objective-C++ wrapper on iOS | Use the same image processing algorithm and fixtures on both platforms |
| UI integration | [Pigeon](https://docs.flutter.dev/platform-integration/platform-channels) and native camera views for [iOS](https://docs.flutter.dev/platform-integration/ios/platform-views) and [Android](https://docs.flutter.dev/platform-integration/android/platform-views) | Type-check commands and events at build time while keeping video buffers in native code |
| Storage and sharing | [SQLite via sqflite](https://docs.flutter.dev/cookbook/persistence/sqlite), local files and [share_plus](https://pub.dev/packages/share_plus) | Work offline and open the system share sheet for images and video |

**Why this design.** One project can handle the interface and scoring. Each platform still needs checks for actual resolution, lens availability and processing time. The cost of a native detector is two camera integrations and C++ builds for two operating systems. Two camera test screens and a desktop script should suffice for the optics study. Decide on the C++ port after that study.

**When to consider a neural network.** Collect typical failures of ordinary frame comparison. If details are visible but printed edges and torn paper confuse the detector, train a small classifier on image crops and compare it with the baseline on the same held-out series. No classifier can reliably recover a trace the camera cannot resolve.

## 4. From a frame to a result

1. **Setup.** Locate the sheet using its outline and reference points. Ask the user to reposition the phone if an edge is cut off. Select an available lens, zoom smoothly while leaving a margin, focus and wait for brightness to stabilize. Check sharpness and scale in the actual stream. Explain insufficient detail and offer manual mode.
2. **Calibration.** Use four points for [perspective correction](https://docs.opencv.org/4.x/da/d54/group__imgproc__transform.html). Verify the layout against the selected template. Build a reference image from several stable frames. Exclude holes already on the sheet from the new series.
3. **Monitoring.** Analyze only the sheet region at source resolution. Start at 5–10 frames per second and measure on hardware. Use [OpenCV](https://docs.opencv.org/4.x/dc/d6b/group__video__track.html) to align small shifts against stable details and compensate for lighting changes. Pause scoring and show a warning if the sheet moves significantly, blurs or becomes obscured.
4. **New hole.** Compare a stable frame with the last accepted state of the paper. Look for both dark and light changes. Check their size and persistence over 2–3 frames. Refine the center and save the time of first appearance, the frame and before/after crops. Update the reference to avoid counting the same hole twice. See the [study on comparing target images before and after a hit](https://ieeexplore.ieee.org/abstract/document/9978404).
5. **Review.** Send target coordinates, estimated error, time and the frame path to Dart. Show the number and score for a reliable hit immediately. Hold borderline and partially overlapping hits for review without changing the confirmed total. If several appear together, preserve uncertainty about their order within that interval.
6. **Corrections.** Allow the shooter to add, move or remove a marker, enter a score manually and recalculate the total. The camera cannot distinguish a shot through an existing hole with no visible change from a miss outside the sheet. Label the count **Hits detected**. If an expected shot count is available, flag discrepancies for review.
7. **Reset.** **New series** saves the previous series, clears the active score and captures a fresh reference. Reuse the geometry of the same sheet after verification. When the sheet changes, select and calibrate the template again. Deleting history is a separate action with confirmation.

### Images and video

- **First version.** Save a frame from the stream when a hit is confirmed and store coordinates separately. Export an individual hit or the full series with numbers, score and target name. Draw a thin circle around the hole and place labels in open space. Regenerate the image after edits. Share only the target area by default, without location metadata.
- **Next version.** Add silent MP4/H.264 clips, for example two seconds before the first visible change and three seconds after. Use a short circular buffer of encoded frames with enough margin for confirmation and a keyframe. Evaluate [VideoToolbox](https://developer.apple.com/documentation/videotoolbox/vtcompressionsession-api-collection) and [AVAssetWriter](https://developer.apple.com/documentation/avfoundation/avassetwriter) on iOS, and [MediaCodec](https://developer.android.com/reference/android/media/MediaCodec), [MediaMuxer](https://developer.android.com/reference/android/media/MediaMuxer) and [Media3 Transformer](https://developer.android.com/media/media3/transformer/transformations) on Android. Add markers at the event time during export. A clip near the start of a series may be shorter.
- **Prioritize scoring.** If recording reduces analysis resolution, overheats the phone or runs out of storage, warn the user and keep still images. Another option is a clearly labeled replay made from before and after frames. Show a preview before sharing. The user selects the destination and confirms publication.

## 5. Estimates and acceptance criteria

These estimates assume one experienced full-time developer, access to both platforms and regular access to samples and recordings. Revisit the estimates after the first ten working days.

| Phase | Duration | Verifiable outcome |
|---|---:|---|
| 1. Optics and prototype, tasks 01–06 | 2 weeks | Annotated recording at 10 m and a list of working modes |
| 2. Shared detector and templates, 07–12 | 2–3 weeks | Repeatable results on control recordings and verified scoring rules |
| 3. Camera and live series, 13–18 | 2–3 weeks | New hits, scores and corrections on Android and iPhone |
| 4. History, reset and snapshots, 19–21 | 1–2 weeks | Complete practice and share an image without a server |
| 5. Range tests and closed beta, 22–24 | 1–2 weeks | TestFlight and Google Play internal builds with a device report |
| 6. Short clips, 25–27 | 2–4 more weeks | Verified annotated export and video fallback under load |

**Estimated time to a closed beta is 8–12 weeks with snapshots or 10–16 weeks with short clips.** This assumes the optics study succeeds. It excludes external camera development, model training, a full target editor and public store review time.

### Measure quality

The following are proposed pilot targets. Field results have yet to be measured. Split recordings by complete training sessions and reserve independent series for evaluation after tuning. For each supported combination of phone, lens, hole diameter and layout, collect at least 100 distinct visible hits across multiple series and 30 minutes of footage without new holes. Compare against an independent log and close-up photos.

Define the matching rules before testing. Match each automatic marker to at most one real hole in the same time interval, and each hole to at most one marker. For the first run, allow a center error of half the hole diameter. Measure performance before manual corrections and record the corrected results separately. Multiple phones can record the same series to make comparisons fair.

| Metric | Closed beta target |
|---|---|
| Detection recall | Locate at least 95 of 100 distinct visible hits correctly. Report review candidates separately from automatic hits |
| Automatic marker precision | At least 98% of accepted markers correspond to actual hits. Duplicates count as errors |
| Scoring | At least 95% agreement with manual scores among automatically scored hits. Report coverage separately, aiming to score at least 90% of visible isolated hits automatically |
| Latency | Show a marker within one second of the first stable frame containing the hole in 95% of cases |
| Stability | Run for 30 minutes without a crash, duplicate scoring after reset or false marks on the control recording |

Also test dark centers, scoring boundaries, rapid consecutive hits, full and partial overlaps, paper motion, lighting changes, backgrounding and full storage. Account for **all** known shots in the report, separating invisible traces, missed detections and manual edits. Report localization error in millimeters and the shortest verified interval between hits. Use source pixels for templates without physical dimensions.

## Questions for the first samples

- Which three physical sheets should come first? What are their dimensions and line-touch rules?
- How do the smallest holes appear on light and dark parts of those sheets?
- Which Android and iPhone models are available, and how frequently do new marks appear in a series?

Start by comparing the two reference sheets at 10 m on the available phones. Use the results to select a lens and capture mode for real recordings.
