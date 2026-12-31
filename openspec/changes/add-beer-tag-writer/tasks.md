# Tasks

Tasks marked **(hardware)** need an iPhone and a 2.7" module. All modules are Rev2.2.

## 1. Project setup

- [x] 1.1 Create the `TapTagKit` Swift package (iOS 17, macOS 14) with a test target and verify `swift test` passes
- [x] 1.2 Create `TapTag.xcodeproj` with a SwiftUI app target linked to `TapTagKit` and verify it builds and launches in the Simulator
- [x] 1.3 Add the NFC Tag Reading entitlement (`TAG`), `NFCReaderUsageDescription` and the `D2760000850101` select identifier, and verify a signed build installs on an iPhone **(hardware)**
- [x] 1.4 Add a `.gitignore` for Xcode and Swift build output and verify no build products appear as untracked files

## 2. Protocol core

- [x] 2.1 Add the `Bitmap` type and `FramePacker`, and verify with tests on corner pixels, bit order, flip, the 32 trailing white rows and the 6,512-byte frame size
- [x] 2.2 Add `TagTransport`, the typed write error and a scripted fake transport, and verify a test sees a wrong reply reported with its step and bytes
- [x] 2.3 Implement `Rev22Writer` (design decision 6) and verify the exact command list, monotonic progress and each failure kind against the fake
- [x] 2.4 Add the 17 s deadline and verify with a fake clock that a refresh that never finishes fails as "not confirmed"
- [x] 2.5 Add tag identification and verify tests cover Rev2.2, the original board (unsupported version) and unrelated tags
- [x] 2.6 Add an asymmetric test pattern (one filled corner, an "F", edge lines) and verify its bitmap in a test (since moved to the tests as sample data)

## 3. NFC session

