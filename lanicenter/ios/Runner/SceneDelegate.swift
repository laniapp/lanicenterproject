import UIKit

class SceneDelegate: UIResponder, UIWindowSceneDelegate {
  var window: UIWindow?

  func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    guard let windowScene = scene as? UIWindowScene else { return }
    if let app = UIApplication.shared.delegate as? AppDelegate {
      window = app.installLaniHome(on: windowScene)
    } else {
      let created = UIWindow(windowScene: windowScene)
      created.rootViewController = LaniHomeHost()
      created.makeKeyAndVisible()
      window = created
    }
  }
}
