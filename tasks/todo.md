# Tasks for the first release and video replay

[Plan and test conditions](plan.md) · [A4 camera test sheets](../output/pdf/camera-test-10m.pdf)

Tasks follow dependency order. Paths show proposed locations in the planned architecture. S covers 1–2 files and M covers 3–5. Record results separately for each platform. Keep original training footage in local storage and use anonymized crops in automated tests. See the [README](../README.md) for the current beta.

## Phase 1. What the camera can see at 10 m

### 01. Measure image scale on two phones
S · No dependencies · `docs/optics.md`

- [ ] For the A4 reference pair, record the phone, lens, resolution, lighting, length of the 100 mm line in pixels and visibility of all three dot sizes on all three backgrounds.
- [ ] Verify the printout with a ruler. Compare the original frames captured at 10 m under two lighting conditions.

### 02. Capture source frames on iOS
M · After 01 · `experiments/ios/Capture/`

- [ ] The AVFoundation test screen lets the user select an available camera, focus and save a crop along with the frame dimensions and timestamp.
- [ ] On an iPhone, compare actual dot size and sharpness with the recording from task 01. Document the chosen mode.

### 03. Capture source frames on Android
M · After 01 · `experiments/android/capture/`

- [ ] CameraX provides analysis frames alongside the preview. Record the actual resolution, rotation, crop region and available zoom range.
- [ ] On Android, compare the saved crop with task 01. Verify that the app releases buffers even when skipping frames.

**Checkpoint A**
- [ ] Each platform has a sample from the analysis stream and a measured scale. For devices that fall short, record which dot sizes disappear.

### 04. Prepare annotated series
S · After 02, 03 · `experiments/manifest.csv`, `docs/annotation.md`

- [ ] For each promising configuration, collect tuning recordings and separate test series with 30 visible holes and 10 minutes without changes. Annotate difficult cases, time, coordinates, scores and visibility.
- [ ] Check annotations against photos of the sheets and the shot log. Reserve complete, independent series for evaluation.

### 05. Produce the first automatic markers
M · After 04 · `experiments/replay.py`, `experiments/align.py`, `experiments/detect.py`

- [ ] With the four corners marked manually in a recording, Python and OpenCV show aligned frames, persistent changes, coordinates and timestamps.
- [ ] Repeat on light and dark parts of the sheet. Confirm that a stationary mark counts only once.

### 06. Choose supported modes
S · After 05 · `experiments/evaluate.py`, `docs/pilot.md`

- [ ] For each configuration, report detected, missed, duplicate and false markers, center error and examples of failures.
- [ ] On a separate recording, check for at least 27 of 30 hits, no more than one extra marker in the series and zero false scores in a 10-minute pause. If a configuration fails, retest with different optics or assess manual mode.

**Checkpoint B**
- [ ] Before proceeding with automatic scoring on both platforms, demonstrate at least one passing configuration per platform. Present the results and revise the work estimate.

## Phase 2. Detector and templates

### 07. Define target formats
M · After 06 · `assets/targets/`, `lib/targets/profile.dart`, `test/profile_test.dart`

- [ ] Describe three verified samples in JSON with a version, physical dimensions, reference points, zones and rules. Use relative coordinates in custom mode.
- [ ] Test loading each format, rejecting conflicting dimensions and withholding automatic scores for an unknown layout.

### 08. Port alignment to C++
M · After 05, 07 · `native/vision/geometry.*`, `native/tests/geometry_test.cpp`

- [ ] Given the corners and size, map points from the image to the sheet and back. Detect missing reference points.
- [ ] Compare synthetic tilts and real samples with the prototype. With exact inputs, verify a round-trip error of less than one pixel.

### 09. Port detection of new marks
M · After 08 · `native/vision/detector.*`, `native/tests/replay_test.cpp`

- [ ] The detector reads the luminance plane using its row stride. It returns coordinates, time, an error estimate and a review flag. An accepted mark becomes part of the reference image.
- [ ] Replay the task 06 dataset in C++ and Python. Explain differences and compare missed and duplicate hits. Test two nearby marks and two changes in one interval.

