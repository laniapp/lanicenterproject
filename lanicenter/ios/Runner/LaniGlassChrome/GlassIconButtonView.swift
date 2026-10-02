import Flutter
import SwiftUI
import UIKit

final class GlassIconButtonFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    GlassIconButtonPlatformView(frame: frame, viewId: viewId, args: args, messenger: messenger)
  }
}

final class GlassIconButtonPlatformView: NSObject, FlutterPlatformView {
  private let host: GlassHostingView<GlassIconButtonRoot>
  private let channel: FlutterMethodChannel

  init(frame: CGRect, viewId: Int64, args: Any?, messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(
      name: "com.lanicenter.app/liquid_glass_icon_\(viewId)",
      binaryMessenger: messenger
    )
    let map = args as? [String: Any] ?? [:]
    let symbol = (map["symbol"] as? String) ?? "chevron.left"
    let active = (map["active"] as? NSNumber)?.boolValue ?? false
    let ch = channel
    host = GlassHostingView(
      rootView: GlassIconButtonRoot(symbol: symbol, active: active) {
        ch.invokeMethod("onTap", arguments: nil)
      }
    )
    host.frame = frame
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterMethodNotImplemented)
        return
      }
      if call.method == "update", let m = call.arguments as? [String: Any] {
        let symbol = (m["symbol"] as? String) ?? "chevron.left"
        let active = (m["active"] as? NSNumber)?.boolValue ?? false
        self.host.setRootView(
          GlassIconButtonRoot(symbol: symbol, active: active) {
            ch.invokeMethod("onTap", arguments: nil)
          }
        )
        result(nil)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
  }

  func view() -> UIView { host }
}

private struct GlassIconButtonRoot: View {
  let symbol: String
  let active: Bool
  let onTap: () -> Void

  var body: some View {
    Button(action: onTap) {
      Image(systemName: symbol)
        .font(.system(size: 18, weight: .semibold))
        .foregroundStyle(active ? Color.red : Color.primary)
        .frame(width: 44, height: 44)
    }
    .buttonStyle(.plain)
    .background { circleBackground }
  }

  @ViewBuilder
  private var circleBackground: some View {
    #if LANI_LIQUID_GLASS_SDK
    if #available(iOS 26.0, *) {
      LiquidGlassViews.applyCircle(Color.clear.frame(width: 44, height: 44))
    } else {
      FallbackFrostCircle()
    }
    #else
    FallbackFrostCircle()
    #endif
  }
}
