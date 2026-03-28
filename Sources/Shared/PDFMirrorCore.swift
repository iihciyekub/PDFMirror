import Combine
import Foundation
@preconcurrency import Network
import PDFKit

#if canImport(UIKit)
import UIKit
public typealias PlatformColor = UIColor
public typealias PlatformBezierPath = UIBezierPath
#elseif canImport(AppKit)
import AppKit
public typealias PlatformColor = NSColor
public typealias PlatformBezierPath = NSBezierPath
#endif

public enum AppConstants {
    public static let serviceType = "_pdfmirror._tcp"
    public static let protocolVersion = 1
}

public enum ConnectionState: String, Codable, Sendable {
    case unpaired
    case pairedDisconnected
    case pairing
    case connectedViewing
    case unsavedAnnotations
    case fileUnavailable
}

public struct CodableColor: Codable, Hashable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double
    public var alpha: Double

    public init(red: Double, green: Double, blue: Double, alpha: Double) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    public init(platformColor: PlatformColor) {
#if canImport(UIKit)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        platformColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
#else
        let converted = platformColor.usingColorSpace(.deviceRGB) ?? .black
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        converted.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
#endif
        self.init(red: red, green: green, blue: blue, alpha: alpha)
    }

    public var platformColor: PlatformColor {
        PlatformColor(
            red: CGFloat(red),
            green: CGFloat(green),
            blue: CGFloat(blue),
            alpha: CGFloat(alpha)
        )
    }
}

public struct InkPoint: Codable, Hashable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public var cgPoint: CGPoint {
        CGPoint(x: x, y: y)
    }
}

public struct InkStroke: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var pageIndex: Int
    public var points: [InkPoint]
    public var color: CodableColor
    public var width: Double
    public var toolType: String

    public init(
        id: UUID = UUID(),
        pageIndex: Int,
        points: [InkPoint],
        color: CodableColor,
        width: Double,
        toolType: String
    ) {
        self.id = id
        self.pageIndex = pageIndex
        self.points = points
        self.color = color
        self.width = width
        self.toolType = toolType
    }
}

public struct AnnotationLayer: Codable, Hashable, Sendable {
    public var documentID: UUID
    public var strokes: [InkStroke]
    public var updatedAt: Date
    public var authorDeviceID: UUID

    public init(
        documentID: UUID,
        strokes: [InkStroke],
        updatedAt: Date = .now,
        authorDeviceID: UUID
    ) {
        self.documentID = documentID
        self.strokes = strokes
        self.updatedAt = updatedAt
        self.authorDeviceID = authorDeviceID
    }
}

public struct DocumentSession: Codable, Hashable, Sendable {
    public var documentID: UUID
    public var pdfBookmark: Data
    public var annotationStoreURL: URL
    public var pdfVersion: Int
    public var annotationVersion: Int
    public var fileName: String

    public init(
        documentID: UUID,
        pdfBookmark: Data,
        annotationStoreURL: URL,
        pdfVersion: Int,
        annotationVersion: Int,
        fileName: String
    ) {
        self.documentID = documentID
        self.pdfBookmark = pdfBookmark
        self.annotationStoreURL = annotationStoreURL
        self.pdfVersion = pdfVersion
        self.annotationVersion = annotationVersion
        self.fileName = fileName
    }
}

public struct HostedLibrarySession: Codable, Hashable, Sendable {
    public var directoryBookmark: Data
    public var documents: [DocumentSession]
    public var selectedDocumentID: UUID?

    public init(directoryBookmark: Data, documents: [DocumentSession], selectedDocumentID: UUID?) {
        self.directoryBookmark = directoryBookmark
        self.documents = documents
        self.selectedDocumentID = selectedDocumentID
    }
}

public struct DocumentCatalogEntry: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID { documentID }
    public var documentID: UUID
    public var fileName: String

    public init(documentID: UUID, fileName: String) {
        self.documentID = documentID
        self.fileName = fileName
    }
}

public struct PeerDevice: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var platform: String
    public var trustState: String

    public init(id: UUID, name: String, platform: String, trustState: String) {
        self.id = id
        self.name = name
        self.platform = platform
        self.trustState = trustState
    }
}

