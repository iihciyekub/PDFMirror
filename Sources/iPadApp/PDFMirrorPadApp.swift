import SwiftUI
import UIKit

@main
final class PDFMirrorPadApp: UIResponder, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: "PDFMirrorPad", sessionRole: connectingSceneSession.role)
        configuration.delegateClass = PDFMirrorPadSceneDelegate.self
        return configuration
    }
}

final class PDFMirrorPadSceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private let viewModel = IPadClientViewModel()

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }

        let window = UIWindow(windowScene: windowScene)
        window.backgroundColor = .black
        window.rootViewController = ImmersiveHostingController(rootView: IPadRootView(viewModel: viewModel))
        window.makeKeyAndVisible()
        self.window = window
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        viewModel.disconnectFromHost(preserveReconnectTarget: true)
    }

    func sceneWillEnterForeground(_ scene: UIScene) {
        viewModel.resumeAutoConnectIfNeeded()
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        viewModel.disconnectFromHost()
    }
}
