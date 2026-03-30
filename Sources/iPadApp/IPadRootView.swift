import PDFMirrorShared
import SwiftUI

struct IPadRootView: View {
    private enum PendingClearAction: Identifiable {
        case currentPage
        case allInk

        var id: Int {
            switch self {
            case .currentPage:
                return 0
            case .allInk:
                return 1
            }
        }
    }

    @ObservedObject var viewModel: IPadClientViewModel
    @State private var showsDocumentChrome = false
    @State private var showsDocumentPicker = false
    @State private var chromeHideTask: Task<Void, Never>?
    @State private var pendingClearAction: PendingClearAction?

    var body: some View {
        ZStack {
            if let document = viewModel.document {
                IPadPDFView(
                    document: document,
                    overlayController: viewModel.overlayController,
                    isDrawingModeEnabled: viewModel.isDrawingModeEnabled
                )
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
                deviceSelectionView
            }
        }
        .background(rootBackgroundColor.ignoresSafeArea())
        .statusBar(hidden: true)
        .persistentSystemOverlays(.hidden)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showsDocumentPicker) {
            documentPickerSheet
        }
        .confirmationDialog(
            clearDialogTitle,
            isPresented: Binding(
                get: { pendingClearAction != nil },
                set: { isPresented in
                    if !isPresented {
                        pendingClearAction = nil
                    }
                }
            ),
            titleVisibility: .visible
        ) {
            switch pendingClearAction {
            case .currentPage:
                Button("Clear This Page", role: .destructive) {
                    viewModel.clearCurrentPageInk()
                    revealChromeTemporarily(duration: 6)
                }
            case .allInk:
                Button("Clear All Ink", role: .destructive) {
                    viewModel.clearAllInk()
                    revealChromeTemporarily(duration: 6)
                }
            case .none:
                EmptyView()
            }

            Button("Cancel", role: .cancel) {}
        } message: {
            Text(clearDialogMessage)
        }
    }

    private var rootBackgroundColor: Color {
        viewModel.document == nil ? Color(uiColor: .systemBackground) : .black
    }

    private var deviceSelectionView: some View {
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
                } else if viewModel.availableHosts.isEmpty {
                    ContentUnavailableView(
                        "Searching for Mac Host",
                        systemImage: "wifi",
                        description: Text("Open the Mac app on the same Wi-Fi network and choose a folder of PDFs.")
                    )
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.primary, .secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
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
                    .background(Color(uiColor: .systemBackground))
                }

                if let lastError = viewModel.lastError {
                    Text(lastError)
                        .foregroundStyle(.red)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(32)
            .background(Color(uiColor: .systemBackground))
        }
    }

    @ViewBuilder
    private var documentChrome: some View {
        VStack {
            VStack(spacing: 12) {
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

                    Button {
                        viewModel.disconnectFromHost()
                    } label: {
                        Label("Disconnect", systemImage: "cable.connector.slash")
                    }
                    .buttonStyle(.bordered)
                    .tint(.red)

                    Button(viewModel.isSaving ? "Saving..." : "Save") {
                        viewModel.saveInk()
                        revealChromeTemporarily()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!viewModel.hasUnsavedInk || viewModel.isSaving)
                }

                HStack(spacing: 10) {
                    Button {
                        viewModel.toggleDrawingMode()
                        revealChromeTemporarily(duration: 6)
                    } label: {
                        Label(
                            viewModel.isDrawingModeEnabled ? "Draw" : "Browse",
                            systemImage: viewModel.isDrawingModeEnabled ? "pencil.tip" : "hand.draw"
                        )
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(viewModel.isDrawingModeEnabled ? .blue : .gray)

                    Button {
                        viewModel.undoInk()
                        revealChromeTemporarily(duration: 6)
                    } label: {
                        Image(systemName: "arrow.uturn.backward")
                            .frame(width: 18, height: 18)
                    }
                    .buttonStyle(.bordered)
                    .disabled(!viewModel.isDrawingModeEnabled || !viewModel.canUndoInk)

                    Button {
                        pendingClearAction = .currentPage
                    } label: {
                        Label("Clear Page", systemImage: "eraser")
                    }
                    .buttonStyle(.bordered)
                    .disabled(!viewModel.isDrawingModeEnabled)

                    Button {
                        pendingClearAction = .allInk
                    } label: {
                        Label("Clear All", systemImage: "trash")
                    }
                    .buttonStyle(.bordered)
                    .disabled(!viewModel.isDrawingModeEnabled)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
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

    private var clearDialogTitle: String {
        switch pendingClearAction {
        case .currentPage:
            return "Clear this page?"
        case .allInk:
            return "Clear all ink?"
        case .none:
            return ""
        }
    }

    private var clearDialogMessage: String {
        switch pendingClearAction {
        case .currentPage:
            return "This removes all unsaved handwriting from the current page."
        case .allInk:
            return "This removes all unsaved handwriting from every page."
        case .none:
            return ""
        }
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
