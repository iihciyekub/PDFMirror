import AppKit
import SwiftUI

struct MacMenuBarView: View {
    @ObservedObject var viewModel: MacHostViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 10) {
                Image("MenuBarMark")
                    .renderingMode(.template)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 28, height: 28)
                    .foregroundStyle(Color(nsColor: viewModel.connectionTint))

                VStack(alignment: .leading, spacing: 2) {
                    Text("PDF Mirror Host")
                        .font(.headline)
                    Text(viewModel.connectionSummary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)

                Circle()
                    .fill(Color(nsColor: viewModel.libraryStatusTint))
                    .frame(width: 10, height: 10)
                    .overlay(
                        Circle()
                            .stroke(Color.black.opacity(0.18), lineWidth: 0.5)
                    )
                    .help(viewModel.libraryStatusSummary)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text("Hosted Folder")
                        .font(.subheadline.weight(.semibold))
                    Text(viewModel.library == nil ? viewModel.libraryStatusSummary : viewModel.selectedFolderName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color(nsColor: viewModel.libraryStatusTint))

                    Spacer(minLength: 0)

                    if viewModel.library != nil {
                        Button {
                            viewModel.refreshHostedFolder()
                        }
                        label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .buttonStyle(.bordered)
                        .help("Refresh Folder")
                    }
                }
            }

            if !viewModel.connectedPeers.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Device Names")
                        .font(.subheadline.weight(.semibold))

                    ForEach(viewModel.connectedPeers) { peer in
                        HStack(spacing: 8) {
                            Label(peer.name, systemImage: "iphone.and.arrow.forward")
                                .font(.subheadline)

                            Spacer(minLength: 0)

                            Button {
                                viewModel.removeConnectedPeer(peer)
                            } label: {
                                Image(systemName: "person.crop.circle.badge.xmark")
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                            .help("Remove and Block Device")
                        }
                    }
                }
            }

            if !viewModel.pendingPairings.isEmpty {
                Divider()
                VStack(alignment: .leading, spacing: 10) {
                    Text("Pending Pairing")
                        .font(.subheadline.weight(.semibold))

                    ForEach(viewModel.pendingPairings) { pendingPairing in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(pendingPairing.code)
                                .font(.system(size: 24, weight: .bold, design: .monospaced))
                            Text("Device: \(pendingPairing.peer.name)")
                                .foregroundStyle(.secondary)
                            Text(viewModel.pairingStatusText(for: pendingPairing))
                                .foregroundStyle(Color(nsColor: viewModel.pairingStatusTint(for: pendingPairing)))

                            if pendingPairing.peerConfirmed {
                                Button("Accept Pairing") {
                                    viewModel.acceptPairing(pendingPairing)
                                }
                                .buttonStyle(.borderedProminent)
                                .disabled(!viewModel.canAcceptPairing(pendingPairing))
                            } else {
                                Text("Confirm the code on the iPad first.")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }

            if let fileError = viewModel.fileError {
                Divider()
                Text(fileError)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Toggle("Launch at Login", isOn: Binding(
                    get: { viewModel.launchAtLoginEnabled },
                    set: { viewModel.setLaunchAtLogin($0) }
                ))

                if let launchAtLoginMessage = viewModel.launchAtLoginMessage {
                    Text(launchAtLoginMessage)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Divider()

            HStack {
                Button {
                    viewModel.chooseDirectory()
                }
                label: {
                    Image(systemName: viewModel.library == nil ? "folder.badge.plus" : "folder")
                }
                .buttonStyle(.borderedProminent)
                .help(viewModel.library == nil ? "Choose Folder" : "Change Folder")

                if viewModel.library != nil {
                    Button {
                        viewModel.revealCurrentFileInFinder()
                    }
                    label: {
                        Image(systemName: "folder.badge.gearshape")
                    }
                    .help("Reveal in Finder")

                    Button {
                        viewModel.exportAnnotatedPDF()
                    }
                    label: {
                        Image(systemName: "square.and.arrow.down")
                    }
                    .help("Export Annotated PDF")

                    Button {
                        viewModel.clearSelection()
                    }
                    label: {
                        Image(systemName: "trash")
                    }
                    .help("Clear Folder")
                }

                Spacer()

                Button {
                    NSApplication.shared.terminate(nil)
                } label: {
                    Image(systemName: "power")
                }
                .help("Quit PDF Mirror")
            }
        }
        .padding(16)
        .frame(width: 320)
    }
}
