# Design

## Context

See proposal.md for motivation. The repository is empty apart from OpenSpec, and the Mac has Xcode 26.6. The protocol below comes from reading other people's code. On 2026-12-29 the user wrote to one of their Rev2.2 modules with it from an iPhone 18 Pro Max, and it worked without changes.

**Panel:** 264 × 176 pixels, 1 bit, 0.217 mm pitch (about 117 ppi), about 6 s to refresh. Held portrait it is **176 × 264**. That is the best resolution to output, because anything else would be resampled.

**Part number:** no source found mentions `X002QV0S95`. It looks like a retailer's stock label, so it doesn't tell us the board revision. Waveshare's wiki says Rev2.2 "replaced the NFC chip", and the two generations speak unrelated protocols, so only one is supported: **Rev2.2, which the user confirmed their modules are.**

**Sources**

| Ref | Source | Used for |
|---|---|---|
| S1 | [Waveshare ST25R3911B reader demo](https://files.waveshare.com/wiki/ST25R3911B%20NFC%20Board/ST25R3911B-NFC-Demo.zip), `demo.c` and `EPD_2in7.c` | Rev2.2 commands |
| S2 | [KegInker](https://github.com/cacack/keginker) (Apache 2.0), `docs/architecture/protocols.md` and its writers | Rev2.2 on iPhone, reported working on a 2.7" board; iOS limits |

**iOS limits:** a tag connection lasts roughly 20 s (observed by S2 and others, not documented by Apple). The phone also powers the module, so contact must hold through the refresh.

## Goals / Non-Goals

**Goals:**
- Keep rendering, packing and protocol logic free of UIKit and Core NFC, so it can be tested on the Mac without a phone.
- Make panel orientation and register values easy to correct after the first hardware test.

**Non-Goals:**
- A general e-paper abstraction. Only the 2.7" Rev2.2 board is modeled.

## Decisions

### 1. Native SwiftUI, not React Native

The hard part is Core NFC: raw commands, precise pauses and a short session. React Native would still depend on a native NFC bridge, adding a layer exactly where timing matters, and there is no Android target to justify it. shadcn/ui is a React web library, so neither option could use it directly.

Minimum iOS 17, for the Observation framework and current SwiftUI photo and file pickers.

### 2. App target plus a local Swift package

```
TapTag.xcodeproj
TapTag/              SwiftUI app: views, theme, Core NFC session
TapTagKit/           Swift package (iOS + macOS)
  LabelRenderer      details + logo → Bitmap (176 × 264, 1 bit)
  LabelStore         stored labels on disk
  FramePacker        Bitmap + flip → bytes
  Rev22Writer        Rev2.2 sequence
  TagTransport       protocol: send(Data) async throws -> Data
```

The writer talks only to `TagTransport`. The app implements it over `NFCISO7816Tag`; tests use a scripted fake. `swift test` then covers most of the logic in seconds. The Xcode project uses file-system-synchronized folders, so no project generator is needed.

### 3. Rendering

Core Graphics and Core Text draw straight at 176 × 264, with no scaling afterwards.

- **Layout, top to bottom:** logo, name, a thin rule, then IBU and ABV side by side. With one value blank, the other is centered; with both blank, the rule and row disappear. With no logo, the name takes the space.
- **Name:** Gainsborough Serif, shrunk from the largest size that fits within three lines. 40 characters must fit at the minimum size.
- **Logo:** composited on white, aspect-fit, converted to grayscale, then either Floyd–Steinberg dithered (photo) or thresholded at 50% (line art). Line art is the default, since most beer logos are flat.
- **Text:** drawn in a separate pass without antialiasing and never dithered. At 117 ppi, dithered text edges look ragged.

The preview draws this same `Bitmap` with nearest-neighbor scaling, so it can't differ from what is sent. Flip is applied while packing, not in the preview: the preview always reads upright, with an indicator showing that flip is on.

### 4. Packing

The board takes rows of 22 bytes, most significant bit first, 1 = white.

- **Orientation:** memory `(x, y)` holds label pixel `(x, y)`. S2 calls the opposite way up upright, but this is how the user mounts their modules, so it is the default.
- **Flip:** turns the image by 180°. It is saved under a new key, because early versions used the opposite meaning.
- **Frame:** the controller has 296 rows and shows only the top 264 addresses. Rows are written from the highest address down, so the 264 image rows go first, then 32 white rows: 6,512 bytes.

### 5. Identifying the board

Poll with `.iso14443` and list AID `D2760000850101` in Info.plist; without it iOS doesn't surface Rev2.2 tags as ISO 7816.

| Core NFC tag | Check | Board |
|---|---|---|
| `.iso7816` | historical bytes start with ASCII `YZRCOS` | Rev2.2: write |
| `.miFare` | 7-byte identifier is ASCII `WSDZ10m` | Original: rejected as an unsupported version |
| anything else | | Rejected as not a supported module |

The app sends nothing to a rejected tag. The Rev2.2 check identifies the chip, not the panel size, so the app can't detect a Rev2.2 module of another size.

### 6. Rev2.2 sequence (ISO 7816 APDUs)

Every reply must end in `90 00`. "Set `r`" means `74 99 00 0D 01 r`, then `74 9A 00 0E <len> <data>`.

| Step | Bytes | Then wait |
|---|---|---|
| Unlock | `74 B1 00 00 08 00 11 22 33 44 55 66 77` | |
| Reset | `74 97 00 08 00`, `74 97 01 08 00` | 150 ms each |
| Gate count | set `01` = `27 01 01` | |
| Entry mode | set `11` = `01` | |
| RAM window | set `44` = `00 15`; set `45` = `27 01 00 00` | |
| Border, sensor | set `3C` = `01`; set `18` = `80` | |
| RAM cursor | set `4E` = `00`; set `4F` = `27 01` | 100 ms |
| Image | `74 99 00 0D 01 24`, then 27 × `74 9A 00 0E <len>` + up to 250 bytes | |
| Refresh | set `22` = `F7`, then `74 99 00 0D 01 20` | 200 ms |
| Poll | `74 9B 00 0F 01` until the first byte isn't `01` | 200 ms between polls |

These are S2's values. S1 confirms the commands but sets the controller up differently (software reset, rows 0–263 counting up, refresh `C7`). S2's version is used, and is confirmed on our hardware (see Context). S1's is the fallback.

### 7. Time budget and failures

S2 waits a fixed 6 s before its first poll. On our hardware the picture is finished well before that, so the writer polls from the start and stops as soon as the module changes from busy to not busy. A module that never reports being busy still gets the full 6 s, so an early "not busy" can't end a write while the screen is refreshing.

The writer has a 17 s deadline from connection and fails with "refresh not confirmed" when it passes, before iOS ends the session with a vaguer error. The first real write, with the fixed 6 s wait, took 7.6 s from start to confirmed refresh, which leaves more than 9 s to spare. With polling, a real write on an iPhone took about 4 s and completed normally (timed by the user, by eye).

The writer throws a typed error holding the step, the kind (contact lost, unexpected reply, refresh not confirmed) and the last reply. Losing contact during the refresh is a failure, never a success. Commands aren't retried individually, since repeating a data chunk could shift the image; a retry starts over.

### 8. Liquid beer style

Replaces the shadcn-style cards at the user's request, after comparing three mockups.

- **Look:** golden beer on near-black. Home is a stack of slabs with the latest label in front. The one in the center opens to show its preview. Each wizard step fills the glass further, and while writing, the beer level is the progress bar. The beer is always golden: a color per beer was tried and dropped, because it never reaches the black and white label.
- **Physics:** `LiquidSurface` simulates shallow water in 96 columns, driven by Core Motion's gravity plus 30% of the phone's movement. It keeps the volume constant, follows small tilts exactly and levels off on large ones. A slosh dies out in about 1.5 s; livelier settings felt exaggerated. A real fluid simulation would cost far more for a surface that looks the same.
- **Smoothness:** 960 steps a second, a Catmull–Rom curve between columns, and up to 120 frames a second. A test fails if the surface has visible corners.
- **Foam and bubbles:** the foam is a texture of thousands of tiny bubbles, made once at launch, cut into 24 slices that lean with the surface, and fading into the beer. Sloshing thickens it for a few seconds. Bubbles are mostly specks under 2 points that rise in fine streams, grow on the way up and drift with the beer. Larger bubbles with drawn outlines were tried and looked like a cartoon. The slabs on the home screen stay plain: several fizzing beers at once were too busy.
- **Scrolling the stack:** every label takes the same 160 points of scrolling, and only the drawing moves: a slab closes exactly as much as the next one opens. Changing real heights while scrolling would make the content jump. The slabs and the module are pictures made once, which lean with the phone and are otherwise only moved; only those near the screen exist, and the beer's simulation pauses behind them. Drawing live wavy edges with shadows took 98% of a processor core while scrolling 14 labels in the Simulator, against 19% now, and stuttered on an iPhone. Xcode's Run uses the Release configuration for the same reason. Search and the new label button sit at the bottom right, within reach and off the names.
- **Legibility:** text is drawn light, then recolored dark wherever the beer covers it (`inked()`).
- **Buttons:** the main action is solid dark; others are Liquid Glass, or a frosted material before iOS 26.
- **Font:** Gainsborough Serif in the app and on labels. "IBU" and "ABV" on labels use the system font, because the serif blurs at 13 px. The font is licensed to the user: the file can't be published with the source code.

### Creating logos

Apple's Image Playground sheet is the only built-in way to create images: `ImageCreator`, which let apps use their own screens, stopped working in iOS 27. The app first asks what the logo should show, then opens the sheet with that description plus "simple bold logo with thick black lines on a plain white background", in the sketch style, because fine shading is lost at 1 bit. The result goes through the same conversion as any other logo.

### 9. Wizard and stored labels

Added during implementation at the user's request.

- **Screens:** home (stored labels), wizard (name, strength, logo) and label (preview, flip, write, edit, delete). The wizard ends on the label screen, so a new label and a stored one are written the same way. Writing isn't a wizard step: the label is already stored, and Done leaves it for later. The model holds the current screen as an enum.
- **When a label is stored:** on leaving the logo step, before writing, so a failed write loses nothing.
- **Storage:** one folder per label in Application Support, with `label.json` and `logo.png` (at most 1,024 px on its long side). A personal collection doesn't justify a database. Unreadable folders are skipped, not deleted.
- **Unfinished label:** kept in `UserDefaults` plus one logo file. Edits to a stored label aren't kept until finished.
- **Flip:** one remembered option for the app, not one per label, since it depends on how a module is mounted.

### 10. Licensing

The code is written from the protocol table above. If any KegInker source is ported instead, keep its Apache 2.0 notice.

## Risks / Trade-offs

- **[Register values or orientation may be wrong for our modules]** → settled by the first real write; failure details show the exact step and reply.
- **[Weak coupling between phone and module]** can interrupt a refresh → placement guidance, and a retry that suggests moving or turning the phone.
- **[A password-changed module]** will probably refuse the fixed unlock → reported as a failure at unlock; resetting passwords is out of scope.
- **[A free Apple account can't sign the NFC capability]** → checked in the first task group.
