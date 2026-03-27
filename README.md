# PDF Mirror

Minimal Apple-native two-device PDF workflow:

- `PDFMirrorMac`: choose one PDF on macOS, host the session, receive saved handwriting.
- `PDFMirrorPad`: discover the nearby Mac, view the PDF full-screen on iPhone or iPad, write with Apple Pencil on iPad, save ink back to Mac.
- The source PDF is never rewritten. Ink is stored as a separate annotation-layer JSON file in Application Support and rendered as PDF ink annotations on both devices.
- The macOS app is a menu bar host. It does not open a preview window.

## Project Layout

- `project.yml`: XcodeGen definition for the workspace.
- `Sources/Shared`: shared models, storage, PDF rendering, local-network sync.
- `Sources/MacApp`: macOS host UI, file selection, bookmark persistence, file monitoring.
- `Sources/iPadApp`: iPhone/iPad viewer UI, immersive PDF presentation, Pencil overlay, save-back flow.
- `Resources/Mac/Assets.xcassets`: menu bar glyph and macOS App Icon assets.
- `Resources/iPad/Assets.xcassets`: iPhone/iPad App Icon assets.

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

- iPhone/iPad target compiles against the installed SDK, and the app runs in simulators on this machine. The only remaining environment issue is asset-catalog compilation for simulator/device builds under the current Xcode runtime mismatch.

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
