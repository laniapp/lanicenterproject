import Flutter
import SwiftUI
import UIKit

/// Flutter scene entry. ProMotion unlocked via Info.plist
/// `CADisableMinimumFrameDurationOnPhone` (no UIView frame-rate APIs — CI Xcode safe).
///
/// Launch pure SwiftUI Liquid Glass test with:
///   `flutter run -d <sim> -- --lani-swiftui-test`
class SceneDelegate: FlutterSceneDelegate {
  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    if LaniSwiftUITestLaunch.shouldRun, let windowScene = scene as? UIWindowScene {
      let window = UIWindow(windowScene: windowScene)
      let host = UIHostingController(rootView: LaniSwiftUIStorefrontRoot())
      host.view.backgroundColor = UIColor(red: 0.95, green: 0.96, blue: 0.98, alpha: 1)
      window.rootViewController = host
      window.makeKeyAndVisible()
      self.window = window
      return
    }
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }
}
