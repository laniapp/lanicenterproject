import UIKit

/// Till launch. Does not create a Flutter engine or a Flutter view.
@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
  func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    true
  }

  func application(
    _ application: UIApplication,
    configurationForConnecting connectingSceneSession: UISceneSession,
    options: UIScene.ConnectionOptions
  ) -> UISceneConfiguration {
    let config = UISceneConfiguration(name: "Till", sessionRole: connectingSceneSession.role)
    config.delegateClass = SceneDelegate.self
    config.storyboard = nil
    return config
  }
}
