import AppKit
import SwiftUI

@main
@MainActor
struct PDFMirrorMacApp: App {
    @StateObject private var viewModel: MacHostViewModel

    init() {
        let initialViewModel = MacHostViewModel()
        _viewModel = StateObject(wrappedValue: initialViewModel)
        initialViewModel.startIfNeeded()
    }

    var body: some Scene {
        MenuBarExtra {
            MacRootView(viewModel: viewModel)
        }
        label: {
            MacMenuBarStatusIcon(viewModel: viewModel)
        }
        .menuBarExtraStyle(.window)

        Settings {
            EmptyView()
        }
    }
}

@MainActor
private struct MacRootView: View {
    @ObservedObject var viewModel: MacHostViewModel

    var body: some View {
        MacMenuBarView(viewModel: viewModel)
    }
}

private struct MacMenuBarStatusIcon: View {
    @ObservedObject var viewModel: MacHostViewModel

    var body: some View {
        Image(systemName: viewModel.menuBarIconName)
            .symbolRenderingMode(.monochrome)
            .help(viewModel.menuBarHelpText)
    }
}
