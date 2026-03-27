import SwiftUI

@main
struct PDFMirrorMacApp: App {
    @StateObject private var viewModel = MacHostViewModel()

    var body: some Scene {
        MenuBarExtra {
            MacMenuBarView(viewModel: viewModel)
        } label: {
            ZStack(alignment: .topTrailing) {
                Image("MenuBarMark")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 18, height: 18)
                    .foregroundStyle(.primary)

                Circle()
                    .fill(Color(nsColor: viewModel.libraryStatusTint))
                    .frame(width: 7, height: 7)
                    .overlay(
                        Circle()
                            .stroke(Color.black.opacity(0.2), lineWidth: 0.5)
                    )
                    .offset(x: 4, y: -2)
            }
            .help(viewModel.menuBarHelpText)
        }
        .menuBarExtraStyle(.window)
    }
}
