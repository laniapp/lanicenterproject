import SwiftUI
import UIKit

@main
final class LaniAppDelegate: UIResponder, UIApplicationDelegate {
  func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return true
  }

  func application(
    _ application: UIApplication,
    configurationForConnecting connectingSceneSession: UISceneSession,
    options: UIScene.ConnectionOptions
  ) -> UISceneConfiguration {
    let config = UISceneConfiguration(name: "Default", sessionRole: connectingSceneSession.role)
    config.delegateClass = LaniSceneDelegate.self
    config.storyboard = nil
    return config
  }
}

@objc(LaniSceneDelegate)
final class LaniSceneDelegate: UIResponder, UIWindowSceneDelegate {
  var window: UIWindow?

  func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    guard let windowScene = scene as? UIWindowScene else { return }
    let window = UIWindow(windowScene: windowScene)
    let root = LaniRoot()
    let host = UIHostingController(rootView: root)
    let canvas = UIColor(red: 242 / 255, green: 242 / 255, blue: 247 / 255, alpha: 1)
    host.view.backgroundColor = canvas
    host.overrideUserInterfaceStyle = .light
    window.rootViewController = host
    window.backgroundColor = canvas
    window.overrideUserInterfaceStyle = .light
    window.makeKeyAndVisible()
    self.window = window
  }
}

struct LaniRoot: View {
  @AppStorage("flutter.sysLang") private var lang = ""
  @AppStorage("lani_onboarding_done_v5") private var onboarded = false
  @AppStorage("lani_onboarding_done_v3") private var onboardedLegacy = false

  private var rtl: Bool {
    let stored = lang.lowercased()
    if stored == "en" || stored == "kmr" { return false }
    if stored == "ckb" || stored == "ar" || stored == "bad" { return true }
    return LaniLocale.rtl
  }

  var body: some View {
    LaniShellView()
      .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
      .environment(\.colorScheme, .light)
      .tint(LaniChrome.ocean)
      .overlay {
        if !onboarded && !onboardedLegacy {
          LaniOnboardingScreen()
        }
      }
  }
}

enum LaniLocale {
  /// Buyer defaults to Sorani. A stored English choice stays left to right.
  static var rtl: Bool {
    let stored = UserDefaults.standard.string(forKey: "flutter.sysLang")?.lowercased()
    if stored == "en" || stored == "kmr" { return false }
    if stored == "ckb" || stored == "ar" || stored == "bad" { return true }
    return Locale.preferredLanguages.contains { tag in
      let lower = tag.lowercased()
      return lower.hasPrefix("ckb") || lower.hasPrefix("ar")
    } || stored == nil
  }
}

enum LaniChrome {
  static let ocean = Color(red: 37 / 255, green: 99 / 255, blue: 235 / 255)
  static let canvas = Color(red: 242 / 255, green: 242 / 255, blue: 247 / 255)
}

enum LaniTab: Hashable {
  case home
  case categories
  case bag
  case profile
}
