import SwiftUI

@main
struct LaniSupplierApp: App {
  @StateObject private var model = LaniSupplierModel()

  var body: some Scene {
    WindowGroup {
      LaniRootView()
        .environmentObject(model)
        .environment(\.layoutDirection, model.rtl ? .rightToLeft : .leftToRight)
        .tint(LaniColor.emerald)
    }
  }
}

struct LaniRootView: View {
  @EnvironmentObject private var model: LaniSupplierModel

  var body: some View {
    Group {
      switch model.flow {
      case "splash":
        LaniSplashView()
      case "login":
        LaniLoginView()
      case "orders":
        LaniOrdersView()
      case "catalog":
        LaniCatalogView()
      case "finance":
        LaniFinanceView()
      case "profile":
        LaniProfileView()
      case "hub":
        if model.showCounter {
          LaniCounterView()
        } else {
          LaniHubView()
        }
      default:
        LaniDeskView()
      }
    }
    .background(LaniColor.canvas.ignoresSafeArea())
    .animation(.spring(response: 0.32, dampingFraction: 0.86), value: model.flow)
    .animation(.spring(response: 0.32, dampingFraction: 0.86), value: model.showCounter)
  }
}

enum LaniColor {
  static let canvas = Color(red: 242 / 255, green: 242 / 255, blue: 247 / 255)
  static let emerald = Color(red: 15 / 255, green: 118 / 255, blue: 110 / 255)
  static let emeraldPressed = Color(red: 17 / 255, green: 94 / 255, blue: 89 / 255)
  static let danger = Color(red: 220 / 255, green: 38 / 255, blue: 38 / 255)
  static let ink = Color.black
  static let ink2 = Color(red: 60 / 255, green: 60 / 255, blue: 67 / 255)
  static let shimmer = Color(red: 216 / 255, green: 216 / 255, blue: 222 / 255)
}
