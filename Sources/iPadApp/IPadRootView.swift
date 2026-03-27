import PDFMirrorShared
import SwiftUI

struct IPadRootView: View {
    @ObservedObject var viewModel: IPadClientViewModel
    @State private var showsDocumentChrome = false
    @State private var showsDocumentPicker = false
    @State private var chromeHideTask: Task<Void, Never>?

    var body: some View {
        ZStack {
            if let document = viewModel.document {
                IPadPDFView(document: document, overlayController: viewModel.overlayController)
                    .ignoresSafeArea()
                    .simultaneousGesture(
                        TapGesture().onEnded {
                            toggleChrome()
                        }
                    )
                    .overlay {
                        if showsDocumentChrome {
                            documentChrome
                                .transition(.opacity.combined(with: .move(edge: .top)))
                        }
                    }
                    .onAppear {
                        revealChromeTemporarily()
                    }
                    .onDisappear {
                        cancelChromeHide()
                    }
                    .onChange(of: viewModel.hasUnsavedInk) { _, hasUnsavedInk in
                        if hasUnsavedInk {
                            revealChromeTemporarily(duration: 6)
                        }
                    }
            } else {
                NavigationStack {
                    VStack(spacing: 20) {
                        Text(viewModel.appTitle)
                            .font(.largeTitle.weight(.semibold))

                        if let pairingCode = viewModel.pairingCode {
                            Text(pairingCode)
                                .font(.system(size: 44, weight: .bold, design: .monospaced))
                            Text(viewModel.pairingSubmitted ? "Waiting for Mac to approve this iPad." : "Confirm this pairing code, then approve it on the Mac.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: 360)

                            Button(viewModel.pairingSubmitted ? "Confirmed on iPad" : "Confirm Pairing Code") {
                                viewModel.confirmPairing()
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(viewModel.pairingSubmitted)
                        } else {
                            if viewModel.availableHosts.isEmpty {
                                ContentUnavailableView(
                                    "Searching for Mac Host",
                                    systemImage: "wifi",
                                    description: Text("Open the Mac app on the same Wi-Fi network and choose a folder of PDFs.")
                                )
                            } else {
                                List(viewModel.availableHosts) { host in
                                    Button {
                                        viewModel.connect(to: host)
                                    } label: {
                                        HStack {
                                            Image(systemName: "desktopcomputer")
                                            Text(host.name)
                                            Spacer()
                                            Text("Connect")
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                                .scrollContentBackground(.hidden)
                            }
                        }

                        if let lastError = viewModel.lastError {
                            Text(lastError)
                                .foregroundStyle(.red)
                        }
                    }
                    .padding(32)
                }
            }
        }
        .background(Color.black.ignoresSafeArea())
        .statusBar(hidden: true)
        .persistentSystemOverlays(.hidden)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showsDocumentPicker) {
            documentPickerSheet
        }
    }

    @ViewBuilder
    private var documentChrome: some View {
        VStack {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(viewModel.fileName)
                        .font(.headline)
                        .lineLimit(1)

                    if viewModel.hasUnsavedInk {
                        Text("Unsaved changes")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.orange)
                    }
                }

                Spacer(minLength: 0)

                if !viewModel.availableDocuments.isEmpty {
                    Button {
                        showsDocumentPicker = true
                        revealChromeTemporarily(duration: 8)
                    } label: {
                        Label("Files", systemImage: "list.bullet.rectangle.portrait")
                    }
                    .buttonStyle(.bordered)
                }

                Button(viewModel.isSaving ? "Saving..." : "Save") {
                    viewModel.saveInk()
                    revealChromeTemporarily()
                }
                .buttonStyle(.borderedProminent)
                .disabled(!viewModel.hasUnsavedInk || viewModel.isSaving)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(.ultraThinMaterial, in: Capsule())
            .padding(.horizontal)
            .padding(.top, 12)

            Spacer()
        }
    }

    private func toggleChrome() {
        withAnimation(.easeInOut(duration: 0.2)) {
            showsDocumentChrome.toggle()
        }

        if showsDocumentChrome {
            scheduleChromeHide(after: 3)
        } else {
            cancelChromeHide()
        }
    }

    private func revealChromeTemporarily(duration: UInt64 = 3) {
        withAnimation(.easeInOut(duration: 0.2)) {
            showsDocumentChrome = true
        }
        scheduleChromeHide(after: duration)
    }

    private func scheduleChromeHide(after seconds: UInt64) {
        cancelChromeHide()
        chromeHideTask = Task {
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showsDocumentChrome = false
                }
            }
        }
    }

    private func cancelChromeHide() {
        chromeHideTask?.cancel()
        chromeHideTask = nil
    }

    private var documentPickerSheet: some View {
        NavigationStack {
            List(viewModel.availableDocuments) { document in
                Button {
                    viewModel.showDocument(document.documentID)
                    showsDocumentPicker = false
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: document.documentID == viewModel.selectedDocumentID ? "checkmark.circle.fill" : "doc.text")
                            .foregroundStyle(document.documentID == viewModel.selectedDocumentID ? .green : .secondary)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(document.fileName)
                                .foregroundStyle(.primary)
                                .lineLimit(2)

                            if document.documentID == viewModel.selectedDocumentID {
                                Text("Currently showing")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .navigationTitle("PDF Files")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        showsDocumentPicker = false
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
