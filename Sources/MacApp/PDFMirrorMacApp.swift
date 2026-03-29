import AppKit
import SwiftUI

@main
struct PDFMirrorMacApp: App {
    @NSApplicationDelegateAdaptor(PDFMirrorMacAppDelegate.self) private var appDelegate
    @StateObject private var viewModel = MacHostViewModel()

    var body: some Scene {
        Window("PDF Mirror Host", id: "main-window") {
            MacRootView(viewModel: viewModel)
        }
        .defaultSize(width: 460, height: 620)
        .commands {
            MacWindowCommands()
        }

        Settings {
            EmptyView()
        }
    }
}

@MainActor
final class PDFMirrorMacAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidBecomeActive(_ notification: Notification) {
        guard NSApp.windows.contains(where: \.isVisible) == false else { return }
        MacWindowRouter.shared.showMainWindow?()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            MacWindowRouter.shared.showMainWindow?()
        }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@MainActor
final class MacWindowRouter {
    static let shared = MacWindowRouter()

    var showMainWindow: (() -> Void)?

    private init() {}
}

private struct MacRootView: View {
    @Environment(\.openWindow) private var openWindow
    @ObservedObject var viewModel: MacHostViewModel

    var body: some View {
        MacMenuBarView(viewModel: viewModel)
            .onAppear {
                MacWindowRouter.shared.showMainWindow = {
                    if let window = NSApp.windows.first(where: { $0.title == "PDF Mirror Host" }) {
                        window.makeKeyAndOrderFront(nil)
                    } else {
                        openWindow(id: "main-window")
                    }
                }
            }
            .task {
                viewModel.startIfNeeded()
            }
    }
}

private struct MacWindowCommands: Commands {
    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            EmptyView()
        }
    }
}
