# TapTag

An iPhone app that designs beer labels and writes them over NFC to Waveshare 2.7" black-and-white NFC-powered e-paper modules, **Rev2.2** (264 × 176, used upright as 176 × 264). Original boards are recognised and refused.

## Install on your iPhone

You need an iPhone with iOS 17 or later, a version of Xcode that supports its iOS (Xcode 27 for iOS 27), and a paid Apple Developer account (free accounts can't use NFC).

1. Open `TapTag.xcodeproj`.
2. In the TapTag target's Signing & Capabilities tab, choose your team. If the bundle identifier is taken, change it.
3. Connect the iPhone, select it at the top of the window and press Run.

In the Simulator you can create labels but not write them. To try a pretend write there, set the scheme's Run build configuration to Debug (it is Release, so that the app runs smoothly) and add the launch argument `-simulateTag success` (or `lostContact`, `unsupported`, `unconfirmed`, `cancelled`) to the scheme.

## Write a label

1. Tap **New label** and follow the steps: name, strength, logo. Only the name is needed; brewery, style, strength and logo can be left out. Use **Line art** for flat logos and **Photo** for pictures.
2. The finished label is stored. Tap **Done** to write it another time. Turn on **Negative** for white on black, and **Flip 180°** if labels come out upside down on your module.
3. Tap **Write to tag** and hold the top of the iPhone's back flat against the module's antenna.
4. Keep still until the app says the label is written. The module has no battery, so it needs the phone for the whole refresh.

To write a label again, scroll to it on the home screen or search for its name, brewery or style, and tap it. You can also edit or delete it there. If you leave the steps early, **New label** offers to continue where you stopped.

If contact is lost, move the phone a little and tap **Try again**. Thick or metal cases can block NFC. **Show details** gives the step that failed.

## Font

Headings and labels use Gainsborough Serif, a commercial font that isn't in this repository. If you have a license, put `gainsborough-serif.otf` in `TapTagKit/Sources/TapTagKit/Fonts/`. Without it, the app uses a standard font.

## Code

- `TapTagKit/`: label drawing and storage, image packing, the write protocol and its tests. No UIKit or Core NFC.
- `TapTag/`: the SwiftUI app and the Core NFC connection.
- `openspec/`: requirements and design decisions.

```sh
(cd TapTagKit && swift test)
xcodebuild test -project TapTag.xcodeproj -scheme TapTag -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

After an intended change to the label design, record new reference images with `RECORD_REFERENCES="$PWD/Tests/TapTagKitTests/References" swift test` in `TapTagKit`.

`testFilesLogo` is skipped unless the Simulator's Files app has `taptag-logo.png` (any image) and `taptag-broken.png` (a text file with that name) in On My iPhone.

## Credits

The write protocol comes from Waveshare's ST25R3911B reader demo and from [KegInker](https://github.com/cacack/keginker) (Apache 2.0).