public enum SyncMessageType: String, Codable, Sendable {
    case hello
    case pairingCode
    case pairingResponse
    case pairingAccepted
    case documentCatalog
    case documentSnapshot
    case documentSelection
    case annotationUpload
    case annotationCommitted
    case error
}

public struct SyncEnvelope: Codable, Sendable {
    public var sessionID: UUID
    public var documentID: UUID?
    public var version: Int
    public var messageType: SyncMessageType
    public var payload: Data

    public init(
        sessionID: UUID = UUID(),
        documentID: UUID?,
        version: Int = AppConstants.protocolVersion,
        messageType: SyncMessageType,
        payload: Data
    ) {
        self.sessionID = sessionID
        self.documentID = documentID
        self.version = version
        self.messageType = messageType
        self.payload = payload
    }
}

public struct PeerIntroPayload: Codable, Sendable {
    public var device: PeerDevice

    public init(device: PeerDevice) {
        self.device = device
    }
}

public struct PairingCodePayload: Codable, Sendable {
    public var deviceID: UUID
    public var code: String

    public init(deviceID: UUID, code: String) {
        self.deviceID = deviceID
        self.code = code
    }
}

public struct PairingAcceptedPayload: Codable, Sendable {
    public var hostDevice: PeerDevice

    public init(hostDevice: PeerDevice) {
        self.hostDevice = hostDevice
    }
}

public struct DocumentSnapshotPayload: Codable, Sendable {
    public var documentID: UUID
    public var fileName: String
    public var pdfData: Data
    public var annotationLayer: AnnotationLayer?
    public var pdfVersion: Int
    public var annotationVersion: Int

    public init(
        documentID: UUID,
        fileName: String,
        pdfData: Data,
        annotationLayer: AnnotationLayer?,
        pdfVersion: Int,
        annotationVersion: Int
    ) {
        self.documentID = documentID
        self.fileName = fileName
        self.pdfData = pdfData
        self.annotationLayer = annotationLayer
        self.pdfVersion = pdfVersion
        self.annotationVersion = annotationVersion
    }
}

public struct DocumentCatalogPayload: Codable, Sendable {
    public var documents: [DocumentCatalogEntry]
    public var selectedDocumentID: UUID?

    public init(documents: [DocumentCatalogEntry], selectedDocumentID: UUID?) {
        self.documents = documents
        self.selectedDocumentID = selectedDocumentID
    }
}

public struct DocumentSelectionPayload: Codable, Sendable {
    public var documentID: UUID

    public init(documentID: UUID) {
        self.documentID = documentID
    }
}

public struct AnnotationUploadPayload: Codable, Sendable {
    public var documentID: UUID
    public var annotationLayer: AnnotationLayer
    public var baseAnnotationVersion: Int

    public init(documentID: UUID, annotationLayer: AnnotationLayer, baseAnnotationVersion: Int) {
        self.documentID = documentID
        self.annotationLayer = annotationLayer
        self.baseAnnotationVersion = baseAnnotationVersion
    }
}

public struct AnnotationCommittedPayload: Codable, Sendable {
    public var documentID: UUID
    public var annotationLayer: AnnotationLayer
    public var annotationVersion: Int

    public init(documentID: UUID, annotationLayer: AnnotationLayer, annotationVersion: Int) {
        self.documentID = documentID
        self.annotationLayer = annotationLayer
        self.annotationVersion = annotationVersion
    }
}

public struct ErrorPayload: Codable, Sendable {
    public var message: String

    public init(message: String) {
        self.message = message
    }
}

public enum MessageCodec {
    public static func encode<T: Encodable>(
        _ payload: T,
        as messageType: SyncMessageType,
        documentID: UUID? = nil
    ) throws -> Data {
        let encodedPayload = try JSONEncoder.default.encode(payload)
        let envelope = SyncEnvelope(documentID: documentID, messageType: messageType, payload: encodedPayload)
        return try JSONEncoder.default.encode(envelope)
    }

    public static func decodeEnvelope(from data: Data) throws -> SyncEnvelope {
        try JSONDecoder.default.decode(SyncEnvelope.self, from: data)
    }

    public static func decodePayload<T: Decodable>(_ type: T.Type, from envelope: SyncEnvelope) throws -> T {
        try JSONDecoder.default.decode(type, from: envelope.payload)
    }
}

