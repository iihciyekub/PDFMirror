import Combine
import Foundation
import PDFKit
import PDFMirrorShared

#if canImport(AppKit)
import AppKit
import ServiceManagement
import UniformTypeIdentifiers
#endif

@MainActor
final class MacHostViewModel: ObservableObject {
    @Published var library: HostedLibrarySession?
    @Published var selectedFolderName = "No folder selected"
    @Published var hostedFolderPath = "No folder selected"
    @Published var selectedFileName = "No PDF selected"
    @Published var availableDocuments: [DocumentCatalogEntry] = []
    @Published var currentDocumentID: UUID?
    @Published var fileError: String?
    @Published var launchAtLoginEnabled = false
    @Published var launchAtLoginMessage: String?
    @Published var pendingPairings: [PendingPairing] = []
    @Published var connectedPeers: [PeerDevice] = []
    @Published var syncConnectionState: ConnectionState = .unpaired
    @Published var isRefreshingHostedFolder = false

    let syncService: HostSyncService

    private let sessionStore = HostSessionStore(appName: "PDFMirrorMac")
    private let annotationStore = AnnotationStore(appName: "PDFMirrorMac")
    private let identityStore = DeviceIdentityStore(namespace: "PDFMirrorMac")
    private var monitoredURL: URL?
    private var pdfData: Data?
    private var annotationLayer: AnnotationLayer?
    private var fileMonitor: FileChangeMonitor?
    private var cancellables: Set<AnyCancellable> = []
    private var hasStarted = false
    private var lastHostedFolderRefreshAt: Date?

    init() {
        let deviceName = Host.current().localizedName ?? "PDF Mirror Host"
        syncService = HostSyncService(deviceName: deviceName, trustStore: identityStore)
        syncService.onAnnotationUpload = { [weak self] payload in
            await self?.apply(annotationUpload: payload)
        }
        syncService.onDocumentSelection = { [weak self] payload in
            try? await self?.switchToDocument(id: payload.documentID)
        }
    }

    func startIfNeeded() {
        guard !hasStarted else { return }
        hasStarted = true
        bindSyncState()
        syncService.start()
        refreshLaunchAtLoginState()
        Task {
            await restoreSessionIfPossible()
        }
    }

    func restoreSessionIfPossible() async {
        guard let storedLibrary = await sessionStore.load() else { return }
        do {
            try await loadLibrary(storedLibrary)
        } catch {
            fileError = error.localizedDescription
        }
    }

    func selectDirectory(url: URL) async {
        do {
            let nextLibrary = try await makeLibrarySession(for: url, reusing: library?.documents ?? [])
            try await loadLibrary(nextLibrary)
            try await sessionStore.save(nextLibrary)
        } catch {
            fileError = error.localizedDescription
        }
    }

    func acceptPairing(_ pairing: PendingPairing? = nil) {
        syncService.acceptPendingPairing(id: pairing?.id)
    }

    func removeConnectedPeer(_ peer: PeerDevice) {
        syncService.removeTrustedPeer(id: peer.id)
    }

    func canAcceptPairing(_ pairing: PendingPairing) -> Bool {
        pairing.peerConfirmed && library != nil
    }

    func pairingStatusText(for pairing: PendingPairing) -> String {
        if !pairing.peerConfirmed {
            return "Waiting for confirmation on iPad"
        }
        if library == nil {
            return "Load a folder on this Mac to finish pairing"
        }
        return "Ready to accept on Mac"
    }

    func pairingStatusTint(for pairing: PendingPairing) -> NSColor {
        if !pairing.peerConfirmed {
            return .systemOrange
        }
        if library == nil {
            return .systemRed
        }
        return .systemGreen
    }

