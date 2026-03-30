import Combine
import Foundation
import PDFKit
import PDFMirrorShared

#if canImport(UIKit)
import UIKit
#endif

@MainActor
final class IPadClientViewModel: ObservableObject {
    enum InkColorOption: String, CaseIterable, Identifiable {
        case red
        case blue
        case black
        case green

        var id: String { rawValue }

        var uiColor: UIColor {
            switch self {
            case .red:
                return .systemRed
            case .blue:
                return .systemBlue
            case .black:
                return .label
            case .green:
                return .systemGreen
            }
        }
    }

    enum InkWidthOption: CGFloat, CaseIterable, Identifiable {
        case fine = 3
        case medium = 5
        case bold = 8

        var id: CGFloat { rawValue }

        var title: String {
            switch self {
            case .fine:
                return "Fine"
            case .medium:
                return "Medium"
            case .bold:
                return "Bold"
            }
        }
    }

    @Published var document: PDFDocument?
    @Published var availableHosts: [DiscoveredHost] = []
    @Published var availableDocuments: [DocumentCatalogEntry] = []
    @Published var selectedDocumentID: UUID?
    @Published var pairingCode: String?
    @Published var pairingSubmitted = false
    @Published var fileName = "Waiting for Mac"
    @Published var lastError: String?
    @Published var hasUnsavedInk = false
    @Published var isSaving = false
    @Published var appTitle = "PDF Mirror"
    @Published var isDrawingModeEnabled = false
    @Published var selectedInkColor: InkColorOption = .red
    @Published var selectedInkWidth: InkWidthOption = .medium
    @Published var isEraserEnabled = false
    @Published var canUndoInk = false

    let syncService: ClientSyncService
    let overlayController = AnnotationOverlayController()

    private let identityStore = DeviceIdentityStore(namespace: "PDFMirrorPad")
    private let shouldAutoConnect = ProcessInfo.processInfo.environment["PDFMIRROR_AUTO_CONNECT"] == "1"
    private let shouldAutoConfirmPairing = ProcessInfo.processInfo.environment["PDFMIRROR_AUTO_CONFIRM_PAIRING"] == "1"
    private var cancellables: Set<AnyCancellable> = []
    private var currentSnapshot: DocumentSnapshotPayload?
    private var savedLayer: AnnotationLayer?
    private var attemptedAutoConnectHostID: String?
    private var currentHostName: String?
    private var reconnectableHostName: String?
    private var shouldResumeConnection = false

    init() {
        let deviceName = UIDevice.current.name
        let platformName = UIDevice.current.userInterfaceIdiom == .phone ? "iPhoneOS" : "iPadOS"
        syncService = ClientSyncService(deviceName: deviceName, platformName: platformName, trustStore: identityStore)
        wireSync()
        overlayController.onCanvasDirtyChange = { [weak self] isDirty in
            Task { @MainActor in
                self?.hasUnsavedInk = isDirty
            }
        }
        overlayController.onUndoAvailabilityChange = { [weak self] canUndo in
            Task { @MainActor in
                self?.canUndoInk = canUndo
            }
        }
        overlayController.setInkInteractionEnabled(isDrawingModeEnabled)
        overlayController.setInkColor(selectedInkColor.uiColor)
        overlayController.setInkWidth(selectedInkWidth.rawValue)
        syncService.startBrowsing()
    }

    func connect(to host: DiscoveredHost) {
        currentHostName = host.name
        shouldResumeConnection = false
        lastError = nil
        syncService.connect(to: host)
    }

    func confirmPairing() {
        pairingSubmitted = true
        syncService.confirmPairing()
    }

    func showDocument(_ documentID: UUID) {
        guard documentID != selectedDocumentID else { return }
        syncService.requestDocumentSelection(DocumentSelectionPayload(documentID: documentID))
    }

    var selectedDocumentIndex: Int? {
        guard let selectedDocumentID else { return nil }
        return availableDocuments.firstIndex(where: { $0.documentID == selectedDocumentID })
    }

    var canShowPreviousDocument: Bool {
        guard let selectedDocumentIndex else { return false }
        return selectedDocumentIndex > 0
    }

    var canShowNextDocument: Bool {
        guard let selectedDocumentIndex else { return false }
        return selectedDocumentIndex < availableDocuments.count - 1
    }

    func showPreviousDocument() {
        guard let selectedDocumentIndex, selectedDocumentIndex > 0 else { return }
        showDocument(availableDocuments[selectedDocumentIndex - 1].documentID)
    }

    func showNextDocument() {
        guard let selectedDocumentIndex, selectedDocumentIndex < availableDocuments.count - 1 else { return }
        showDocument(availableDocuments[selectedDocumentIndex + 1].documentID)
    }

    func saveInk() {
        guard
            let snapshot = currentSnapshot,
            let inkLayer = overlayController.exportLayer(documentID: snapshot.documentID, authorDeviceID: identityStore.deviceID)
        else { return }

        let payload = AnnotationUploadPayload(
            documentID: snapshot.documentID,
            annotationLayer: inkLayer,
            baseAnnotationVersion: snapshot.annotationVersion
        )
        isSaving = true
        syncService.sendAnnotationUpload(payload)
    }

    func selectInkColor(_ color: InkColorOption) {
        selectedInkColor = color
        isEraserEnabled = false
        overlayController.setInkColor(color.uiColor)
    }

    func selectInkWidth(_ width: InkWidthOption) {
        selectedInkWidth = width
        isEraserEnabled = false
        overlayController.setInkWidth(width.rawValue)
    }

