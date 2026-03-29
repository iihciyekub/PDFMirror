import AppKit
import SwiftUI

struct MacMenuBarView: View {
    @ObservedObject var viewModel: MacHostViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                statusSection
                folderSection
                connectedPeersSection
                pairingSection
                launchAtLoginSection
                actionSection
                errorSection
            }
            .padding(20)
        }
        .frame(minWidth: 420, minHeight: 560, alignment: .topLeading)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            Image("MenuBarMark")
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: 30, height: 30)
                .foregroundStyle(Color(nsColor: viewModel.connectionTint))

            VStack(alignment: .leading, spacing: 4) {
                Text("PDF Mirror Host")
                    .font(.title3.weight(.semibold))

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

    private var statusSection: some View {
        HStack(spacing: 10) {
            StatusCard(
                title: "Host",
                value: viewModel.libraryStatusSummary,
                tint: viewModel.libraryStatusTint
            )

            StatusCard(
                title: "Devices",
                value: "\(viewModel.connectedPeers.count)",
                tint: viewModel.connectedPeers.isEmpty ? .secondaryLabelColor : .systemGreen
            )

            StatusCard(
                title: "Pairing",
                value: "\(viewModel.pendingPairings.count)",
                tint: viewModel.pendingPairings.isEmpty ? .secondaryLabelColor : .systemOrange
            )
        }
    }

    private var folderSection: some View {
        VStack(alignment: .leading, spacing: 10) {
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
                        Image(systemName: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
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
            VStack(alignment: .leading, spacing: 10) {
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
            VStack(alignment: .leading, spacing: 12) {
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
        VStack(alignment: .leading, spacing: 8) {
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
        VStack(alignment: .leading, spacing: 10) {
            Text("Actions")
                .font(.headline)

            HStack {
                Button(viewModel.library == nil ? "Choose Folder" : "Change Folder") {
                    viewModel.chooseDirectory()
                }
                .buttonStyle(.borderedProminent)

                Spacer(minLength: 0)

                if viewModel.library != nil {
                    Button("Reveal in Finder") {
                        viewModel.revealCurrentFileInFinder()
                    }
                }
            }

            HStack {
                Button("Clear Folder", role: .destructive) {
                    viewModel.clearSelection()
                }
                .disabled(viewModel.library == nil)

                Spacer(minLength: 0)

                Button("Quit PDF Mirror") {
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

private struct StatusCard: View {
    let title: String
    let value: String
    let tint: NSColor

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)

            Text(value)
                .font(.headline.weight(.semibold))
                .foregroundStyle(Color(nsColor: tint))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color.secondary.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private extension View {
    func panelSectionStyle() -> some View {
        padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.secondary.opacity(0.08))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