    func chooseDirectory() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.folder]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = false
        panel.message = "Choose a folder to host every PDF inside it."

        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task {
            await selectDirectory(url: url)
        }
    }

    func refreshHostedFolder() {
        guard library != nil else { return }
        guard !isRefreshingHostedFolder else { return }

        if let lastHostedFolderRefreshAt, Date().timeIntervalSince(lastHostedFolderRefreshAt) < 0.75 {
            return
        }

        isRefreshingHostedFolder = true
        lastHostedFolderRefreshAt = Date()
        Task {
            await refreshHostedFolderContents()
        }
    }

    func selectDocument(_ documentID: UUID) {
        Task {
            try? await switchToDocument(id: documentID)
        }
    }

    func clearSelection() {
        library = nil
        monitoredURL = nil
        pdfData = nil
        annotationLayer = nil
        selectedFolderName = "No folder selected"
        hostedFolderPath = "No folder selected"
        selectedFileName = "No PDF selected"
        availableDocuments = []
        currentDocumentID = nil
        fileError = nil
        fileMonitor?.stop()
        fileMonitor = nil
        syncService.updateCatalog(nil)
        syncService.updateSnapshot(nil)
        pendingPairings = []
        connectedPeers = []
        syncConnectionState = syncService.connectionState
        Task {
            try? await sessionStore.clear()
        }
    }

    func revealCurrentFileInFinder() {
        guard let monitoredURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([monitoredURL])
    }

    func exportAnnotatedPDF() {
        guard let pdfData else {
            fileError = "No PDF is currently loaded."
            return
        }

        guard let document = PDFAnnotationRenderer.makeDisplayDocument(pdfData: pdfData, annotationLayer: annotationLayer) else {
            fileError = "Unable to prepare the annotated PDF."
            return
        }

        guard let exportedData = document.dataRepresentation() else {
            fileError = "Unable to export the annotated PDF."
            return
        }

        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.title = "Export Annotated PDF"
        panel.message = "Save a PDF copy with the current annotations embedded."
        panel.nameFieldStringValue = exportFileName

        if let monitoredURL {
            panel.directoryURL = monitoredURL.deletingLastPathComponent()
        }

        guard panel.runModal() == .OK, let destinationURL = panel.url else { return }

        do {
            try exportedData.write(to: destinationURL, options: [.atomic])
            fileError = nil
        } catch {
            fileError = error.localizedDescription
        }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        guard #available(macOS 13.0, *) else {
            launchAtLoginEnabled = false
            launchAtLoginMessage = "Launch at login requires macOS 13 or later."
            return
        }

        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            refreshLaunchAtLoginState()
            if enabled, SMAppService.mainApp.status == .requiresApproval {
                launchAtLoginMessage = "Approve PDF Mirror in System Settings > Login Items to finish enabling launch at login."
            } else {
                launchAtLoginMessage = nil
            }
        } catch {
            refreshLaunchAtLoginState()
            launchAtLoginMessage = error.localizedDescription
        }
    }

    var connectionSummary: String {
        let connectedCount = connectedPeers.count
        let pendingCount = pendingPairings.count

        if connectedCount > 1 {
            return "\(connectedCount) devices connected"
        }
        if let peer = connectedPeers.first {
            return "\(peer.name) connected"
        }

        switch syncConnectionState {
        case .unpaired:
            return "Not running"
        case .pairedDisconnected:
            return library == nil ? "Choose a folder to start hosting" : "Waiting for iPhone or iPad"
        case .pairing:
            if connectedCount > 0, pendingCount > 0 {
                return "\(connectedCount) connected, \(pendingCount) pairing"
            }
            if pendingCount > 1 {
                return "\(pendingCount) devices pairing"
            }
            return "Pairing in progress"
        case .connectedViewing:
            return "Connected"
        case .unsavedAnnotations:
            return "Client has unsaved ink"
        case .fileUnavailable:
            return "File unavailable"
        }
    }

    var menuBarIconName: String {
        if NSImage(systemSymbolName: "apple.meditate.square.stack.fill", accessibilityDescription: nil) != nil {
            return "apple.meditate.square.stack.fill"
        }
        return "folder"
    }

    var connectionTint: NSColor {
        if fileError != nil {
            return .systemRed
        }
        if !pendingPairings.isEmpty {
            return .systemOrange
        }
        if !connectedPeers.isEmpty {
            return .systemGreen
        }
        return .secondaryLabelColor
    }

    var libraryStatusTint: NSColor {
        library == nil ? .systemRed : .systemGreen
    }

    var libraryStatusSummary: String {
        library == nil ? "No folder loaded" : "Folder loaded"
    }

    var menuBarHelpText: String {
        if let library {
            return "PDF Mirror is hosting \(library.documents.count) PDFs from \(hostedFolderPath)."
        }
        return "PDF Mirror is waiting for a folder."
    }

    var renderedPDFDocument: PDFDocument? {
        guard let pdfData else { return nil }
        return PDFAnnotationRenderer.makeDisplayDocument(pdfData: pdfData, annotationLayer: annotationLayer)
    }

    private func bindSyncState() {
        syncService.$pendingPairings
            .receive(on: DispatchQueue.main)
            .sink { [weak self] pairings in
                self?.pendingPairings = pairings
            }
            .store(in: &cancellables)

        syncService.$connectedPeers
            .receive(on: DispatchQueue.main)
            .sink { [weak self] peers in
                self?.connectedPeers = peers
            }
            .store(in: &cancellables)

        syncService.$connectionState
            .receive(on: DispatchQueue.main)
            .sink { [weak self] state in
                self?.syncConnectionState = state
            }
            .store(in: &cancellables)

        syncService.$lastError
            .receive(on: DispatchQueue.main)
            .sink { [weak self] error in
                self?.fileError = error
            }
            .store(in: &cancellables)
    }

    private func refreshLaunchAtLoginState() {
        guard #available(macOS 13.0, *) else {
            launchAtLoginEnabled = false
            launchAtLoginMessage = nil
            return
        }

        switch SMAppService.mainApp.status {
        case .enabled:
            launchAtLoginEnabled = true
            launchAtLoginMessage = nil
        case .requiresApproval:
            launchAtLoginEnabled = false
            launchAtLoginMessage = "Waiting for approval in System Settings > Login Items."
        case .notFound, .notRegistered:
            launchAtLoginEnabled = false
            launchAtLoginMessage = nil
        @unknown default:
            launchAtLoginEnabled = false
            launchAtLoginMessage = "Unable to determine launch-at-login status."
        }
    }

    private func refreshHostedFolderContents() async {
        guard let library else { return }
        defer { isRefreshingHostedFolder = false }

        do {
            let directoryURL = try resolveDirectoryURL(from: library.directoryBookmark)
            var refreshedLibrary = try await makeLibrarySession(for: directoryURL, reusing: library.documents)

            if
                let currentDocumentID,
                let selectedDocument = library.documents.first(where: { $0.documentID == currentDocumentID }),
                let refreshedSelection = refreshedLibrary.documents.first(where: { $0.fileName == selectedDocument.fileName })
            {
                refreshedLibrary.selectedDocumentID = refreshedSelection.documentID
            }

            if isEquivalentLibraryStructure(refreshedLibrary, to: library) {
                self.library = refreshedLibrary
                syncService.clearLastError()
                fileError = nil
                return
            }

            try await loadLibrary(refreshedLibrary)
            try await sessionStore.save(refreshedLibrary)
            syncService.clearLastError()
            fileError = nil
        } catch {
            fileError = error.localizedDescription
        }
    }

    private func loadLibrary(_ library: HostedLibrarySession) async throws {
        self.library = library
        currentDocumentID = library.selectedDocumentID
        availableDocuments = catalogEntries(from: library.documents)
        if let directoryURL = try? resolveDirectoryURL(from: library.directoryBookmark) {
            selectedFolderName = directoryURL.lastPathComponent
            hostedFolderPath = directoryURL.path
        } else {
            selectedFolderName = "Hosted PDF Folder"
            hostedFolderPath = "Hosted PDF Folder"
        }

        let targetDocumentID = library.selectedDocumentID ?? library.documents.first?.documentID
        guard let targetDocumentID else {
            throw NSError(domain: "PDFMirror", code: 20, userInfo: [NSLocalizedDescriptionKey: "The selected folder does not contain any PDFs."])
        }

        syncService.updateCatalog(DocumentCatalogPayload(documents: availableDocuments, selectedDocumentID: targetDocumentID))
        try await switchToDocument(id: targetDocumentID, persist: false)
    }

    private func makeLibrarySession(for directoryURL: URL, reusing existingDocuments: [DocumentSession]) async throws -> HostedLibrarySession {
        let bookmark = try directoryURL.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
        let pdfURLs = try FileManager.default.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        )
        .filter { $0.pathExtension.lowercased() == "pdf" }
        .sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }

        guard !pdfURLs.isEmpty else {
            throw NSError(domain: "PDFMirror", code: 21, userInfo: [NSLocalizedDescriptionKey: "No PDFs were found in the selected folder."])
        }

        let reusableSessions = Dictionary(uniqueKeysWithValues: existingDocuments.map { ($0.fileName, $0) })
        var documents: [DocumentSession] = []

        for url in pdfURLs {
            let pdfBookmark = try url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
            if let existing = reusableSessions[url.lastPathComponent] {
                documents.append(
                    DocumentSession(
                        documentID: existing.documentID,
                        pdfBookmark: pdfBookmark,
                        annotationStoreURL: existing.annotationStoreURL,
                        pdfVersion: existing.pdfVersion,
                        annotationVersion: existing.annotationVersion,
                        fileName: url.lastPathComponent
                    )
                )
            } else {
                let documentID = UUID()
                let annotationURL = await annotationStore.url(for: documentID)
                documents.append(
                    DocumentSession(
                        documentID: documentID,
                        pdfBookmark: pdfBookmark,
                        annotationStoreURL: annotationURL,
                        pdfVersion: 1,
                        annotationVersion: 0,
                        fileName: url.lastPathComponent
                    )
                )
            }
        }

        let selectedDocumentID = documents.first?.documentID
        return HostedLibrarySession(
            directoryBookmark: bookmark,
            documents: documents,
            selectedDocumentID: selectedDocumentID
        )
    }

    private func resolveDirectoryURL(from bookmarkData: Data) throws -> URL {
        var stale = false

        if let url = try? URL(
            resolvingBookmarkData: bookmarkData,
            options: [.withSecurityScope],
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        ) {
            if url.startAccessingSecurityScopedResource() || FileManager.default.isReadableFile(atPath: url.path) {
                return url
            }
        }

        stale = false
        let fallbackURL = try URL(
            resolvingBookmarkData: bookmarkData,
            options: [],
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        )
        guard FileManager.default.isReadableFile(atPath: fallbackURL.path) else {
            throw NSError(
                domain: "PDFMirror",
                code: 22,
                userInfo: [NSLocalizedDescriptionKey: "Unable to access the selected folder."]
            )
        }
        return fallbackURL
    }

    private func resolvePDFURL(from bookmarkData: Data) throws -> URL {
        var stale = false

        if let url = try? URL(
            resolvingBookmarkData: bookmarkData,
            options: [.withSecurityScope],
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        ) {
            if url.startAccessingSecurityScopedResource() || FileManager.default.isReadableFile(atPath: url.path) {
                return url
            }
        }

        stale = false
        let fallbackURL = try URL(
            resolvingBookmarkData: bookmarkData,
            options: [],
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        )
        guard FileManager.default.isReadableFile(atPath: fallbackURL.path) else {
            throw NSError(
                domain: "PDFMirror",
                code: 23,
                userInfo: [NSLocalizedDescriptionKey: "Unable to access the selected PDF."]
            )
        }
        return fallbackURL
    }

    private func switchToDocument(id documentID: UUID, persist: Bool = true) async throws {
        guard var library else { return }
        guard let selectedSession = library.documents.first(where: { $0.documentID == documentID }) else { return }

        let url = try resolvePDFURL(from: selectedSession.pdfBookmark)
        let loadedPDFData = try Data(contentsOf: url)
        let loadedAnnotationLayer = await annotationStore.load(documentID: selectedSession.documentID)

        library.selectedDocumentID = documentID
        self.library = library
        currentDocumentID = documentID
        monitoredURL = url
        selectedFileName = selectedSession.fileName
        pdfData = loadedPDFData
        annotationLayer = loadedAnnotationLayer
        fileError = nil
        setUpMonitor(for: url)
        syncService.updateCatalog(DocumentCatalogPayload(documents: catalogEntries(from: library.documents), selectedDocumentID: documentID))
        pushSnapshot()

        if persist {
            try await sessionStore.save(library)
        }
    }

    private func catalogEntries(from documents: [DocumentSession]) -> [DocumentCatalogEntry] {
        documents
            .sorted { $0.fileName.localizedCaseInsensitiveCompare($1.fileName) == .orderedAscending }
            .map { DocumentCatalogEntry(documentID: $0.documentID, fileName: $0.fileName) }
    }

    private func setUpMonitor(for url: URL) {
        fileMonitor?.stop()
        fileMonitor = FileChangeMonitor(url: url) { [weak self] in
            Task { @MainActor in
                await self?.refreshSourceFile()
            }
        }
        fileMonitor?.start()
    }

    private func refreshSourceFile() async {
        guard var library, let currentDocumentID, let monitoredURL else { return }
        guard let index = library.documents.firstIndex(where: { $0.documentID == currentDocumentID }) else { return }

        do {
            let refreshedData = try Data(contentsOf: monitoredURL)
            pdfData = refreshedData
            library.documents[index].pdfVersion += 1
            self.library = library
            try await sessionStore.save(library)
            syncService.updateCatalog(DocumentCatalogPayload(documents: catalogEntries(from: library.documents), selectedDocumentID: currentDocumentID))
            pushSnapshot()
        } catch {
            fileError = error.localizedDescription
        }
    }

    private func apply(annotationUpload payload: AnnotationUploadPayload) async {
        guard var library else { return }
        guard let index = library.documents.firstIndex(where: { $0.documentID == payload.documentID }) else { return }

        do {
            _ = try await annotationStore.save(payload.annotationLayer)
            library.documents[index].annotationVersion += 1
            self.library = library
            try await sessionStore.save(library)

            if payload.documentID == currentDocumentID {
                annotationLayer = payload.annotationLayer
                let committed = AnnotationCommittedPayload(
                    documentID: payload.documentID,
                    annotationLayer: payload.annotationLayer,
                    annotationVersion: library.documents[index].annotationVersion
                )
                syncService.publishCommittedAnnotation(committed)
                pushSnapshot()
            }

            syncService.updateCatalog(DocumentCatalogPayload(documents: catalogEntries(from: library.documents), selectedDocumentID: library.selectedDocumentID))
        } catch {
            fileError = error.localizedDescription
        }
    }

    private func pushSnapshot() {
        guard
            let library,
            let currentDocumentID,
            let currentSession = library.documents.first(where: { $0.documentID == currentDocumentID }),
            let pdfData
        else {
            syncService.updateSnapshot(nil)
            return
        }

        let snapshot = DocumentSnapshotPayload(
            documentID: currentSession.documentID,
            fileName: currentSession.fileName,
            pdfData: pdfData,
            annotationLayer: annotationLayer,
            pdfVersion: currentSession.pdfVersion,
            annotationVersion: currentSession.annotationVersion
        )
        syncService.updateSnapshot(snapshot)
    }

    private func isEquivalentLibraryStructure(_ lhs: HostedLibrarySession, to rhs: HostedLibrarySession) -> Bool {
        guard lhs.selectedDocumentID == rhs.selectedDocumentID else { return false }
        guard lhs.documents.count == rhs.documents.count else { return false }

        return zip(lhs.documents, rhs.documents).allSatisfy { left, right in
            left.documentID == right.documentID &&
            left.fileName == right.fileName &&
            left.pdfVersion == right.pdfVersion &&
            left.annotationVersion == right.annotationVersion
        }
    }

    private var exportFileName: String {
        let baseName: String
        if selectedFileName == "No PDF selected" {
            baseName = "Annotated"
        } else {
            baseName = URL(fileURLWithPath: selectedFileName).deletingPathExtension().lastPathComponent
        }
        return "\(baseName)-annotated.pdf"
    }
}
