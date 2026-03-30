# PDF Mirror

PDF Mirror is a two-device PDF workflow for macOS and iPadOS:

- `PDFMirrorMac` hosts one folder of PDFs on the Mac.
- `PDFMirrorPad` discovers the Mac on the local network, pairs with it, browses the hosted catalog, opens a PDF full-screen, and saves ink annotations back to the Mac.
- The source PDF is never rewritten in place. Ink is stored separately and rendered back as PDF annotations.

## Current Status

- The macOS app currently runs as a menu bar utility app with no Dock icon.
- The macOS host opens from the menu bar as a compact panel: folder hosting, pairing, connected devices, launch-at-login, and icon-first actions.
- The iPad app remains the reading and annotation client.
- The iPad app now opens to a visible host-selection screen, requires the user to choose which Mac to connect to, and exposes an in-preview disconnect action for switching hosts.

## Project Layout

- `project.yml`: XcodeGen definition for the whole project.
- `Sources/Shared`: shared sync, models, storage, trust state, and PDF logic.
- `Sources/MacApp`: macOS host app code.
- `Sources/iPadApp`: iPad/iPhone client app code.
- `Resources/Mac`: macOS `Info.plist` and asset catalog.
- `Resources/iPad`: iPad/iPhone `Info.plist`, launch screen, app icons, and asset catalog.
- `Tools`: helper scripts used during local development.

## Pairing Flow

1. Open `PDFMirrorMac`.
2. Choose a folder containing PDFs.
3. Open `PDFMirrorPad` on the same local network.
4. Wait for the host list to appear, then select the Mac host on iPad.
5. Confirm the pairing code on iPad.
6. Accept the pending pairing in the Mac menu bar panel.
7. Open a PDF on iPad, annotate it, and save the ink back to the Mac.
8. Use `Disconnect` from the iPad PDF preview chrome whenever you want to leave the current host and pick a different Mac.

## Build Setup

Generate the Xcode project from `project.yml` when target or resource definitions change:

```bash
xcodegen generate
```

Open the project in Xcode:

```bash
open PDFMirror.xcodeproj
```

## Build And Run: macOS App

In Xcode:

1. Open `PDFMirror.xcodeproj`
2. Select the `PDFMirrorMac` scheme
3. Choose `My Mac`
4. Press Run

From the command line, build the macOS app:

```bash
xcodebuild -project PDFMirror.xcodeproj -scheme PDFMirrorMac -destination 'platform=macOS' build
```

The built macOS app is typically here:

```bash
~/Library/Developer/Xcode/DerivedData/PDFMirror-*/Build/Products/Debug/PDF\ Mirror\ Mac.app
```

You can launch it from Terminal with:

```bash
open ~/Library/Developer/Xcode/DerivedData/PDFMirror-*/Build/Products/Debug/PDF\ Mirror\ Mac.app
```

Current macOS host behavior:

- It launches as a menu bar extra, not as a normal Dock app window.
- The panel is sized to its content and keeps the host controls compact.
- The current development bundle identifier is `com.iipro.pdfmirror.mac.dev` so macOS treats the latest debug host as a fresh menu bar utility during local iteration.

Install the latest macOS build into `/Applications`:

```bash
cp -R ~/Library/Developer/Xcode/DerivedData/PDFMirror-*/Build/Products/Debug/PDF\ Mirror\ Mac.app /Applications/
open /Applications/PDF\ Mirror\ Mac.app
```

Replace an existing local install with the newest build:

```bash
rm -rf /Applications/PDF\ Mirror\ Mac.app
cp -R ~/Library/Developer/Xcode/DerivedData/PDFMirror-*/Build/Products/Debug/PDF\ Mirror\ Mac.app /Applications/
open /Applications/PDF\ Mirror\ Mac.app
```

## Build And Run: iPad App

In Xcode:

1. Open `PDFMirror.xcodeproj`
2. Select the `PDFMirrorPad` scheme
3. Choose an iPad simulator or a real iPad
4. Press Run

From the command line, build for an iPad simulator:

```bash
xcodebuild -project PDFMirror.xcodeproj -scheme PDFMirrorPad -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4),OS=26.4' build
```

If you want to build for any available simulator, first list destinations:

```bash
xcodebuild -project PDFMirror.xcodeproj -scheme PDFMirrorPad -showdestinations
```

## Notes For Local Testing

- Mac and iPad must be on the same local network.
- Apple Pencil annotation is only relevant on iPad hardware.
- The macOS app is the host; the iPad app is the client.
- If no Mac host is currently discoverable, the iPad app should show a visible `Searching for Mac Host` empty state rather than a blank black launch screen.
- `PDF Mirror Mac` is expected to stay in the menu bar and not appear in the Dock.
- If you change `project.yml`, regenerate the Xcode project before building.

## Repository Cleanup

The following generated or design-export-only paths were removed because they were not referenced by the Xcode project:

- `Untitled.icon/`
- `Untitled Exports/`
- `Icon-iOS-Default-1024x1024@1x.png`

Kept on purpose:

- `Resources/Mac/Assets.xcassets`
- `Resources/iPad/Assets.xcassets`
- `Resources/iPad/AppIcons`
- `Tools/`

## Verified Commands

macOS build:

```bash
xcodebuild -project PDFMirror.xcodeproj -scheme PDFMirrorMac -destination 'platform=macOS' build
```

iPad simulator build:

```bash
xcodebuild -project PDFMirror.xcodeproj -scheme PDFMirrorPad -destination 'platform=iOS Simulator,name=iPad Air 11-inch (M4),OS=26.4' build
```
