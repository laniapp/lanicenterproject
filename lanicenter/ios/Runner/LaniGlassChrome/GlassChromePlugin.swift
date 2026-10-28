import Flutter
import UIKit

/// Registers Liquid Glass platform views + method channel for the buyer Runner.
enum GlassChromePlugin {
  static let channelName = "com.lanicenter.app/liquid_glass"
  static let tabViewType = "com.lanicenter.app/glass_tab_bar"
  static let iconViewType = "com.lanicenter.app/glass_icon_button"
  static let spikeViewType = "com.lanicenter.app/glass_spike"
  static let searchViewType = "com.lanicenter.app/glass_search"
  static let paneViewType = "com.lanicenter.app/glass_pane"

  static func register(with registrar: FlutterPluginRegistrar) {
    let messenger = registrar.messenger()

    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "isLiquidGlassAvailable":
        result(GlassAvailability.isLiquidGlassAvailable)
      case "sdkCompiledWithGlass":
        result(GlassAvailability.sdkCompiledWithGlass)
      case "presentSheet":
        let args = call.arguments as? [String: Any] ?? [:]
        let title = (args["title"] as? String) ?? ""
        let items = (args["items"] as? [String]) ?? []
        let selected = (args["selectedIndex"] as? NSNumber)?.intValue ?? 0
        GlassSheetHost.present(
          from: nil,
          title: title,
          items: items,
          selectedIndex: selected
        ) { index in
          if let index {
            result(["index": index, "cancelled": false])
          } else {
            result(["cancelled": true])
          }
        }
      case "preferGlassSheetChrome":
        // Flutter-owned sheet body; mark that the next UIKit presentation
        // should keep system sheet Liquid Glass (iOS 26+) when available.
        GlassSheetHost.preferSystemGlassChrome = true
        result(nil)
      case "showTabBarOverlay":
        GlassTabBarOverlay.show(args: call.arguments) { index in
          channel.invokeMethod("onTabSelect", arguments: ["index": index])
        }
        result(nil)
      case "updateTabBarOverlay":
        GlassTabBarOverlay.update(args: call.arguments)
        result(nil)
      case "hideTabBarOverlay":
        GlassTabBarOverlay.hide()
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    registrar.register(GlassTabBarFactory(messenger: messenger), withId: tabViewType)
    registrar.register(GlassIconButtonFactory(messenger: messenger), withId: iconViewType)
    registrar.register(GlassSpikeFactory(messenger: messenger), withId: spikeViewType)
    registrar.register(GlassSearchFactory(messenger: messenger), withId: searchViewType)
    registrar.register(GlassPaneFactory(messenger: messenger), withId: paneViewType)
  }
}
