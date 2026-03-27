import Foundation
@preconcurrency import PDFKit
import PDFMirrorShared
import PencilKit
import UIKit

@MainActor
final class AnnotationOverlayController: NSObject, PKCanvasViewDelegate {
    var onCanvasDirtyChange: ((Bool) -> Void)?

    private weak var pdfView: PDFView?
    private var pageCanvases: [Int: PKCanvasView] = [:]
    private let allowsInkInteraction = UIDevice.current.userInterfaceIdiom == .pad

    func attach(pdfView: PDFView) {
        self.pdfView = pdfView
    }

    func clearAll() {
        for canvas in pageCanvases.values {
            canvas.drawing = PKDrawing()
        }
        onCanvasDirtyChange?(false)
    }

    func exportLayer(documentID: UUID, authorDeviceID: UUID) -> AnnotationLayer? {
        guard let pdfView, let document = pdfView.document else { return nil }

        var strokes: [InkStroke] = []
        for (pageIndex, canvas) in pageCanvases.sorted(by: { $0.key < $1.key }) {
            guard let page = document.page(at: pageIndex) else { continue }
            for stroke in canvas.drawing.strokes {
                let samples = Array(stroke.path.interpolatedPoints(by: .distance(3)))
                let points: [InkPoint] = samples.map { point in
                    let pointInPDFView = canvas.convert(point.location, to: pdfView)
                    let pagePoint = pdfView.convert(pointInPDFView, to: page)
                    return InkPoint(x: pagePoint.x, y: pagePoint.y)
                }
                guard points.count > 1 else { continue }

                strokes.append(
                    InkStroke(
                        pageIndex: pageIndex,
                        points: points,
                        color: CodableColor(platformColor: stroke.ink.color),
                        width: Double(stroke.path.first?.size.width ?? 4),
                        toolType: "ink"
                    )
                )
            }
        }

        guard !strokes.isEmpty else { return nil }
        return AnnotationLayer(documentID: documentID, strokes: strokes, updatedAt: .now, authorDeviceID: authorDeviceID)
    }
    func pdfView(_ view: PDFView, overlayViewFor page: PDFPage) -> UIView? {
        attach(pdfView: view)
        let pageIndex = view.document?.index(for: page) ?? 0
        if let existing = pageCanvases[pageIndex] {
            return existing
        }

        let canvas = PKCanvasView(frame: .zero)
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.isUserInteractionEnabled = allowsInkInteraction
        canvas.drawingPolicy = .pencilOnly
        canvas.tool = PKInkingTool(.pen, color: .systemRed, width: 4)
        canvas.delegate = self
        pageCanvases[pageIndex] = canvas
        return canvas
    }

    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
        let hasInk = pageCanvases.values.contains { !$0.drawing.strokes.isEmpty }
        onCanvasDirtyChange?(hasInk)
    }
}

extension AnnotationOverlayController: @preconcurrency PDFPageOverlayViewProvider {}
