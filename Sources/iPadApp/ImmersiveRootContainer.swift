import SwiftUI
import UIKit

struct ImmersiveRootContainer<Content: View>: UIViewControllerRepresentable {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    func makeUIViewController(context: Context) -> ImmersiveHostingController<Content> {
        ImmersiveHostingController(rootView: content)
    }

    func updateUIViewController(_ uiViewController: ImmersiveHostingController<Content>, context: Context) {
        uiViewController.rootView = content
        uiViewController.setNeedsStatusBarAppearanceUpdate()
        uiViewController.setNeedsUpdateOfHomeIndicatorAutoHidden()
    }
}

final class ImmersiveHostingController<Content: View>: UIHostingController<Content> {
    override var prefersStatusBarHidden: Bool { true }

    override var preferredStatusBarUpdateAnimation: UIStatusBarAnimation { .fade }

    override var prefersHomeIndicatorAutoHidden: Bool { true }

    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge { .all }
}