**Checkpoint C**
- [ ] C++ results are reproducible. Performance on the control recordings matches or exceeds the prototype. Save examples of differences.

### 10. Score circular targets
M · After 07 · `lib/scoring/rings.dart`, `lib/scoring/result.dart`, `test/rings_test.dart`

- [ ] For single and multiple centers, account for ring value, hole diameter, line-touch rules and uncertainty at the boundary.
- [ ] Test the center, exact contact, both sides of a line, a point between centers and a hit outside the scoring area.

### 11. Add shaped zones and custom sheets
S · After 10 · `lib/scoring/zones.dart`, `test/zones_test.dart`

- [ ] Contours support assigned scores and priorities. Unknown layouts allow hit counting and manual entry.
- [ ] Check overlapping zones, a vertex, edge contact, manual entry and the difference between zero and an unassigned score.

### 12. Protect scores from visual disturbances
M · After 09 · `native/vision/quality.*`, `native/tests/quality_test.cpp`

- [ ] Loss of focus, large shifts and obstructions pause detection. Retain uncertain changes for review.
- [ ] Use recordings with shadows, movement and paper vibration. Verify that the total stays unchanged and the user can see the gap in tracking.

**Checkpoint D**
- [ ] Geometry and scoring tests pass. A reviewer can reproduce the scoring or review decision for each sample by hand.

## Phase 3. Run a series on the phone

### 13. Connect Flutter to the camera
M · After 09, 12 · `pigeons/camera.dart`, `lib/capture/`, `test/camera_test.dart`

- [ ] Define start, pause and reset commands, image quality states, series and event IDs, time, position, error estimate and frame path.
- [ ] Use a test source to simulate duplicate delivery and a delayed event from an earlier series. Keep video buffers in the native layer for this integration.

### 14. Run the detector on iOS
M · After 02, 13 · `ios/Runner/Capture/`, `ios/Runner/VisionBridge.mm`

- [ ] The native preview and AVFoundation stream work with C++ off the UI thread. Request camera access when the user opens the camera.
- [ ] On an iPhone, test a hit, denied access, return from the background and a restart without duplicate events.

### 15. Run the detector on Android
M · After 03, 13 · `android/app/src/main/kotlin/`, `android/app/src/main/cpp/`

- [ ] The CameraX preview and analysis pipeline calls the detector through JNI. Drop stale frames when analysis falls behind.
- [ ] On Android, test rotation, denied access, return from the background, restart and slow processing.

**Checkpoint E**
- [ ] The app builds on both platforms. A real frame from each camera produces an equivalent event. Verify this on physical devices.

### 16. Align the sheet before starting
M · After 07, 14, 15 · `lib/setup/`, `native/vision/locate.*`

- [ ] Find the selected template boundaries automatically and adjust focus and zoom with a margin. Offer manual four-corner alignment and explain poor image quality.
- [ ] Test three templates, an unknown sheet, a cropped corner and an unavailable telephoto lens on both phones.

### 17. Display hits and scores
M · After 10, 11, 16 · `lib/session/live_view.dart`, `lib/session/overlay.dart`, `lib/session/series.dart`, `test/series_test.dart`

- [ ] Show the hit number, latest marker, confirmed total and review queue separately. Account for cropping, scaling and rotation when mapping coordinates.
- [ ] Replay an annotated series on two screens with different aspect ratios. Compare frame and preview positions and measure latency.

### 18. Allow corrections
M · After 17 · `lib/session/review.dart`, `lib/session/edits.dart`, `test/edits_test.dart`

- [ ] Let the shooter compare before and after crops, confirm, add, move or remove a marker. Recalculate the total once per edit and identify manual changes.
- [ ] Check a disputed line touch, a complete overlap with no visible change and a manual correction. A removed marker must stay removed.

**Checkpoint F**
- [ ] On iPhone and Android, complete setup and an offline series with a new mark, a pause, a correction and the correct total.

## Phase 4. Saving and sharing

