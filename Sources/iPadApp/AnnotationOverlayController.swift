import Foundation
@preconcurrency import PDFKit
import PDFMirrorShared
import PencilKit
import UIKit

@MainActor
private final class AnnotationCanvasView: PKCanvasView {
    weak var parentScrollView: UIScrollView?

    override init(frame: CGRect) {
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if touches.count > 1 {
            parentScrollView?.isScrollEnabled = true
        }
        super.touchesBegan(touches, with: event)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let event, event.allTouches?.count ?? 0 > 1 {
            setDrawingEnabledIfAvailable(false)
            parentScrollView?.isScrollEnabled = true
        }
        super.touchesMoved(touches, with: event)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        restoreDrawingIfNeeded(event)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesCancelled(touches, with: event)
        restoreDrawingIfNeeded(event)
    }

    private func restoreDrawingIfNeeded(_ event: UIEvent?) {
        let activeTouchCount = event?.allTouches?.filter { $0.phase != .ended && $0.phase != .cancelled }.count ?? 0
        if activeTouchCount <= 1 {
            setDrawingEnabledIfAvailable(true)
        }
    }

    private func setDrawingEnabledIfAvailable(_ isEnabled: Bool) {
        if #available(iOS 18.0, *) {
            isDrawingEnabled = isEnabled
        }
    }
}

@MainActor
final class AnnotationOverlayController: NSObject, PKCanvasViewDelegate, PKToolPickerObserver {
    var onCanvasDirtyChange: ((Bool) -> Void)?
    var onUndoAvailabilityChange: ((Bool) -> Void)?

    private weak var pdfView: PDFView?
    private var pageCanvases: [Int: PKCanvasView] = [:]
    private weak var activeCanvas: PKCanvasView?
    private var activeToolPicker: PKToolPicker?
    private let allowsInkInteraction = UIDevice.current.userInterfaceIdiom == .pad
    private var activeInkColor: UIColor = .systemRed
    private var activeInkWidth: CGFloat = 4
    private var usesEraser = false
    private var inkInteractionEnabled = true

    func attach(pdfView: PDFView) {
        self.pdfView = pdfView
        activateCanvasForCurrentPage()
    }

    func clearAll() {
        for canvas in pageCanvases.values {
            canvas.drawing = PKDrawing()
        }
        refreshCanvasState()
    }