public actor AnnotationStore {
    private let fileManager = FileManager.default
    private let baseDirectory: URL

    public init(appName: String = "PDFMirror") {
        let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        baseDirectory = support.appendingPathComponent(appName, isDirectory: true)
            .appendingPathComponent("AnnotationLayers", isDirectory: true)
        try? fileManager.createDirectory(at: baseDirectory, withIntermediateDirectories: true)
    }

    public func url(for documentID: UUID) -> URL {
        baseDirectory.appendingPathComponent("\(documentID.uuidString).json")
    }

    public func load(documentID: UUID) -> AnnotationLayer? {
        let url = url(for: documentID)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder.default.decode(AnnotationLayer.self, from: data)
    }

    public func save(_ layer: AnnotationLayer) throws -> URL {
        let url = url(for: layer.documentID)
        let data = try JSONEncoder.default.encode(layer)
        try data.write(to: url, options: [.atomic])
        return url
    }
}

public actor HostSessionStore {
    private let fileManager = FileManager.default
    private let sessionURL: URL

    public init(appName: String = "PDFMirror") {
        let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let directory = support.appendingPathComponent(appName, isDirectory: true)
        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        sessionURL = directory.appendingPathComponent("CurrentSession.json")
    }

    public func load() -> HostedLibrarySession? {
        guard let data = try? Data(contentsOf: sessionURL) else { return nil }
        if let session = try? JSONDecoder.default.decode(HostedLibrarySession.self, from: data) {
            return session
        }
        guard let legacySession = try? JSONDecoder.default.decode(DocumentSession.self, from: data) else {
            return nil
        }
        var stale = false
        let sourceURL = try? URL(
            resolvingBookmarkData: legacySession.pdfBookmark,
            options: [],
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        )
        let bookmark = (try? sourceURL?.deletingLastPathComponent().bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)) ?? Data()
        return HostedLibrarySession(
            directoryBookmark: bookmark,
            documents: [legacySession],
            selectedDocumentID: legacySession.documentID
        )
    }

    public func save(_ session: HostedLibrarySession) throws {
        let data = try JSONEncoder.default.encode(session)
        try data.write(to: sessionURL, options: [.atomic])
    }

    public func clear() throws {
        guard fileManager.fileExists(atPath: sessionURL.path) else { return }
        try fileManager.removeItem(at: sessionURL)
    }
}

public final class DeviceIdentityStore {
    private let defaults: UserDefaults
    private let deviceKey: String
    private let trustedPeersKey: String

    public init(namespace: String, defaults: UserDefaults = .standard) {
        self.defaults = defaults
        deviceKey = "\(namespace).deviceID"
        trustedPeersKey = "\(namespace).trustedPeers"
    }

    public var deviceID: UUID {
        if let raw = defaults.string(forKey: deviceKey), let uuid = UUID(uuidString: raw) {
            return uuid
        }
        let uuid = UUID()
        defaults.set(uuid.uuidString, forKey: deviceKey)
        return uuid
    }

    public func trustedPeerIDs() -> Set<UUID> {
        let values = defaults.stringArray(forKey: trustedPeersKey) ?? []
        return Set(values.compactMap(UUID.init(uuidString:)))
    }

    public func isTrusted(_ peerID: UUID) -> Bool {
        trustedPeerIDs().contains(peerID)
    }

    public func trust(_ peerID: UUID) {
        var ids = trustedPeerIDs()
        ids.insert(peerID)
        defaults.set(ids.map(\.uuidString), forKey: trustedPeersKey)
    }

    public func untrust(_ peerID: UUID) {
        var ids = trustedPeerIDs()
        ids.remove(peerID)
        defaults.set(ids.map(\.uuidString), forKey: trustedPeersKey)
    }
}

public enum PDFAnnotationRenderer {
    public static func makeDisplayDocument(pdfData: Data, annotationLayer: AnnotationLayer?) -> PDFDocument? {
        guard let document = PDFDocument(data: pdfData) else { return nil }
        apply(annotationLayer: annotationLayer, to: document)
        return document
    }

