import Flutter
import SwiftUI
import UIKit

final class GlassSearchFactory: NSObject, FlutterPlatformViewFactory {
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
    GlassSearchPlatformView(frame: frame, viewId: viewId, args: args, messenger: messenger)
  }
}

final class GlassSearchPlatformView: NSObject, FlutterPlatformView {
  private let host: GlassHostingView<GlassSearchRoot>
  private let channel: FlutterMethodChannel

  init(frame: CGRect, viewId: Int64, args: Any?, messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(
      name: "com.lanicenter.app/liquid_glass_search_\(viewId)",
      binaryMessenger: messenger
    )
    let map = args as? [String: Any] ?? [:]
    let placeholder = (map["placeholder"] as? String) ?? "Search"
    let rtl = (map["rtl"] as? NSNumber)?.boolValue ?? false
    let ch = channel
    host = GlassHostingView(
      rootView: GlassSearchRoot(placeholder: placeholder, rtl: rtl) {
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
        let placeholder = (m["placeholder"] as? String) ?? "Search"
        let rtl = (m["rtl"] as? NSNumber)?.boolValue ?? false
        self.host.setRootView(
          GlassSearchRoot(placeholder: placeholder, rtl: rtl) {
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

private struct GlassSearchRoot: View {
  let placeholder: String
  let rtl: Bool
  let onTap: () -> Void

  var body: some View {
    Button(action: onTap) {
      HStack(spacing: 10) {
        Image(systemName: "magnifyingglass")
          .font(.system(size: 17, weight: .semibold))
          .foregroundStyle(.secondary)
        Text(placeholder)
          .font(.system(size: 16, weight: .regular))
          .foregroundStyle(.secondary)
          .lineLimit(1)
        Spacer(minLength: 0)
      }
      .padding(.horizontal, 14)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .laniChromeGlass(shape: .capsule, interactive: true)
    .environment(\.layoutDirection, rtl ? .rightToLeft : .leftToRight)
  }
}
