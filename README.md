# PDF Mirror

Minimal Apple-native two-device PDF workflow:

- `PDFMirrorMac`: choose one folder on macOS, host every PDF inside it, and receive saved handwriting from nearby clients.
- `PDFMirrorPad`: discover the nearby Mac, confirm pairing, browse the hosted PDF catalog, view a document full-screen on iPhone or iPad, write with Apple Pencil on iPad, and save ink back to Mac.
- The source PDF is never rewritten. Ink is stored as a separate annotation-layer JSON file in Application Support and rendered as PDF ink annotations on both devices.
- The macOS app is a menu bar host. It does not open a preview window.

## Current Mac Menu Bar Behavior

- Shows hosted folder status and the loaded folder name.
- Shows connected device count with a compact numeric indicator.
- Shows connected device names and allows removing a trusted device from the Mac menu.
- Shows pending pairing codes and requires:
  - confirmation on the iPad first
  - manual acceptance on the Mac after the iPad confirms
- Provides icon buttons for:
  - choosing or changing the hosted folder
  - revealing the current file in Finder
  - clearing the hosted folder
  - quitting the app

## Project Layout

- `project.yml`: XcodeGen definition for the workspace.
- `Sources/Shared`: shared core framework (`PDFMirrorShared`) containing models, storage, PDF rendering, trust state, and local-network sync used by both apps.
- `Sources/MacApp`: macOS host UI, file selection, bookmark persistence, file monitoring.
- `Sources/iPadApp`: iPhone/iPad viewer UI, immersive PDF presentation, Pencil overlay, save-back flow.
- `Resources/Mac/Assets.xcassets`: menu bar glyph and macOS App Icon assets.
- `Resources/iPad/Assets.xcassets`: iPhone/iPad App Icon assets.

## Pairing Flow

1. Open `PDFMirrorMac` and choose a folder containing PDFs.
2. Open `PDFMirrorPad` on the same network and select the Mac host.
3. Confirm the pairing code on the iPad.
4. Accept the pending pairing from the Mac menu bar panel.
5. The iPad receives the hosted document catalog and can switch documents or save annotations back to the Mac.

## Generate The Project

```bash
xcodegen generate
open PDFMirror.xcodeproj
```

## Verification Notes

- macOS target build verified with:

```bash
xcodebuild -project PDFMirror.xcodeproj -scheme PDFMirrorMac -destination 'platform=macOS' build
```

- macOS app icon packaging verified in the built product:

```bash
plutil -p "build/Debug/PDF Mirror Mac.app/Contents/Info.plist"
ls "build/Debug/PDF Mirror Mac.app/Contents/Resources"
```

- iPhone/iPad target source typechecks against the installed SDK. The Mac target is the primary locally verified build path in this workspace.

- Full-screen smoke-test screenshots are in:

```bash
SmokeTest/ipad_paging_fix.png
SmokeTest/iphone_paging_fix.png
SmokeTest/app_icon_preview.png
```

- Shared and iOS app sources can also be checked directly with:

```bash
SDK=$(xcrun --show-sdk-path --sdk iphonesimulator)
xcrun --sdk iphonesimulator swiftc -sdk "$SDK" -target arm64-apple-ios17.0-simulator -parse-as-library -emit-module -emit-module-path .buildcheck/PDFMirrorShared.swiftmodule -module-name PDFMirrorShared Sources/Shared/PDFMirrorCore.swift
xcrun --sdk iphonesimulator swiftc -sdk "$SDK" -target arm64-apple-ios17.0-simulator -I .buildcheck -typecheck Sources/iPadApp/*.swift
```