    public static func apply(annotationLayer: AnnotationLayer?, to document: PDFDocument) {
        guard let annotationLayer else { return }
        for stroke in annotationLayer.strokes {
            guard let page = document.page(at: stroke.pageIndex), stroke.points.count > 1 else { continue }
            let bounds = page.bounds(for: .mediaBox)
            let annotation = PDFAnnotation(bounds: bounds, forType: .ink, withProperties: nil)
            annotation.color = stroke.color.platformColor
            let border = PDFBorder()
            border.lineWidth = CGFloat(stroke.width)
            annotation.border = border

            let path = PlatformBezierPath()
            path.pdfmirror_move(to: stroke.points[0].cgPoint)
            for point in stroke.points.dropFirst() {
                path.pdfmirror_addLine(to: point.cgPoint)
            }
            annotation.add(path)
            page.addAnnotation(annotation)
        }
    }
}

public final class ConnectionChannel: @unchecked Sendable {
    public typealias DataHandler = @Sendable (Data) -> Void
    public typealias StateHandler = @Sendable (NWConnection.State) -> Void

    private let connection: NWConnection
    private let queue: DispatchQueue
    private var receiveHandler: DataHandler?
    private var stateHandler: StateHandler?

    public init(connection: NWConnection, queueLabel: String) {
        self.connection = connection
        queue = DispatchQueue(label: queueLabel)
    }

    public func start(
        receiveHandler: @escaping DataHandler,
        stateHandler: @escaping StateHandler
    ) {
        self.receiveHandler = receiveHandler
        self.stateHandler = stateHandler
        connection.stateUpdateHandler = { [weak self] state in
            stateHandler(state)
            if case .ready = state {
                self?.receiveHeader()
            }
        }
        connection.start(queue: queue)
    }

    public func send(_ data: Data, completion: (@Sendable (NWError?) -> Void)? = nil) {
        var length = UInt32(data.count).bigEndian
        let header = Data(bytes: &length, count: MemoryLayout<UInt32>.size)
        connection.send(content: header + data, completion: .contentProcessed { error in
            completion?(error)
        })
    }

    public func cancel() {
        connection.cancel()
    }

    private func receiveHeader() {
        connection.receive(minimumIncompleteLength: 4, maximumLength: 4) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if isComplete || error != nil {
                return
            }
            guard let data, data.count == 4 else {
                self.receiveHeader()
                return
            }
            let length = data.withUnsafeBytes { $0.load(as: UInt32.self).bigEndian }
            self.receiveBody(length: Int(length))
        }
    }

    private func receiveBody(length: Int) {
        connection.receive(minimumIncompleteLength: length, maximumLength: length) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data {
                self.receiveHandler?(data)
            }
            if !isComplete, error == nil {
                self.receiveHeader()
            }
        }
    }
}

public struct PendingPairing: Identifiable, Sendable {
    public let id = UUID()
    public let peer: PeerDevice
    public let code: String
    public var peerConfirmed: Bool

    public init(peer: PeerDevice, code: String, peerConfirmed: Bool = false) {
        self.peer = peer
        self.code = code
        self.peerConfirmed = peerConfirmed
    }
}

private struct HostedClient {
    var connectionID: UUID
    var channel: ConnectionChannel
    var peer: PeerDevice?
    var pairing: PendingPairing?
}

public final class HostSyncService: ObservableObject, @unchecked Sendable {
    @Published public private(set) var connectionState: ConnectionState = .unpaired
    @Published public private(set) var pendingPairings: [PendingPairing] = []
    @Published public private(set) var connectedPeers: [PeerDevice] = []
    @Published public private(set) var currentCatalog: DocumentCatalogPayload?
    @Published public private(set) var lastError: String?

    public var onAnnotationUpload: (@Sendable (AnnotationUploadPayload) async -> Void)?
    public var onDocumentSelection: (@Sendable (DocumentSelectionPayload) async -> Void)?

    private let device: PeerDevice
    private let trustStore: DeviceIdentityStore
    private var listener: NWListener?
    private var clients: [UUID: HostedClient] = [:]
    private var currentCatalogPayload: DocumentCatalogPayload?
    private var currentSnapshot: DocumentSnapshotPayload?
    private let serviceName: String

    public var pendingPairing: PendingPairing? { pendingPairings.first }
    public var connectedPeer: PeerDevice? { connectedPeers.first }

    public init(deviceName: String, trustStore: DeviceIdentityStore) {
        device = PeerDevice(
            id: trustStore.deviceID,
            name: deviceName,
            platform: "macOS",
            trustState: "host"
        )
        serviceName = deviceName
        self.trustStore = trustStore
    }

