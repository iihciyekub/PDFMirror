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
    private var currentDocumentID: UUID?
    private var persistedAnnotationLayer: AnnotationLayer?
    private var workingAnnotationLayer: AnnotationLayer?
    private var isRestoringCanvasState = false

    func attach(pdfView: PDFView) {
        self.pdfView = pdfView
        activateCanvasForCurrentPage()
    }

    func loadPersistedLayer(_ annotationLayer: AnnotationLayer?, documentID: UUID) {
        currentDocumentID = documentID

        let baseLayer = annotationLayer ?? AnnotationLayer(
            documentID: documentID,
            strokes: [],
            updatedAt: .now,
            authorDeviceID: UUID()
        )
        persistedAnnotationLayer = baseLayer
        workingAnnotationLayer = baseLayer
        restoreWorkingLayerToVisibleCanvases()
    }

    func resetDocumentState() {
        if let activeCanvas {
            activeToolPicker?.setVisible(false, forFirstResponder: activeCanvas)
            activeCanvas.resignFirstResponder()
        }

        for canvas in pageCanvases.values {
            activeToolPicker?.removeObserver(canvas)
            canvas.delegate = nil
            canvas.drawing = PKDrawing()
        }

        activeToolPicker?.removeObserver(self)
        activeToolPicker = nil
        activeCanvas = nil
        pageCanvases.removeAll()
        pdfView = nil
        currentDocumentID = nil
        persistedAnnotationLayer = nil
        workingAnnotationLayer = nil
        isRestoringCanvasState = false
        onCanvasDirtyChange?(false)
        onUndoAvailabilityChange?(false)
    }

    func clearAll() {
        guard var layer = workingAnnotationLayer ?? emptyWorkingLayer() else { return }
        layer.strokes = []
        layer.updatedAt = .now
        workingAnnotationLayer = layer

        isRestoringCanvasState = true
        for canvas in pageCanvases.values {
            canvas.drawing = PKDrawing()
        }
        isRestoringCanvasState = false
        refreshCanvasState()
    }

    func clearCurrentPage() {
        guard
            let pdfView,
            let currentPage = pdfView.currentPage,
            let pageIndex = pdfView.document?.index(for: currentPage),
            let canvas = pageCanvases[pageIndex]
        else { return }

        removeWorkingStrokes(for: pageIndex)
        isRestoringCanvasState = true
        canvas.drawing = PKDrawing()
        isRestoringCanvasState = false
        activateCanvas(canvas)
        refreshCanvasState()
    }

    func exportLayer(documentID: UUID, authorDeviceID: UUID) -> AnnotationLayer? {
        syncWorkingLayerFromVisibleCanvases()

        guard var layer = workingAnnotationLayer ?? emptyWorkingLayer(documentID: documentID) else {
            return nil
        }
        layer.documentID = documentID
        layer.authorDeviceID = authorDeviceID
        layer.updatedAt = .now
        return layer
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
            self.restoreCanvasDrawing(for: pageIndex, on: canvas)
            self.activateCanvas(canvas)
        }
        return canvas
    }

    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
        activateCanvas(canvasView)
        if !isRestoringCanvasState {
            syncWorkingLayer(from: canvasView)
        }
        refreshCanvasState()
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
        onCanvasDirtyChange?(hasUnsavedChanges)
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

    private var hasUnsavedChanges: Bool {
        normalizedStrokes(from: workingAnnotationLayer) != normalizedStrokes(from: persistedAnnotationLayer)
    }

    private func restoreWorkingLayerToVisibleCanvases() {
        isRestoringCanvasState = true
        for (pageIndex, canvas) in pageCanvases {
            restoreCanvasDrawing(for: pageIndex, on: canvas)
        }
        isRestoringCanvasState = false
        refreshCanvasState()
    }

    private func restoreCanvasDrawing(for pageIndex: Int, on canvas: PKCanvasView) {
        guard
            let pdfView,
            let document = pdfView.document
        else { return }
        canvas.drawing = makeDrawing(
            for: pageIndex,
            from: workingAnnotationLayer,
            in: document,
            pdfView: pdfView,
            canvas: canvas
        )
    }

    private func syncWorkingLayerFromVisibleCanvases() {
        for canvas in pageCanvases.values {
            syncWorkingLayer(from: canvas)
        }
    }

    private func syncWorkingLayer(from canvas: PKCanvasView) {
        guard
            let pageIndex = pageIndex(for: canvas),
            let pdfView,
            let document = pdfView.document
        else { return }

        let strokes = makeInkStrokes(
            from: canvas.drawing,
            pageIndex: pageIndex,
            in: document,
            pdfView: pdfView,
            canvas: canvas
        )
        replaceWorkingStrokes(for: pageIndex, with: strokes)
    }

    private func replaceWorkingStrokes(for pageIndex: Int, with strokes: [InkStroke]) {
        guard var layer = workingAnnotationLayer ?? emptyWorkingLayer() else { return }
        layer.strokes.removeAll { $0.pageIndex == pageIndex }
        layer.strokes.append(contentsOf: strokes)
        layer.strokes.sort { lhs, rhs in
            if lhs.pageIndex == rhs.pageIndex {
                return lhs.id.uuidString < rhs.id.uuidString
            }
            return lhs.pageIndex < rhs.pageIndex
        }
        layer.updatedAt = .now
        workingAnnotationLayer = layer
    }

    private func removeWorkingStrokes(for pageIndex: Int) {
        replaceWorkingStrokes(for: pageIndex, with: [])
    }

    private func pageIndex(for canvas: PKCanvasView) -> Int? {
        pageCanvases.first { $0.value === canvas }?.key
    }

    private func emptyWorkingLayer(documentID: UUID? = nil) -> AnnotationLayer? {
        guard let documentID = documentID ?? currentDocumentID else { return nil }
        return AnnotationLayer(
            documentID: documentID,
            strokes: [],
            updatedAt: .now,
            authorDeviceID: persistedAnnotationLayer?.authorDeviceID ?? UUID()
        )
    }

    private func normalizedStrokes(from layer: AnnotationLayer?) -> [NormalizedInkStroke] {
        (layer?.strokes ?? []).map(NormalizedInkStroke.init)
    }

    private func makeDrawing(
        for pageIndex: Int,
        from annotationLayer: AnnotationLayer?,
        in document: PDFDocument,
        pdfView: PDFView,
        canvas: PKCanvasView
    ) -> PKDrawing {
        guard let page = document.page(at: pageIndex) else { return PKDrawing() }

        let strokes = (annotationLayer?.strokes ?? [])
            .filter { $0.pageIndex == pageIndex && $0.points.count > 1 }
            .map { stroke in
                let controlPoints = stroke.points.enumerated().map { index, point in
                    let pointInPDFView = pdfView.convert(point.cgPoint, from: page)
                    let pointInCanvas = canvas.convert(pointInPDFView, from: pdfView)
                    return PKStrokePoint(
                        location: pointInCanvas,
                        timeOffset: Double(index) * 0.016,
                        size: CGSize(width: stroke.width, height: stroke.width),
                        opacity: 1,
                        force: 1,
                        azimuth: 0,
                        altitude: .pi / 2
                    )
                }
                let strokePath = PKStrokePath(controlPoints: controlPoints, creationDate: Date())
                let ink = PKInk(.pen, color: stroke.color.platformColor)
                return PKStroke(ink: ink, path: strokePath, transform: .identity, mask: nil)
            }

        return PKDrawing(strokes: strokes)
    }

    private func makeInkStrokes(
        from drawing: PKDrawing,
        pageIndex: Int,
        in document: PDFDocument,
        pdfView: PDFView,
        canvas: PKCanvasView
    ) -> [InkStroke] {
        guard let page = document.page(at: pageIndex) else { return [] }

        return drawing.strokes.compactMap { stroke in
            let samples = Array(stroke.path.interpolatedPoints(by: .distance(3)))
            let points: [InkPoint] = samples.map { point in
                let pointInPDFView = canvas.convert(point.location, to: pdfView)
                let pagePoint = pdfView.convert(pointInPDFView, to: page)
                return InkPoint(x: pagePoint.x, y: pagePoint.y)
            }
            guard points.count > 1 else { return nil }

            return InkStroke(
                pageIndex: pageIndex,
                points: points,
                color: CodableColor(platformColor: stroke.ink.color),
                width: Double(stroke.path.first?.size.width ?? 4),
                toolType: "ink"
            )
        }
    }
}

private struct NormalizedInkStroke: Equatable {
    let pageIndex: Int
    let points: [InkPoint]
    let color: CodableColor
    let width: Double
    let toolType: String

    init(_ stroke: InkStroke) {
        pageIndex = stroke.pageIndex
        points = stroke.points
        color = stroke.color
        width = stroke.width
        toolType = stroke.toolType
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
