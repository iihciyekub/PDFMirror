import PDFKit
import SwiftUI
import UIKit

private final class FullScreenPDFView: PDFView {
    private struct AppliedScaleContext {
        let pageIdentifier: ObjectIdentifier
        let boundsSize: CGSize
        let targetScale: CGFloat
    }

    private var pendingScaleUpdate = false
    private var hasConfiguredPageController = false
    private var isObservingPageChanges = false
    private var lastAppliedScaleContext: AppliedScaleContext?
    private let isiPad = UIDevice.current.userInterfaceIdiom == .pad

    override func layoutSubviews() {
        super.layoutSubviews()
        prepareInternalScrollView()
        flattenPagePresentation(in: self)
        if let rootLayer = layer.presentation() {
            flattenPagePresentation(in: rootLayer)
        }
        flattenPagePresentation(in: layer)
        applyPreferredScale()
    }

    func applyPreferredScale(force: Bool = false) {
        guard let page = currentPage ?? document?.page(at: 0) else { return }
        let pageBounds = page.bounds(for: displayBox)
        guard pageBounds.width > 0, pageBounds.height > 0, bounds.width > 0, bounds.height > 0 else { return }

        let widthScale = bounds.width / pageBounds.width
        let heightScale = bounds.height / pageBounds.height
        let targetScale = isiPad ? widthScale : max(widthScale, heightScale)
        let nextContext = AppliedScaleContext(
            pageIdentifier: ObjectIdentifier(page),
            boundsSize: bounds.size,
            targetScale: targetScale
        )

        minScaleFactor = targetScale
        maxScaleFactor = max(targetScale * 4, targetScale)

        let requiresRebase =
            force ||
            lastAppliedScaleContext?.pageIdentifier != nextContext.pageIdentifier ||
            lastAppliedScaleContext?.boundsSize != nextContext.boundsSize

        if let scrollView = internalScrollView {
            scrollView.minimumZoomScale = targetScale
            scrollView.maximumZoomScale = max(targetScale * 4, targetScale)
            if requiresRebase, abs(scrollView.zoomScale - targetScale) > 0.01 {
                scrollView.setZoomScale(targetScale, animated: false)
            }
            scrollView.contentInset = .zero
            scrollView.scrollIndicatorInsets = .zero
        }

        if requiresRebase, abs(scaleFactor - targetScale) > 0.01 {
            scaleFactor = targetScale
        }

        lastAppliedScaleContext = nextContext
    }

    func resetPreferredScale() {
        lastAppliedScaleContext = nil
    }