    public func start() {
        guard listener == nil else { return }
        do {
            let listener = try NWListener(using: .tcp)
            listener.service = NWListener.Service(name: serviceName, type: AppConstants.serviceType)
            listener.newConnectionHandler = { [weak self] connection in
                self?.handle(connection: connection)
            }
            listener.start(queue: .global(qos: .userInitiated))
            self.listener = listener
            connectionState = .pairedDisconnected
        } catch {
            lastError = error.localizedDescription
        }
    }

    public func stop() {
        listener?.cancel()
        for client in clients.values {
            client.channel.cancel()
        }
        listener = nil
        clients.removeAll()
        pendingPairings = []
        connectedPeers = []
        connectionState = .unpaired
    }

    public func updateSnapshot(_ snapshot: DocumentSnapshotPayload?) {
        currentSnapshot = snapshot
        guard snapshot != nil else { return }
        Task { await sendSnapshotIfPossible() }
    }

    public func updateCatalog(_ catalog: DocumentCatalogPayload?) {
        currentCatalog = catalog
        currentCatalogPayload = catalog
        guard catalog != nil else { return }
        Task { await sendCatalogIfPossible() }
    }

    @MainActor
    public func acceptPendingPairing(id: PendingPairing.ID? = nil) {
        let pairingID = id ?? pendingPairings.first?.id
        guard let pairingID else { return }
        guard let clientEntry = clients.first(where: { $0.value.pairing?.id == pairingID }) else { return }
        var client = clientEntry.value
        guard let pendingPairing = client.pairing else { return }

        trustStore.trust(pendingPairing.peer.id)
        client.peer = PeerDevice(
            id: pendingPairing.peer.id,
            name: pendingPairing.peer.name,
            platform: pendingPairing.peer.platform,
            trustState: "trusted"
        )
        client.pairing = nil
        clients[clientEntry.key] = client
        refreshPublishedPeersAndPairings()
        do {
            let payload = PairingAcceptedPayload(hostDevice: device)
            try send(payload, as: .pairingAccepted, documentID: nil, to: clientEntry.key)
            Task { await sendCatalogIfPossible(to: [clientEntry.key]) }
            Task { await sendSnapshotIfPossible(to: [clientEntry.key]) }
        } catch {
            lastError = error.localizedDescription
        }
    }

    @MainActor
    public func removeTrustedPeer(id peerID: UUID) {
        trustStore.untrust(peerID)

        let matchingConnectionIDs = clients
            .filter { $0.value.peer?.id == peerID }
            .map(\.key)

        for connectionID in matchingConnectionIDs {
            removeClient(connectionID)
        }

        refreshPublishedPeersAndPairings()
    }

    public func publishCommittedAnnotation(_ payload: AnnotationCommittedPayload) {
        do {
            try broadcast(payload, as: .annotationCommitted, documentID: payload.documentID)
        } catch {
            lastError = error.localizedDescription
        }
    }

    @MainActor
    public func clearLastError() {
        lastError = nil
    }

    private func handle(connection: NWConnection) {
        let connectionID = UUID()
        let channel = ConnectionChannel(connection: connection, queueLabel: "com.iipro.pdfmirror.host.connection.\(connectionID.uuidString)")
        clients[connectionID] = HostedClient(connectionID: connectionID, channel: channel, peer: nil, pairing: nil)
        channel.start(
            receiveHandler: { [weak self] data in
                Task { @MainActor in
                    self?.handleReceivedData(data, from: connectionID)
                }
            },
            stateHandler: { [weak self] state in
                Task { @MainActor in
                    self?.handleConnectionState(state, for: connectionID)
                }
            }
        )
    }

    @MainActor
    private func handleConnectionState(_ state: NWConnection.State, for connectionID: UUID) {
        switch state {
        case .ready:
            lastError = nil
            recalculateConnectionState()
        case .failed(let error):
            lastError = error.localizedDescription
            removeClient(connectionID)
        case .cancelled:
            removeClient(connectionID)
        default:
            break
        }
    }

