import Combine
import Foundation
import PDFKit
import PDFMirrorShared

#if canImport(UIKit)
import UIKit
#endif

@MainActor
final class IPadClientViewModel: ObservableObject {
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

    let syncService: ClientSyncService
    let overlayController = AnnotationOverlayController()

    private let identityStore = DeviceIdentityStore(namespace: "PDFMirrorPad")
    private let shouldAutoConnect = ProcessInfo.processInfo.environment["PDFMIRROR_AUTO_CONNECT"] == "1"
    private let shouldAutoConfirmPairing = ProcessInfo.processInfo.environment["PDFMIRROR_AUTO_CONFIRM_PAIRING"] == "1"
    private var cancellables: Set<AnyCancellable> = []
    private var currentSnapshot: DocumentSnapshotPayload?
    private var savedLayer: AnnotationLayer?
    private var attemptedAutoConnectHostID: String?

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
        syncService.startBrowsing()
    }

    func connect(to host: DiscoveredHost) {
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

        let mergedLayer = AnnotationLayer(
            documentID: snapshot.documentID,
            strokes: (savedLayer?.strokes ?? []) + inkLayer.strokes,
            updatedAt: .now,
            authorDeviceID: identityStore.deviceID
        )

        let payload = AnnotationUploadPayload(
            documentID: snapshot.documentID,
            annotationLayer: mergedLayer,
            baseAnnotationVersion: snapshot.annotationVersion
        )
        isSaving = true
        syncService.sendAnnotationUpload(payload)
    }

    func disconnectFromHost() {
        syncService.disconnect()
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
        document = PDFAnnotationRenderer.makeDisplayDocument(pdfData: snapshot.pdfData, annotationLayer: snapshot.annotationLayer)
        overlayController.clearAll()
        hasUnsavedInk = false
        isSaving = false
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
        document = PDFAnnotationRenderer.makeDisplayDocument(pdfData: snapshot.pdfData, annotationLayer: committed.annotationLayer)
        overlayController.clearAll()
        hasUnsavedInk = false
        isSaving = false
    }

    private func autoConnectIfNeeded(with hosts: [DiscoveredHost]) {
        guard shouldAutoConnect, document == nil, pairingCode == nil else { return }
        guard attemptedAutoConnectHostID == nil else { return }
        guard hosts.count == 1, let host = hosts.first else { return }
        attemptedAutoConnectHostID = host.id
        connect(to: host)
    }

    private func autoConfirmPairingIfNeeded(code: String?) {
        guard shouldAutoConfirmPairing, code != nil else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.confirmPairing()
        }
    }
}