- [x] 3.1 Implement the Core NFC transport for `NFCISO7816Tag` and verify with a unit test that every command the writer sends parses as a valid APDU
- [x] 3.2 Implement the session: polling, multiple-tag handling, connection, prompt messages, cancellation and invalidation, and verify its state changes with unit tests
- [x] 3.3 Add a debug-only button that writes the test pattern and verify it is absent from a Release build (button since removed at the user's request)
- [x] 3.4 Write a real label to a Rev2.2 module, correct orientation or register values if needed, and verify that the user confirms the result **(hardware)**
- [x] 3.5 Record the working Rev2.2 values and write time in design.md, and verify the table matches the code **(hardware)**

## 4. Label rendering

- [x] 4.1 Implement logo conversion (white background, aspect-fit, dither and threshold) and verify with tests on transparent, wide, tall and gradient images
- [x] 4.2 Implement the label layout and verify reference images for: all fields, no logo, blank IBU, blank ABV, both blank, and a 40-character name
- [x] 4.3 Verify with a test that every label is 176 × 264, that text isn't clipped, and that content areas don't overlap

## 5. App interface

- [x] 5.1 Add the dark shadcn-style tokens, large-card components and particle background, and verify them in the Simulator, with the iPhone set to light appearance and with Reduce Motion on
- [x] 5.2 Add the details model with validation (trimmed name, IBU 0–999, ABV 0–99.9, comma or period) and verify each rule with unit tests
- [x] 5.3 Build the form and live preview and verify in the Simulator that edits update the preview and invalid values show errors
- [x] 5.4 Add the logo picker (Photos and Files), replace, remove and conversion toggle, and verify each in the Simulator, including an unreadable file
- [x] 5.5 Add the flip option with its indicator and verify it changes the packed frame but not the preview
- [x] 5.6 Add draft storage and verify details, logo and options survive an app relaunch
- [x] 5.7 Connect the write button to progress, success, failure, retry and copyable failure details, and verify each state using the fake transport
- [x] 5.8 Disable writing with an explanation when NFC is unavailable and verify it in the Simulator

## 6. End-to-end verification

- [ ] 6.1 Write a real label with a logo and verify it matches the preview pixel for pixel by eye, with flip off and on **(hardware)**
- [ ] 6.2 Verify that moving the phone away mid-write, presenting an unrelated NFC card, and cancelling each behave as specified **(hardware)**
- [ ] 6.3 Write ten labels in a row, record successes and times, and verify every failure recovers with a retry **(hardware)**
- [x] 6.4 Add a README covering setup, signing, phone placement and protocol credits, and verify its build steps from a clean clone

## 7. Wizard and stored labels

Replaces the single-screen form from section 5.

- [x] 7.1 Add `LabelStore` and verify with tests that labels survive a reload, edits replace, deletes remove, and unreadable entries are skipped
- [x] 7.2 Build the name, strength and logo steps with progress, back and validation, and verify them in the Simulator
- [x] 7.3 Build the home list and label screen with rewrite, edit and delete, and verify each in the Simulator, including after a relaunch
- [x] 7.4 Keep the unfinished label and offer to continue it, and verify after a relaunch

## 8. Changes after the first real write

- [x] 8.1 Make the user's flipped orientation the default, ignore the old saved setting, and verify both with tests
- [x] 8.2 Remove the test pattern from the app and verify all tests still pass
- [x] 8.3 Give buttons a glass style and verify legibility in the Simulator on iOS 26 or later and on the fallback

## 9. Liquid beer design

- [x] 9.1 Use Gainsborough Serif on labels and in the app, and verify the label reference images and that no text is clipped
- [x] 9.2 Add `LiquidSurface` and verify with tests that it keeps its volume, stays level, settles, is smooth and survives hard shaking
- [x] 9.3 Rebuild the screens around the beer and verify every flow in the Simulator, including the look before iOS 26 and with Reduce Motion on
- [ ] 9.4 Verify on an iPhone that tilt and movement feel natural **(hardware)**

## 10. Create logos with AI

- [x] 10.1 Offer Image Playground in the logo step when it is available, and verify that it builds and that other logo sources still work
- [x] 10.3 Ask for a description and add the black and white instructions to it, and verify both reach the sheet
- [ ] 10.2 Create a logo on an iPhone, write it, and judge how well each style survives black and white **(hardware)**

## 11. Finish writes sooner

- [x] 11.1 Poll during the refresh instead of after a fixed 6 s, and cover early finish, no busy report and lost contact with tests
- [ ] 11.2 Compare the write time with the earlier 7.6 s, and verify the picture is complete and lasts **(hardware)**

## 12. Save without writing

- [x] 12.1 End the wizard at saving, with Done next to Write to tag, and verify that an unwritten label is kept
- [x] 12.2 Offer Write to tag only on an open label, not on the home screen
- [x] 12.3 Let labels scroll to the top of the screen, and fade content under the bar on the other screens
- [x] 12.4 Add a negative option stored with each label, and verify that labels stored earlier still load

## 13. More detailed beer

- [x] 13.1 Draw textured foam, streams of fine bubbles and the glass's shading, and verify all flows and Reduce Motion
- [ ] 13.2 Verify on an iPhone that it looks real and moves smoothly **(hardware)**

## 14. App icon

- [x] 14.1 Add an app icon, and verify that it is in the built app

## 15. Browse and search

- [x] 15.1 Open the label in the center of the stack, stop scrolling at each label and give haptic feedback, and verify in the Simulator
- [x] 15.2 Search labels by name, and verify results, no match, and closing the search
- [x] 15.3 Make scrolling cheap enough to be smooth, measured before and after with 14 labels
- [x] 15.4 Verify on an iPhone that the scroll steps feel right and are smooth **(hardware)**

## 16. Brewery and style

- [x] 16.1 Add brewery and style to labels, below the logo, and verify that labels without them look exactly as before and earlier ones still load
- [x] 16.2 Enter them in the name step with suggestions, show them on the home screen and search them, and verify in the Simulator
- [ ] 16.3 Verify on a tag that the small text is readable **(hardware)**