    @MainActor
    private func handleReceivedData(_ data: Data, from connectionID: UUID) {
        do {
            let envelope = try MessageCodec.decodeEnvelope(from: data)
            switch envelope.messageType {
            case .hello:
                guard var client = clients[connectionID] else { return }
                let payload = try MessageCodec.decodePayload(PeerIntroPayload.self, from: envelope)
                disconnectDuplicateClients(for: payload.device.id, excluding: connectionID)
                client.peer = payload.device
                if trustStore.isTrusted(payload.device.id) {
                    client.pairing = nil
                    clients[connectionID] = client
                    refreshPublishedPeersAndPairings()
                    Task { await sendCatalogIfPossible(to: [connectionID]) }
                    Task { await sendSnapshotIfPossible(to: [connectionID]) }
                } else {
                    let code = Self.generatePairingCode()
                    client.pairing = PendingPairing(peer: payload.device, code: code)
                    clients[connectionID] = client
                    refreshPublishedPeersAndPairings()
                    try send(PairingCodePayload(deviceID: payload.device.id, code: code), as: .pairingCode, documentID: nil, to: connectionID)
                }
            case .pairingResponse:
                let payload = try MessageCodec.decodePayload(PairingCodePayload.self, from: envelope)
                guard let clientEntry = clients.first(where: {
                    $0.value.peer?.id == payload.deviceID && $0.value.pairing?.code == payload.code
                }) else {
                    throw NSError(domain: "PDFMirror", code: 2, userInfo: [NSLocalizedDescriptionKey: "Pairing code mismatch"])
                }
                var client = clientEntry.value
                guard var pendingPairing = client.pairing else {
                    throw NSError(domain: "PDFMirror", code: 3, userInfo: [NSLocalizedDescriptionKey: "Pairing state not found"])
                }
                pendingPairing.peerConfirmed = true
                client.pairing = pendingPairing
                clients[clientEntry.key] = client
                refreshPublishedPeersAndPairings()
            case .annotationUpload:
                let payload = try MessageCodec.decodePayload(AnnotationUploadPayload.self, from: envelope)
                Task {
                    await onAnnotationUpload?(payload)
                }
            case .documentSelection:
                let payload = try MessageCodec.decodePayload(DocumentSelectionPayload.self, from: envelope)
                Task {
                    await onDocumentSelection?(payload)
                }
            case .error:
                let payload = try MessageCodec.decodePayload(ErrorPayload.self, from: envelope)
                lastError = payload.message
            default:
                break
            }
        } catch {
            lastError = error.localizedDescription
        }
    }

    @MainActor
    private func removeClient(_ connectionID: UUID) {
        guard let client = clients.removeValue(forKey: connectionID) else { return }
        client.channel.cancel()
        refreshPublishedPeersAndPairings()
    }

    @MainActor
    private func disconnectDuplicateClients(for peerID: UUID, excluding connectionID: UUID) {
        let duplicates = clients
            .filter { $0.key != connectionID && $0.value.peer?.id == peerID }
            .map(\.key)
        for duplicateID in duplicates {
            removeClient(duplicateID)
        }
    }