    func toggleEraser() {
        isEraserEnabled.toggle()
        overlayController.setEraserEnabled(isEraserEnabled)
    }

    func undoInk() {
        overlayController.undoLastStroke()
    }

    func clearCurrentPageInk() {
        overlayController.clearCurrentPage()
    }

    func clearAllInk() {
        overlayController.clearAll()
    }

    func toggleDrawingMode() {
        setDrawingModeEnabled(!isDrawingModeEnabled)
    }

    func disconnectFromHost(clearDocument: Bool = true, preserveReconnectTarget: Bool = false) {
        if !preserveReconnectTarget {
            reconnectableHostName = nil
        }
        shouldResumeConnection = false
        syncService.disconnect()
        attemptedAutoConnectHostID = nil
        currentHostName = nil
        setDrawingModeEnabled(false)
        if clearDocument {
            clearLoadedDocumentState()
        }
    }

    func resumeAutoConnectIfNeeded() {
        guard reconnectableHostName != nil || shouldAutoConnect else { return }
        shouldResumeConnection = reconnectableHostName != nil
        attemptedAutoConnectHostID = nil
        autoConnectIfNeeded(with: availableHosts)
    }

    private func wireSync() {
        syncService.$discoveredHosts
            .receive(on: DispatchQueue.main)
            .sink { [weak self] hosts in
                guard let self else { return }
                self.availableHosts = hosts
                self.autoConnectIfNeeded(with: hosts)
            }
            .store(in: &cancellables)

        syncService.$pairingCode
            .receive(on: DispatchQueue.main)
            .sink { [weak self] code in
                guard let self else { return }
                self.pairingCode = code
                if code != nil {
                    self.pairingSubmitted = false
                }
                self.autoConfirmPairingIfNeeded(code: code)
            }
            .store(in: &cancellables)

        syncService.$connectedHost
            .receive(on: DispatchQueue.main)
            .sink { [weak self] host in
                guard let self else { return }
                if host != nil {
                    self.pairingSubmitted = false
                    self.currentHostName = host?.name
                }
            }
            .store(in: &cancellables)

        syncService.$latestSnapshot
            .compactMap { $0 }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] snapshot in
                self?.apply(snapshot: snapshot)
            }
            .store(in: &cancellables)

        syncService.$latestCatalog
            .compactMap { $0 }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] catalog in
                self?.apply(catalog: catalog)
            }
            .store(in: &cancellables)

        syncService.$latestCommittedAnnotation
            .compactMap { $0 }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] committed in
                self?.apply(committed: committed)
            }
            .store(in: &cancellables)

        syncService.$lastError
            .receive(on: DispatchQueue.main)
            .sink { [weak self] error in
                self?.lastError = error
                if error != nil {
                    self?.pairingSubmitted = false
                }
            }
            .store(in: &cancellables)
    }

    private func apply(snapshot: DocumentSnapshotPayload) {
        currentSnapshot = snapshot
        savedLayer = snapshot.annotationLayer
        selectedDocumentID = snapshot.documentID
        fileName = snapshot.fileName
        document = PDFDocument(data: snapshot.pdfData)
        reconnectableHostName = currentHostName
        overlayController.loadPersistedLayer(snapshot.annotationLayer, documentID: snapshot.documentID)
        setDrawingModeEnabled(false)
        hasUnsavedInk = false
        isSaving = false
        canUndoInk = false
        pairingCode = nil
        pairingSubmitted = false
    }

    private func apply(catalog: DocumentCatalogPayload) {
        availableDocuments = catalog.documents
        selectedDocumentID = catalog.selectedDocumentID
    }

    private func apply(committed: AnnotationCommittedPayload) {
        guard var snapshot = currentSnapshot, snapshot.documentID == committed.documentID else { return }
        snapshot.annotationLayer = committed.annotationLayer
        snapshot.annotationVersion = committed.annotationVersion
        currentSnapshot = snapshot
        savedLayer = committed.annotationLayer
        document = PDFDocument(data: snapshot.pdfData)
        overlayController.loadPersistedLayer(committed.annotationLayer, documentID: committed.documentID)
        setDrawingModeEnabled(false)
        hasUnsavedInk = false
        isSaving = false
        canUndoInk = false
    }

    private func setDrawingModeEnabled(_ isEnabled: Bool) {
        isDrawingModeEnabled = isEnabled
        overlayController.setInkInteractionEnabled(isEnabled)
    }

    private func autoConnectIfNeeded(with hosts: [DiscoveredHost]) {
        guard shouldResumeConnection || shouldAutoConnect else { return }
        guard pairingCode == nil else { return }

        let reconnectableHost = reconnectableHostName.flatMap { reconnectableHostName in
            hosts.first { $0.name == reconnectableHostName }
        }
        let fallbackHost = shouldAutoConnect && hosts.count == 1 ? hosts.first : nil

        guard let host = reconnectableHost ?? fallbackHost else { return }
        guard attemptedAutoConnectHostID == nil else { return }
        attemptedAutoConnectHostID = host.id
        connect(to: host)
    }

    private func autoConfirmPairingIfNeeded(code: String?) {
        guard shouldAutoConfirmPairing, code != nil else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.confirmPairing()
        }
    }

    private func clearLoadedDocumentState() {
        currentSnapshot = nil
        savedLayer = nil
        document = nil
        availableDocuments = []
        selectedDocumentID = nil
        pairingCode = nil
        pairingSubmitted = false
        fileName = "Waiting for Mac"
        hasUnsavedInk = false
        isSaving = false
        canUndoInk = false
        lastError = nil
        overlayController.resetDocumentState()
    }
}
