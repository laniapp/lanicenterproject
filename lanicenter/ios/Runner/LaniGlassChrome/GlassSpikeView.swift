import Flutter
import SwiftUI
import UIKit

/// Spike: one Liquid Glass control hosted in Flutter via UiKitView.
final class GlassSpikeFactory: NSObject, FlutterPlatformViewFactory {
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
    GlassSpikePlatformView(frame: frame, viewId: viewId, args: args, messenger: messenger)
  }
}

final class GlassSpikePlatformView: NSObject, FlutterPlatformView {
  private let container: UIView
  private let channel: FlutterMethodChannel

  init(frame: CGRect, viewId: Int64, args: Any?, messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(
      name: "com.lanicenter.app/liquid_glass_spike_\(viewId)",
      binaryMessenger: messenger
    )
    let label = ((args as? [String: Any])?["label"] as? String) ?? "Liquid Glass"
    let root = GlassSpikeRoot(label: label) { [channel] in
      channel.invokeMethod("onTap", arguments: nil)
    }
    let host = GlassHostingView(rootView: root)
    host.frame = frame
    container = host
    super.init()
  }

  func view() -> UIView { container }
}

private struct GlassSpikeRoot: View {
  let label: String
  let onTap: () -> Void

  var body: some View {
    Button(action: onTap) {
      Text(label)
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(Color.primary)
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }
    .buttonStyle(.plain)
    .background { spikeBackground }
  }

  @ViewBuilder
  private var spikeBackground: some View {
    #if LANI_LIQUID_GLASS_SDK
    if #available(iOS 26.0, *) {
      LiquidGlassViews.applySpike(Color.clear)
    } else {
      Capsule().fill(.ultraThinMaterial)
    }
    #else
    Capsule()
      .fill(.ultraThinMaterial)
      .overlay(Capsule().strokeBorder(Color.white.opacity(0.4), lineWidth: 0.5))
    #endif
  }
}
