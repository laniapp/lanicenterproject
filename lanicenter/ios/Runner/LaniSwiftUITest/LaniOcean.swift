import SwiftUI

/// Ocean brand tokens for the pure-SwiftUI Liquid Glass test shell.
enum LaniOcean {
  static let primary = Color(red: 37 / 255, green: 99 / 255, blue: 235 / 255)
  static let canvas = Color(red: 0.95, green: 0.96, blue: 0.98)
  static let ink = Color.primary
}

enum LaniSwiftUITestLaunch {
  /// Run with: `flutter run -- --lani-swiftui-test`
  /// or set env `LANI_SWIFTUI_TEST=1`.
  static var shouldRun: Bool {
    if ProcessInfo.processInfo.arguments.contains("--lani-swiftui-test") {
      return true
    }
    if ProcessInfo.processInfo.environment["LANI_SWIFTUI_TEST"] == "1" {
      return true
    }
    return UserDefaults.standard.bool(forKey: "lani.swiftui.test")
  }
}
