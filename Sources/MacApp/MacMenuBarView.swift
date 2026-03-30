import AppKit
import SwiftUI

struct MacMenuBarView: View {
    @ObservedObject var viewModel: MacHostViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            folderSection
            connectedPeersSection
            pairingSection
            launchAtLoginSection
            actionSection
            errorSection
        }
        .padding(16)
        .frame(width: 400, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: viewModel.menuBarIconName)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Color(nsColor: headerIconTint))
                .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text("PDF Mirror Host")
                        .font(.title3.weight(.semibold))

                    Text(headerStatusText)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color(nsColor: headerIconTint))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color(nsColor: headerIconTint).opacity(0.12))
                        .clipShape(Capsule())
                }

                Text(viewModel.connectionSummary)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if let library = viewModel.library {
                    Text("\(library.documents.count) PDFs ready to sync")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 0)
        }
    }

    private var headerIconTint: NSColor {
        viewModel.connectedPeers.isEmpty ? .secondaryLabelColor : .systemGreen
    }

    private var headerStatusText: String {
        viewModel.connectedPeers.isEmpty ? "Idle" : "Connected"
    }

    private var folderSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("Hosted Folder")
                    .font(.headline)

                Text(viewModel.library == nil ? "Not selected" : viewModel.selectedFolderName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color(nsColor: viewModel.libraryStatusTint))

                Spacer(minLength: 0)

                if viewModel.library != nil {
                    Button {
                        viewModel.refreshHostedFolder()
                    } label: {
                        if viewModel.isRefreshingHostedFolder {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(viewModel.isRefreshingHostedFolder)
                    .help("Refresh Folder")
                }
            }

            Text(viewModel.hostedFolderPath)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .panelSectionStyle()
    }

    @ViewBuilder
    private var connectedPeersSection: some View {
        if !viewModel.connectedPeers.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Connected Devices")
                    .font(.headline)

                ForEach(viewModel.connectedPeers) { peer in
                    HStack(spacing: 10) {
                        Label(peer.name, systemImage: "iphone.gen3")
                            .font(.subheadline)

                        Spacer(minLength: 0)

                        Button("Remove") {
                            viewModel.removeConnectedPeer(peer)
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }
            .panelSectionStyle()
        }
    }

    @ViewBuilder
    private var pairingSection: some View {
        if !viewModel.pendingPairings.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Pending Pairing")
                    .font(.headline)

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
                    .panelSectionStyle()
                }
            }
        }
    }

    private var launchAtLoginSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Preferences")
                .font(.headline)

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
        .panelSectionStyle()
    }

    private var actionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Actions")
                .font(.headline)

            HStack(spacing: 8) {
                ActionIconButton(
                    systemName: viewModel.library == nil ? "folder.badge.plus" : "folder",
                    helpText: viewModel.library == nil ? "Choose Folder" : "Change Folder",
                    prominence: .primary
                ) {
                    viewModel.chooseDirectory()
                }

                if viewModel.library != nil {
                    ActionIconButton(
                        systemName: "safari",
                        helpText: "Reveal In Finder"
                    ) {
                        viewModel.revealCurrentFileInFinder()
                    }
                }

                ActionIconButton(
                    systemName: "trash",
                    helpText: "Clear Folder",
                    isDisabled: viewModel.library == nil
                ) {
                    viewModel.clearSelection()
                }

                Spacer(minLength: 0)

                ActionIconButton(
                    systemName: "power",
                    helpText: "Quit PDF Mirror"
                ) {
                    NSApplication.shared.terminate(nil)
                }
            }
        }
        .panelSectionStyle()
    }

    @ViewBuilder
    private var errorSection: some View {
        if let fileError = viewModel.fileError {
            Text(fileError)
                .font(.footnote)
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.red.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}

private struct ActionIconButton: View {
    enum Prominence {
        case standard
        case primary
    }

    let systemName: String
    let helpText: String
    var prominence: Prominence = .standard
    var isDisabled = false
    let action: () -> Void

    @ViewBuilder
    var body: some View {
        if prominence == .primary {
            buttonLabel
                .buttonStyle(.borderedProminent)
        } else {
            buttonLabel
                .buttonStyle(.bordered)
        }
    }

    private var buttonLabel: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 16, weight: .semibold))
                .frame(width: 28, height: 28)
        }
        .controlSize(.small)
        .help(helpText)
        .disabled(isDisabled)
    }
}

private extension View {
    func panelSectionStyle() -> some View {
        padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.secondary.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
