# Development Log

## 2026-03-30

- iPad connection flow update:
  - Stopped auto-connecting immediately on app launch so the iPad now stays on the device picker and lets the user choose a host explicitly.
  - Limited auto-reconnect to the active session flow instead of restoring a previously remembered host on every cold launch.
  - Added a `Disconnect` action in the PDF preview chrome so the user can leave the current host session and switch to another Mac without relaunching the app.
- iPad startup display fix:
  - Reworked the non-document root background so the empty host-search screen uses the normal system background instead of appearing as a full black screen when no host is available.
  - Expanded the empty-state layout to fill the available space so the startup guidance remains visible during host discovery.
- iPad session cleanup hardening:
  - Added explicit overlay/document state reset when disconnecting from the host so old PDF and annotation state do not linger after returning to the device picker.

## 2026-03-29

- Mac host converted fully into a menu bar utility app:
  - Replaced the standard app window entry with `MenuBarExtra`.
  - Restored `LSUIElement = true` so the host stays out of the Dock and app switcher.
  - Moved host startup to app initialization so the service stays alive even when the panel is closed.
- Mac menu bar UI refreshed:
  - Switched the status icon and header icon to the requested SF Symbol-based app mark with runtime fallback.
  - Removed the old top status cards and tightened the panel layout to fit content height.
  - Replaced bottom text actions with larger icon buttons and reduced surrounding padding.
  - Added the compact left-side app mark back into the header with gray idle / green connected status treatment.
- Mac cleanup:
  - Removed the unused `MenuBarMark.imageset` asset set and stopped generating it from the icon helper script.
  - Removed the unused `MacPDFView.swift` file.
  - Changed the macOS development bundle identifier to `com.iipro.pdfmirror.mac.dev` so macOS menu bar state does not inherit from the earlier build.
- iPad fixes:
  - Added an explicit `UIApplicationSceneManifest` entry for the `PDFMirrorPad` scene delegate to remove the missing scene configuration warning.
  - Replaced the invalid `document.badge.xmark` SF Symbol with `eraser`.
- Mac refresh behavior hardening:
  - Added refresh-in-progress locking and short throttling to the hosted-folder refresh action.
  - Skip rebroadcasting the current snapshot when a manual refresh does not actually change the hosted library structure, reducing noisy repeat traffic during rapid clicks.

## 2026-03-27

- Workflow rule added: after each code or UI change, restart the app(s) so the latest build is actually running before handing off.
- Current expectation:
  - Restart `PDF Mirror Mac` after Mac-side changes.
  - Re-run `PDFMirrorPad` from Xcode after iPad/iPhone-side changes.
- Latest Mac menu bar update:
  - Removed the `Available PDFs` file list from the Mac menu bar panel.
  - Kept only hosted folder path, connected device count, and connected device names.
- Pairing flow security update:
  - iPad now shows the pairing code and must confirm it locally first.
  - Mac no longer auto-accepts echoed pairing codes.
  - The Mac menu bar host must manually click `Accept Pairing` before a new device becomes trusted and receives the catalog/PDF snapshot.
- Latest Mac menu bar polish:
  - The menu bar extra now uses an icon-only entry with no `Host` text.
  - Added a red/green readiness light: red when no folder is loaded, green when a folder is loaded.
  - Replaced the bottom text action buttons with native icon buttons and added English hover tooltips.
- Icon refresh:
  - Rebuilt the Mac and iPad/iPhone app icons into a graphite black / silver monochrome style.
  - Updated the Mac menu bar glyph to match the new icon language.
  - Cleaned the Mac app icon asset set so Xcode no longer sees extra unassigned PNG sizes.

- iPad PDF scaling update:
  - Changed iPad opening behavior from fill-scale to width-fit.
  - Stopped resetting zoom on every layout pass; only rebase on page or size changes.

- iPad display/icon fix:
  - Reworked iPad PDF opening to use a safer PDFKit auto-fit path instead of the previous aggressive width-fill change.
  - Added iOS Assets.xcassets and AppIcon wiring back into the iPad target so the app uses the same generated icon family as Mac.
  - Restored the iOS development team setting after regenerating the project so device builds keep working.

- Icon refresh v2:
  - Switched the Mac and iPad/iPhone icon family to a white background with black document glyphs.
- Git setup:
  - Added a repository `.gitignore` for non-development artifacts such as local builds, release packages, smoke-test outputs, and Xcode user state.
  - Future project commits should stay focused on source, resources, and project configuration.
- Icon refresh v3:
  - Updated the Mac and iPad/iPhone app icons to a simpler white-background black-mark design based on the provided geometric reference.
  - Kept the Mac menu bar icon unchanged on purpose.
- Mac host shell behavior:
  - Restored `LSUIElement = true` so the Mac host runs as a menu bar utility and no longer needs a Dock presence.
- App icon edge fix:
  - Removed transparency and the outer rim from the app icon artwork so the white background stays solid and no dark edge appears when the system re-masks the icon.
- Pairing refresh fix:
  - Moved pairing and connection state that the Mac menu bar reads onto `MacHostViewModel` published properties instead of relying on nested `syncService` reads.
  - This makes the pairing code and `Accept Pairing` button state update immediately after the iPad confirms, without needing a manual menu refresh.
- Pairing flow polish:
  - The Mac pairing panel now only shows the `Accept Pairing` button after the iPad has confirmed the code.
  - If no hosted folder is loaded yet, the panel explains that a folder must be loaded before pairing can be accepted.
