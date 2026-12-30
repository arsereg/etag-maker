# Proposal

## Why

We label beers with Waveshare 2.7" black/white NFC-powered e-paper modules, and the only supported way to update them from an iPhone is Waveshare's dated NFC E-Tag app, which knows nothing about beer labels. A small dedicated app can turn "name, logo, IBU, ABV" into a finished label and write it in one tap.

## What Changes

- Add a native iPhone app (working name **TapTag**) for personal use.
- Add a step-by-step wizard for beer name, IBU and alcohol percentage (ABV), and logo or picture, ending with the write.
- Store every finished label so it can be written again, edited or deleted.
- Generate a portrait 176 × 264, pure black/white label, the panel's native resolution, with a live preview that matches what is written.
- Add a "Flip 180°" option for modules mounted the other way up.
- Write the label over NFC, with progress, confirmation that the screen refreshed, and clear failures with retry.
- Support the Rev2.2 board of the 2.7" module, which is the one we have. The original board uses a different NFC chip and protocol; the app recognizes it and says it isn't supported.
- Style the app as an always-dark glass of golden beer that moves with the iPhone, set in Gainsborough Serif.

The brief calls this a "web app" but asks for native iOS or React Native. It will be a native app: iPhone browsers have no NFC access, and Web NFC elsewhere handles only NDEF messages, not the raw commands these modules need.

**Out of scope:** the original (pre-Rev2.2) board, other Waveshare sizes and color panels, Android, App Store release, cloud sync, and changing the module's password.

## Capabilities

### New Capabilities

- `beer-label`: Entering beer details and producing the portrait black/white label image, including the wizard, stored labels, logo handling, preview and 180° flip.
- `tag-writing`: Detecting a supported 2.7" module and writing a label to it over NFC, with progress, confirmation and error handling.

### Modified Capabilities

None. This is the project's first change.

## Impact

- **Code:** new Xcode project and Swift package in an otherwise empty repository. No third-party runtime dependencies.
- **Hardware:** an NFC-capable iPhone on iOS 17 or later, and the 2.7" Rev2.2 modules. NFC writing can't be tested in the Simulator.
- **Apple account:** the NFC Tag Reading capability needs a paid Apple Developer Program membership.
- **Protocol:** Waveshare doesn't document the wire protocol. It is taken from Waveshare's reader demo and an open-source implementation; see design.md.