    @MainActor
    private func refreshPublishedPeersAndPairings() {
        connectedPeers = clients.values.compactMap(\.peer).filter { trustStore.isTrusted($0.id) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        pendingPairings = clients.values.compactMap(\.pairing)
            .sorted { $0.peer.name.localizedCaseInsensitiveCompare($1.peer.name) == .orderedAscending }

        if !connectedPeers.isEmpty || !pendingPairings.isEmpty {
            lastError = nil
        }

        recalculateConnectionState()
    }

    @MainActor
    private func recalculateConnectionState() {
        if !connectedPeers.isEmpty {
            connectionState = .connectedViewing
        } else if !pendingPairings.isEmpty {
            connectionState = .pairing
        } else if listener != nil {
            connectionState = .pairedDisconnected
        } else {
            connectionState = .unpaired
        }
    }

    private func sendSnapshotIfPossible(to connectionIDs: [UUID]? = nil) async {
        guard let currentSnapshot else { return }
        let targetIDs = await MainActor.run { () -> [UUID] in
            if let connectionIDs {
                return connectionIDs
            }
            return Array(self.clients.keys)
        }

        for connectionID in targetIDs {
            do {
                let shouldSend = await MainActor.run { () -> Bool in
                    guard let peer = self.clients[connectionID]?.peer else { return false }
                    return self.trustStore.isTrusted(peer.id)
                }
                guard shouldSend else { continue }
                try await MainActor.run {
                    try self.send(currentSnapshot, as: .documentSnapshot, documentID: currentSnapshot.documentID, to: connectionID)
                }
            } catch {
                await MainActor.run {
                    self.lastError = error.localizedDescription
                }
            }
        }
    }

    private func sendCatalogIfPossible(to connectionIDs: [UUID]? = nil) async {
        guard let currentCatalogPayload else { return }
        let targetIDs = await MainActor.run { () -> [UUID] in
            if let connectionIDs {
                return connectionIDs
            }
            return Array(self.clients.keys)
        }

        for connectionID in targetIDs {
            do {
                let shouldSend = await MainActor.run { () -> Bool in
                    guard let peer = self.clients[connectionID]?.peer else { return false }
                    return self.trustStore.isTrusted(peer.id)
                }
                guard shouldSend else { continue }
                try await MainActor.run {
                    try self.send(currentCatalogPayload, as: .documentCatalog, documentID: currentCatalogPayload.selectedDocumentID, to: connectionID)
                }
            } catch {
                await MainActor.run {
                    self.lastError = error.localizedDescription
                }
            }
        }
    }

    private func send<T: Encodable>(_ payload: T, as messageType: SyncMessageType, documentID: UUID?, to connectionID: UUID) throws {
        let data = try MessageCodec.encode(payload, as: messageType, documentID: documentID)
        guard let channel = clients[connectionID]?.channel else {
            throw NSError(domain: "PDFMirror", code: 4, userInfo: [NSLocalizedDescriptionKey: "Client connection unavailable"])
        }
        channel.send(data)
    }

    private func broadcast<T: Encodable>(_ payload: T, as messageType: SyncMessageType, documentID: UUID?) throws {
        let data = try MessageCodec.encode(payload, as: messageType, documentID: documentID)
        for client in clients.values {
            guard let peer = client.peer, trustStore.isTrusted(peer.id) else { continue }
            client.channel.send(data)
        }
    }

    private static func generatePairingCode() -> String {
        String(format: "%06d", Int.random(in: 0...999_999))
    }
}

public struct DiscoveredHost: Identifiable, Hashable {
    public var id: String
    public var name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

public final class ClientSyncService: ObservableObject, @unchecked Sendable {
    @Published public private(set) var connectionState: ConnectionState = .unpaired
    @Published public private(set) var discoveredHosts: [DiscoveredHost] = []
    @Published public private(set) var pairingCode: String?
    @Published public private(set) var connectedHost: PeerDevice?
    @Published public private(set) var latestCatalog: DocumentCatalogPayload?
    @Published public private(set) var latestSnapshot: DocumentSnapshotPayload?
    @Published public private(set) var latestCommittedAnnotation: AnnotationCommittedPayload?
    @Published public private(set) var lastError: String?

    private let device: PeerDevice
    private let trustStore: DeviceIdentityStore
    private var browser: NWBrowser?
    private var channel: ConnectionChannel?
    private var endpointsByID: [String: NWEndpoint] = [:]

    public init(deviceName: String, platformName: String, trustStore: DeviceIdentityStore) {
        device = PeerDevice(
            id: trustStore.deviceID,
            name: deviceName,
            platform: platformName,
            trustState: "client"
        )
        self.trustStore = trustStore
    }

    public func startBrowsing() {
        guard browser == nil else { return }
        let parameters = NWParameters.tcp
        parameters.includePeerToPeer = true
        let browser = NWBrowser(for: .bonjour(type: AppConstants.serviceType, domain: nil), using: parameters)
        browser.stateUpdateHandler = { [weak self] state in
            if case .failed(let error) = state {
                Task { @MainActor in
                    self?.lastError = error.localizedDescription
                }
            }
        }
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            Task { @MainActor in
                self?.apply(results: Array(results))
            }
        }
        browser.start(queue: .global(qos: .userInitiated))
        self.browser = browser
        connectionState = .pairedDisconnected
    }

    public func connect(to host: DiscoveredHost) {
        guard let endpoint = endpointsByID[host.id] else { return }
        let connection = NWConnection(to: endpoint, using: .tcp)
        let channel = ConnectionChannel(connection: connection, queueLabel: "com.iipro.pdfmirror.client.connection")
        self.channel?.cancel()
        self.channel = channel
        channel.start(
            receiveHandler: { [weak self] data in
                Task { @MainActor in
                    self?.handleReceivedData(data)
                }
            },
            stateHandler: { [weak self] state in
                Task { @MainActor in
                    self?.handleConnectionState(state)
                }
            }
        )
    }