    func prepareForImmersiveDisplay() {
        backgroundColor = isiPad ? .white : .black
        isOpaque = true
        clipsToBounds = true
        layer.cornerRadius = 0
        autoScales = isiPad
        displayMode = .singlePage
        displayDirection = .horizontal
        displayBox = .cropBox
        displaysPageBreaks = false
        pageShadowsEnabled = false
        configurePageControllerIfNeeded()
        observePageChangesIfNeeded()
        prepareInternalScrollView()

        guard !pendingScaleUpdate else { return }
        pendingScaleUpdate = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.pendingScaleUpdate = false
            self.prepareInternalScrollView()
            if self.isiPad {
                self.autoScales = true
                let fittedScale = self.scaleFactorForSizeToFit
                let needsReset = self.lastAppliedScaleContext?.boundsSize != self.bounds.size
                if fittedScale.isFinite, fittedScale > 0 {
                    self.minScaleFactor = fittedScale
                    self.maxScaleFactor = max(fittedScale * 4, fittedScale)
                    if abs(self.scaleFactor - fittedScale) > 0.01 || needsReset {
                        self.scaleFactor = fittedScale
                    }
                    if let page = self.currentPage ?? self.document?.page(at: 0) {
                        self.lastAppliedScaleContext = AppliedScaleContext(
                            pageIdentifier: ObjectIdentifier(page),
                            boundsSize: self.bounds.size,
                            targetScale: fittedScale
                        )
                    }
                }
            } else {
                self.applyPreferredScale(force: true)
            }
        }
    }

    private func prepareInternalScrollView() {
        guard let scrollView = internalScrollView else { return }
        scrollView.contentInset = .zero
        scrollView.scrollIndicatorInsets = .zero
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.clipsToBounds = true
        scrollView.backgroundColor = isiPad ? .white : .black
        if #available(iOS 11.0, *) {
            scrollView.contentInsetAdjustmentBehavior = .never
        }
    }

    private func flattenPagePresentation(in view: UIView) {
        view.clipsToBounds = false
        view.layer.cornerRadius = 0
        view.layer.cornerCurve = .circular
        view.layer.maskedCorners = []
        view.layer.shadowOpacity = 0
        view.layer.shadowRadius = 0
        view.layer.shadowOffset = .zero
        view.layer.masksToBounds = false

        for subview in view.subviews {
            flattenPagePresentation(in: subview)
        }
    }

    private func flattenPagePresentation(in layer: CALayer) {
        layer.cornerRadius = 0
        layer.maskedCorners = []
        layer.shadowOpacity = 0
        layer.shadowRadius = 0
        layer.shadowOffset = .zero
        layer.masksToBounds = false

        if let shapeLayer = layer as? CAShapeLayer {
            shapeLayer.path = nil
            shapeLayer.mask = nil
        }

        layer.mask = nil

        for sublayer in layer.sublayers ?? [] {
            flattenPagePresentation(in: sublayer)
        }
    }

    private func configurePageControllerIfNeeded() {
        guard !hasConfiguredPageController else { return }
        usePageViewController(true, withViewOptions: [
            UIPageViewController.OptionsKey.interPageSpacing: 0
        ])
        hasConfiguredPageController = true
    }

    private func observePageChangesIfNeeded() {
        guard !isObservingPageChanges else { return }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handlePageChanged),
            name: Notification.Name.PDFViewPageChanged,
            object: self
        )
        isObservingPageChanges = true
    }

    @objc private func handlePageChanged() {
        if isiPad {
            resetPreferredScale()
            prepareForImmersiveDisplay()
        } else {
            applyPreferredScale(force: true)
        }
    }

    private var internalScrollView: UIScrollView? {
        firstScrollView(in: self)
    }

    private func firstScrollView(in view: UIView) -> UIScrollView? {
        if let scrollView = view as? UIScrollView {
            return scrollView
        }

        for subview in view.subviews {
            if let scrollView = firstScrollView(in: subview) {
                return scrollView
            }
        }

        return nil
    }
}

struct IPadPDFView: UIViewRepresentable {
    let document: PDFDocument?
    let overlayController: AnnotationOverlayController

    func makeUIView(context: Context) -> PDFView {
        let pdfView = FullScreenPDFView()
        pdfView.prepareForImmersiveDisplay()
        pdfView.pageOverlayViewProvider = overlayController
        overlayController.attach(pdfView: pdfView)
        pdfView.document = document
        pdfView.resetPreferredScale()
        if let firstPage = document?.page(at: 0) {
            pdfView.go(to: firstPage)
        }
        pdfView.prepareForImmersiveDisplay()
        return pdfView
    }

    func updateUIView(_ uiView: PDFView, context: Context) {
        if uiView.document !== document {
            uiView.document = document
            (uiView as? FullScreenPDFView)?.resetPreferredScale()
            if let firstPage = document?.page(at: 0) {
                uiView.go(to: firstPage)
            }
        }
        uiView.backgroundColor = UIDevice.current.userInterfaceIdiom == .pad ? .white : .black
        uiView.pageOverlayViewProvider = overlayController
        overlayController.attach(pdfView: uiView)
        (uiView as? FullScreenPDFView)?.prepareForImmersiveDisplay()
    }
}