### 19. Save a series on the device
M · After 18 · `lib/history/store.dart`, `lib/history/files.dart`, `lib/history/list.dart`, `test/store_test.dart`

- [ ] Store the series, template version, original events, edits and file references in SQLite. When storage is low, explain what was saved.
- [ ] Reopen a series after force-closing the app and verify the total. Test low storage and separate confirmation before deleting a series and its files.

### 20. Start a new series
M · After 19 · `lib/session/reset.dart`, `lib/session/series.dart`, `test/reset_test.dart`

- [ ] Reset preserves history, clears the active score and captures a fresh reference of the same paper. Replacing the sheet starts calibration.
- [ ] Run two series on one sheet and switch templates for the third. Keep old holes and delayed events out of the new series.

### 21. Share a snapshot
M · After 19 · `lib/export/image.dart`, `lib/export/share.dart`, `test/image_test.dart`

- [ ] Offer individual hits and the full series. Show marker numbers and the correct score. Exclude controls and the surroundings of the sheet.
- [ ] After an edit, open the export on both platforms. Verify marker positions, absence of location metadata, the system share sheet and cancellation without publishing.

**Checkpoint G**
- [ ] On both platforms, complete a session, reset, restart, reopen an earlier series and save a marked image.

## Phase 5. Validation and closed beta

### 22. Evaluate accuracy independently
S · After 20, 21 · `experiments/evaluate.py`, `docs/validation.md`

- [ ] For every claimed combination of conditions, test 100 distinct visible holes plus difficult cases. Compare with the shot log, photos and manual scores.
- [ ] Report the plan metrics by condition, including latency, review rate, invisible hits, duplicates and incorrect scores. Record the cause of each failure.

### 23. Check sustained operation
S · After 20, 21 · `docs/device-matrix.md`, `integration_test/session_test.dart`

- [ ] Document the model, OS, lens, mode, actual resolution, heat, battery and memory use, and behavior during interruptions.
- [ ] Test a 30-minute session and a separate recording with no new holes. Repeat after changing the lighting. Limit modes that have yet to pass validation.

### 24. Prepare tester builds
M · After 22, 23 · `ios/Runner/Info.plist`, `android/app/src/main/AndroidManifest.xml`, `docs/beta.md`

- [ ] Prepare builds for TestFlight and Google Play internal testing, a camera permission explanation, supported modes and feedback instructions.
- [ ] On clean installations, check permissions, the first session, export and deletion. Compare the data handling disclosures with actual behavior.

**Checkpoint H**
- [ ] Compare measured results with pilot targets. Show testers the limits and identify configurations where manual confirmation is required.

## Phase 6. Video after validating the base version

### 25. Save the event window on iOS
M · After 24 · `ios/Runner/Replay/`

- [ ] Keep a bounded buffer of encoded frames and timestamps in memory. Capture up to two seconds before the change and three seconds after it, accounting for keyframes.
- [ ] On a device, test a hit immediately after starting, two adjacent events, stopping midway through a clip and low storage.

### 26. Save the event window on Android
M · After 24 · `android/app/src/main/kotlin/replay/`

- [ ] Encode a playable MP4 with the same time window. Disable recording and warn the user if it degrades the analysis stream.
- [ ] Repeat the scenarios from task 25 on Android. Compare buffer sizes and detection results with video on and off.

### 27. Overlay markers and share the clip
M · After 25, 26 · `lib/export/video.dart`, `ios/Runner/Replay/Export.swift`, `android/app/src/main/kotlin/replay/Export.kt`, `integration_test/video_test.dart`

- [ ] Export a short silent MP4 that reflects manual corrections. The marker appears at the first visible change and follows the sheet. Let the user preview the video and open the system share sheet.
- [ ] Compare the event time with the first marked frame. Check cropping, rotation, multiple events and temporary file cleanup. Repeat tasks 22–23 with video enabled.

**Checkpoint I**
- [ ] On every supported configuration the clip plays, its score matches the snapshot and the original quality targets still hold. Keep image export available on other configurations.