    func clearCurrentPage() {
        guard
            let pdfView,
            let currentPage = pdfView.currentPage,
            let pageIndex = pdfView.document?.index(for: currentPage),
            let canvas = pageCanvases[pageIndex]
        else { return }
        canvas.drawing = PKDrawing()
        activateCanvas(canvas)
        refreshCanvasState()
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

        let canvas = AnnotationCanvasView(frame: .zero)
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.isUserInteractionEnabled = allowsInkInteraction && inkInteractionEnabled
        canvas.isScrollEnabled = false
        canvas.parentScrollView = enclosingScrollView(for: view)
        canvas.drawingPolicy = .anyInput
        canvas.tool = currentTool
        canvas.delegate = self
        if #available(iOS 18.0, *) {
            canvas.isDrawingEnabled = inkInteractionEnabled
        }
        pageCanvases[pageIndex] = canvas
        DispatchQueue.main.async { [weak self, weak canvas] in
            guard let self, let canvas else { return }
            self.activateCanvas(canvas)
        }
        return canvas
    }

    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
        activateCanvas(canvasView)
        let hasInk = pageCanvases.values.contains { !$0.drawing.strokes.isEmpty }
        onCanvasDirtyChange?(hasInk)
        onUndoAvailabilityChange?(canvasView.undoManager?.canUndo ?? false)
    }

    func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) {
        activateCanvas(canvasView)
    }

    func toolPickerSelectedToolDidChange(_ toolPicker: PKToolPicker) {
        syncStateFromActiveCanvas()
    }

    func toolPickerSelectedToolItemDidChange(_ toolPicker: PKToolPicker) {
        syncStateFromActiveCanvas()
    }

    func setInkColor(_ color: UIColor) {
        activeInkColor = color
        usesEraser = false
        applyCurrentToolToAllCanvases()
    }

    func setInkWidth(_ width: CGFloat) {
        activeInkWidth = width
        usesEraser = false
        applyCurrentToolToAllCanvases()
    }

    func setEraserEnabled(_ isEnabled: Bool) {
        usesEraser = isEnabled
        applyCurrentToolToAllCanvases()
    }

    func undoLastStroke() {
        guard let activeCanvas, activeCanvas.undoManager?.canUndo == true else { return }
        activeCanvas.undoManager?.undo()
        refreshCanvasState()
    }

    func setInkInteractionEnabled(_ isEnabled: Bool) {
        inkInteractionEnabled = isEnabled
        for canvas in pageCanvases.values {
            canvas.isUserInteractionEnabled = allowsInkInteraction && isEnabled
            if #available(iOS 18.0, *) {
                canvas.isDrawingEnabled = isEnabled
            }
        }
        if isEnabled {
            activateCanvasForCurrentPage()
        } else if let activeCanvas {
            activeToolPicker?.setVisible(false, forFirstResponder: activeCanvas)
            activeCanvas.resignFirstResponder()
        }
    }

    func activateCanvasForCurrentPage() {
        guard
            let pdfView,
            let currentPage = pdfView.currentPage,
            let pageIndex = pdfView.document?.index(for: currentPage),
            let canvas = pageCanvases[pageIndex]
        else { return }
        activateCanvas(canvas)
    }

    private var currentTool: PKTool {
        if usesEraser {
            return PKEraserTool(.vector)
        }
        return PKInkingTool(.pen, color: activeInkColor, width: activeInkWidth)
    }

    private func applyCurrentToolToAllCanvases() {
        let tool = currentTool
        for canvas in pageCanvases.values {
            canvas.tool = tool
        }
        activeCanvas?.becomeFirstResponder()
    }

    private func refreshCanvasState() {
        let hasInk = pageCanvases.values.contains { !$0.drawing.strokes.isEmpty }
        onCanvasDirtyChange?(hasInk)
        onUndoAvailabilityChange?(activeCanvas?.undoManager?.canUndo ?? false)
    }

    private func activateCanvas(_ canvas: PKCanvasView) {
        guard allowsInkInteraction, inkInteractionEnabled else { return }
        let previousCanvas = activeCanvas
        activeCanvas = canvas

        guard canvas.window != nil else {
            DispatchQueue.main.async { [weak self, weak canvas] in
                guard let self, let canvas else { return }
                self.activateCanvas(canvas)
            }
            return
        }

        let toolPicker = activeToolPicker ?? PKToolPicker()
        if let previousCanvas {
            toolPicker.removeObserver(previousCanvas)
        }
        if activeToolPicker !== toolPicker {
            activeToolPicker?.removeObserver(self)
            toolPicker.addObserver(self)
        }
        activeToolPicker = toolPicker
        canvas.tool = previousCanvas?.tool ?? currentTool
        toolPicker.addObserver(canvas)
        toolPicker.setVisible(true, forFirstResponder: canvas)
        canvas.becomeFirstResponder()
        refreshCanvasState()
    }

    private func syncStateFromActiveCanvas() {
        guard let tool = activeCanvas?.tool else { return }

        if let inkingTool = tool as? PKInkingTool {
            activeInkColor = inkingTool.color
            activeInkWidth = inkingTool.width
            usesEraser = false
            return
        }

        if tool is PKEraserTool {
            usesEraser = true
        }
    }
}

extension AnnotationOverlayController: @preconcurrency PDFPageOverlayViewProvider {
    func pdfView(_ pdfView: PDFView, willDisplayOverlayView overlayView: UIView, for page: PDFPage) {
        guard let canvas = overlayView as? AnnotationCanvasView else { return }
        canvas.parentScrollView = enclosingScrollView(for: pdfView)
        if
            let pinchRecognizer = gestureRecognizers(in: pdfView).first(where: { $0 is UIPinchGestureRecognizer }),
            let canvasPinchRecognizer = canvas.pinchGestureRecognizer
        {
            canvasPinchRecognizer.require(toFail: pinchRecognizer)
        }
    }

    private func gestureRecognizers(in view: UIView) -> [UIGestureRecognizer] {
        var recognizers = view.gestureRecognizers ?? []
        for subview in view.subviews {
            recognizers.append(contentsOf: gestureRecognizers(in: subview))
        }
        return recognizers
    }

    private func enclosingScrollView(for view: UIView) -> UIScrollView? {
        if let scrollView = view as? UIScrollView {
            return scrollView
        }

        for subview in view.subviews {
            if let scrollView = enclosingScrollView(for: subview) {
                return scrollView
            }
        }

        return nil
    }
}
