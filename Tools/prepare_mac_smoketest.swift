import AppKit
import Foundation
import PDFKit

struct DocumentSession: Codable {
    var documentID: UUID
    var pdfBookmark: Data
    var annotationStoreURL: URL
    var pdfVersion: Int
    var annotationVersion: Int
    var fileName: String
}

let fileManager = FileManager.default
let workspace = URL(fileURLWithPath: "/Users/iipro/iiworkspace/untitled folder", isDirectory: true)
let smokeDir = workspace.appendingPathComponent("SmokeTest", isDirectory: true)
let pdfURL = smokeDir.appendingPathComponent("sample.pdf")

try fileManager.createDirectory(at: smokeDir, withIntermediateDirectories: true)

let pageBounds = CGRect(x: 0, y: 0, width: 595, height: 842)
let pdfData = NSMutableData()
guard let consumer = CGDataConsumer(data: pdfData as CFMutableData) else {
    throw NSError(domain: "SmokeTest", code: 1, userInfo: [NSLocalizedDescriptionKey: "Unable to create PDF consumer"])
}

var mediaBox = pageBounds
guard let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
    throw NSError(domain: "SmokeTest", code: 2, userInfo: [NSLocalizedDescriptionKey: "Unable to create PDF context"])
}

context.beginPDFPage(nil)
let title = NSAttributedString(
    string: "PDF Mirror Smoke Test",
    attributes: [
        .font: NSFont.systemFont(ofSize: 28, weight: .bold),
        .foregroundColor: NSColor.black
    ]
)
let body = NSAttributedString(
    string: """
    This PDF was generated automatically for the Mac host smoke test.

    Expected behavior:
    1. PDF Mirror Mac launches and restores this file automatically.
    2. The preview panel shows this page.
    3. The sidebar shows the selected file name.
    """,
    attributes: [
        .font: NSFont.systemFont(ofSize: 18),
        .foregroundColor: NSColor.darkGray
    ]
)

let graphicsContext = NSGraphicsContext(cgContext: context, flipped: false)
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = graphicsContext
title.draw(in: CGRect(x: 56, y: 720, width: 480, height: 40))
body.draw(in: CGRect(x: 56, y: 520, width: 480, height: 160))
NSGraphicsContext.restoreGraphicsState()
context.endPDFPage()
context.closePDF()

try (pdfData as Data).write(to: pdfURL, options: .atomic)

let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
let appSupport = support.appendingPathComponent("PDFMirrorMac", isDirectory: true)
let annotationDir = appSupport.appendingPathComponent("AnnotationLayers", isDirectory: true)
try fileManager.createDirectory(at: annotationDir, withIntermediateDirectories: true)

let documentID = UUID()
let bookmark = try pdfURL.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
let session = DocumentSession(
    documentID: documentID,
    pdfBookmark: bookmark,
    annotationStoreURL: annotationDir.appendingPathComponent("\(documentID.uuidString).json"),
    pdfVersion: 1,
    annotationVersion: 0,
    fileName: pdfURL.lastPathComponent
)

let sessionURL = appSupport.appendingPathComponent("CurrentSession.json")
let encoder = JSONEncoder()
encoder.dateEncodingStrategy = .iso8601
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
try encoder.encode(session).write(to: sessionURL, options: .atomic)

print(pdfURL.path)
print(sessionURL.path)