    @MainActor
    public func disconnect() {
        channel?.cancel()
        channel = nil
        pairingCode = nil
        connectedHost = nil
        connectionState = .pairedDisconnected
    }

    public func confirmPairing() {
        guard let pairingCode else { return }
        do {
            try send(PairingCodePayload(deviceID: device.id, code: pairingCode), as: .pairingResponse, documentID: nil)
        } catch {
            lastError = error.localizedDescription
        }
    }

    public func sendAnnotationUpload(_ payload: AnnotationUploadPayload) {
        do {
            try send(payload, as: .annotationUpload, documentID: payload.documentID)
            connectionState = .unsavedAnnotations
        } catch {
            lastError = error.localizedDescription
        }
    }

    public func requestDocumentSelection(_ payload: DocumentSelectionPayload) {
        do {
            try send(payload, as: .documentSelection, documentID: payload.documentID)
        } catch {
            lastError = error.localizedDescription
        }
    }

    @MainActor
    private func apply(results: [NWBrowser.Result]) {
        var nextHosts: [DiscoveredHost] = []
        var nextEndpoints: [String: NWEndpoint] = [:]
        for result in results {
            let host: DiscoveredHost
            switch result.endpoint {
            case .service(let name, _, _, _):
                host = DiscoveredHost(id: name, name: name)
            default:
                let description = result.endpoint.debugDescription
                host = DiscoveredHost(id: description, name: description)
            }
            nextHosts.append(host)
            nextEndpoints[host.id] = result.endpoint
        }
        discoveredHosts = nextHosts.sorted { $0.name < $1.name }
        endpointsByID = nextEndpoints
    }

    @MainActor
    private func handleConnectionState(_ state: NWConnection.State) {
        switch state {
        case .ready:
            connectionState = .pairing
            do {
                try send(PeerIntroPayload(device: device), as: .hello, documentID: nil)
            } catch {
                lastError = error.localizedDescription
            }
        case .failed(let error):
            lastError = error.localizedDescription
            connectionState = .pairedDisconnected
        case .cancelled:
            connectionState = .pairedDisconnected
        default:
            break
        }
    }

    @MainActor
    private func handleReceivedData(_ data: Data) {
        do {
            let envelope = try MessageCodec.decodeEnvelope(from: data)
            switch envelope.messageType {
            case .pairingCode:
                let payload = try MessageCodec.decodePayload(PairingCodePayload.self, from: envelope)
                pairingCode = payload.code
                connectionState = .pairing
            case .pairingAccepted:
                let payload = try MessageCodec.decodePayload(PairingAcceptedPayload.self, from: envelope)
                connectedHost = payload.hostDevice
                trustStore.trust(payload.hostDevice.id)
                connectionState = .pairedDisconnected
            case .documentSnapshot:
                let payload = try MessageCodec.decodePayload(DocumentSnapshotPayload.self, from: envelope)
                latestSnapshot = payload
                connectionState = .connectedViewing
            case .documentCatalog:
                let payload = try MessageCodec.decodePayload(DocumentCatalogPayload.self, from: envelope)
                latestCatalog = payload
            case .annotationCommitted:
                let payload = try MessageCodec.decodePayload(AnnotationCommittedPayload.self, from: envelope)
                latestCommittedAnnotation = payload
                connectionState = .connectedViewing
            case .error:
                let payload = try MessageCodec.decodePayload(ErrorPayload.self, from: envelope)
                lastError = payload.message
            default:
                break
            }
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func send<T: Encodable>(_ payload: T, as messageType: SyncMessageType, documentID: UUID?) throws {
        let data = try MessageCodec.encode(payload, as: messageType, documentID: documentID)
        channel?.send(data)
    }
}

private extension JSONEncoder {
    static var `default`: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }
}

private extension JSONDecoder {
    static var `default`: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}

private extension PlatformBezierPath {
    func pdfmirror_move(to point: CGPoint) {
        move(to: point)
    }

    func pdfmirror_addLine(to point: CGPoint) {
#if canImport(UIKit)
        addLine(to: point)
#else
        line(to: point)
#endif
    }
}
