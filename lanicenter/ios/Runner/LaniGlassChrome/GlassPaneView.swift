import Flutter
import SwiftUI
import UIKit

final class GlassPaneFactory: NSObject, FlutterPlatformViewFactory {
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
    GlassPanePlatformView(frame: frame, viewId: viewId, args: args, messenger: messenger)
  }
}

final class GlassPanePlatformView: NSObject, FlutterPlatformView {
  private let host: GlassHostingView<GlassPaneRoot>
  private let channel: FlutterMethodChannel

  init(frame: CGRect, viewId: Int64, args: Any?, messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(
      name: "com.lanicenter.app/liquid_glass_pane_\(viewId)",
      binaryMessenger: messenger
    )
    let model = GlassPaneModel(from: args)
    let ch = channel
    host = GlassHostingView(
      rootView: GlassPaneRoot(model: model) {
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
      if call.method == "update" {
        let model = GlassPaneModel(from: call.arguments)
        self.host.setRootView(
          GlassPaneRoot(model: model) {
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

struct GlassPaneModel {
  var shape: String
  var cornerRadius: CGFloat
  var symbol: String?
  var tintArgb: UInt32?
  var interactive: Bool

  init(from args: Any?) {
    let map = args as? [String: Any] ?? [:]
    shape = (map["shape"] as? String) ?? "rounded"
    cornerRadius = CGFloat((map["cornerRadius"] as? NSNumber)?.doubleValue ?? 20)
    symbol = map["symbol"] as? String
    if let n = map["tint"] as? NSNumber {
      tintArgb = n.uint32Value
    } else {
      tintArgb = nil
    }
    interactive = (map["interactive"] as? NSNumber)?.boolValue ?? true
  }

  var tint: Color? {
    guard let tintArgb else { return nil }
    let a = Double((tintArgb >> 24) & 0xFF) / 255
    let r = Double((tintArgb >> 16) & 0xFF) / 255
    let g = Double((tintArgb >> 8) & 0xFF) / 255
    let b = Double(tintArgb & 0xFF) / 255
    return Color(.sRGB, red: r, green: g, blue: b, opacity: a)
  }
}

private struct GlassPaneRoot: View {
  let model: GlassPaneModel
  let onTap: () -> Void

  var body: some View {
    let glyph = ZStack {
      if let symbol = model.symbol, !symbol.isEmpty {
        Image(systemName: symbol)
          .font(.system(size: 22, weight: .semibold))
          .foregroundStyle(model.tint ?? LaniGlassTokens.oceanSwift)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .contentShape(Rectangle())
    .laniChromeGlass(
      shape: chromeShape,
      interactive: model.interactive,
      tint: model.tint
    )

    // Interactive panes with a symbol handle taps natively; glass-only shells
    // stay hit-through so Flutter children (heart, add) keep receiving touches.
    if model.interactive, let symbol = model.symbol, !symbol.isEmpty {
      Button(action: onTap) { glyph }
        .buttonStyle(.plain)
    } else {
      glyph.allowsHitTesting(false)
    }
  }

  private var chromeShape: LaniChromeGlassShape {
    switch model.shape {
    case "circle":
      return .circle
    case "capsule":
      return .capsule
    default:
      return .rounded(model.cornerRadius)
    }
  }
}
