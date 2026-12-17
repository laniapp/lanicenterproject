import Combine
import SwiftUI
import UIKit

final class LaniHomeHost: UIHostingController<LaniHomeView> {
  init() {
    super.init(rootView: LaniHomeView())
    view.backgroundColor = UIColor(red: 242 / 255, green: 242 / 255, blue: 247 / 255, alpha: 1)
    overrideUserInterfaceStyle = .light
  }
  @MainActor required dynamic init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
}

struct LaniHomeView: View {
  @StateObject private var model = LaniHomeModel()
  @State private var showBell = false
  @State private var wordIndex = 0
  @State private var typed = ""
  @FocusState private var searchFocused: Bool
  private let ocean = Color(red: 37 / 255, green: 99 / 255, blue: 235 / 255)
  private let canvas = Color(red: 242 / 255, green: 242 / 255, blue: 247 / 255)
  private let suggestions = ["بەرھەم و براند", "مۆبایل و تابلێت", "لابتۆپ", "جل و بەرگ", "ماڵ و چێشتخانە"]
  private let chips: [(id: String, title: String)] = [("shop", "Lani"), ("cars", "ئۆتۆمبێل"), ("realEstate", "خانووبەرە"), ("marketplace", "بازاڕ")]
  private var rtl: Bool {
    Locale.preferredLanguages.contains { $0.lowercased().hasPrefix("ckb") || $0.lowercased().hasPrefix("ar") }
  }
  var body: some View {
    let direction: LayoutDirection = rtl ? .rightToLeft : .leftToRight
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        chipRow
        searchRow
        Text("چی دەتەوێت بدۆزیتەوە؟").font(laniFont(16)).frame(maxWidth: .infinity, alignment: .center)
        feed
      }.padding(16)
    }
    .background(canvas.ignoresSafeArea())
    .refreshable { await model.reload(showFailure: true) }
    .environment(\.layoutDirection, direction)
    .environment(\.colorScheme, .light)
    .task { _ = FontBootstrap.ensureRegistered; await model.boot() }
    .onReceive(Timer.publish(every: 0.09, on: .main, in: .common).autoconnect()) { _ in tickPlaceholder() }
    .sheet(isPresented: $showBell) {
      VStack(alignment: .leading, spacing: 12) {
        Text("ئاگادارییەکان").font(laniFont(22))
        Text("بچۆ ژوورەوە بۆ بینینی ھەژمارەکەت").foregroundStyle(.secondary)
        Spacer()
      }.padding(20).environment(\.layoutDirection, direction)
    }
  }
  private var chipRow: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 8) {
        ForEach(chips, id: \.id) { chip in
          let selected = model.vertical == chip.id
          Button { withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) { model.vertical = chip.id } } label: {
            Text(chip.title).font(laniFont(15)).foregroundStyle(selected ? Color.white : Color.primary)
              .padding(.horizontal, 16).padding(.vertical, 10)
              .background { if selected { Capsule().fill(ocean) } }
              .laniChipGlass(active: !selected)
          }.buttonStyle(LaniSpringButtonStyle())
        }
      }
    }
  }
  private var searchRow: some View {
    HStack(spacing: 8) {
      Button { showBell = true } label: {
        Image(systemName: "bell").font(.system(size: 18, weight: .semibold)).frame(width: 48, height: 48)
          .background { LaniUIKitGlass(radius: 24) }.clipShape(Circle())
      }.buttonStyle(LaniSpringButtonStyle())
      HStack(spacing: 10) {
        Image(systemName: "magnifyingglass")
        ZStack(alignment: .leading) {
          if model.query.isEmpty && !searchFocused {
            Text("بگەڕێ بۆ " + typed).foregroundStyle(.secondary).lineLimit(1)
          }
          TextField("", text: Binding(get: { model.query }, set: { model.setQuery($0) })).focused($searchFocused).textFieldStyle(.plain)
        }
      }
      .padding(.horizontal, 14).frame(height: 48).frame(maxWidth: .infinity)
      .background { LaniUIKitGlass(radius: 24) }
      .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
  }
  @ViewBuilder private var feed: some View {
    if model.vertical != "shop" { emptyLine }
    else {
      switch model.phase {
      case .loading:
        VStack(spacing: 12) { ForEach(0..<3, id: \.self) { _ in RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.7)).frame(height: 92) } }
      case .failed:
        VStack(spacing: 12) {
          Text("نەتوانرا بەرھەمەکان باربکرێن.")
          Button("دووبارە ھەوڵبدەرەوە") { Task { await model.reload(showFailure: true) } }
            .foregroundStyle(.white).padding(.horizontal, 18).padding(.vertical, 12).background(ocean, in: Capsule())
        }
      case .ready:
        if !model.suppliers.isEmpty {
          VStack(alignment: .leading, spacing: 8) {
            Text("فرۆشیارەکان").font(laniFont(20))
            ScrollView(.horizontal, showsIndicators: false) {
              HStack(spacing: 12) {
                ForEach(model.suppliers) { shop in
                  Button { Task { await model.selectSupplier(shop.id) } } label: {
                    VStack(alignment: .leading, spacing: 6) {
                      Text(String(shop.name.prefix(1))).font(laniFont(28)).foregroundStyle(ocean).frame(maxWidth: .infinity, minHeight: 72).background(ocean.opacity(0.12))
                      Text(shop.name)
                      Text("\(shop.productCount) بەرھەم").foregroundStyle(.secondary)
                    }.padding(10).frame(width: 148, alignment: .leading).background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                  }.buttonStyle(LaniSpringButtonStyle())
                }
              }
            }
          }
        }
        if model.products.isEmpty { emptyLine }
        else {
          LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            ForEach(model.products) { product in
              VStack(alignment: .leading, spacing: 8) {
                Text(product.title.isEmpty ? product.id : product.title).lineLimit(2)
                Text(iqd(product.price)).foregroundStyle(ocean)
              }.padding(10).frame(maxWidth: .infinity, alignment: .leading).background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
          }
        }
      }
    }
  }
  private var emptyLine: some View {
    Text("ھێشتا ھیچ کاڵایەک لێرە دانەنراوە.").foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .center).padding(.top, 24)
  }
  private func tickPlaceholder() {
    guard model.query.isEmpty, !suggestions.isEmpty else { return }
    let word = suggestions[wordIndex % suggestions.count]
    if typed.count < word.count { typed = String(word.prefix(typed.count + 1)) }
    else { wordIndex += 1; typed = "" }
  }
  private func iqd(_ value: Double) -> String {
    let f = NumberFormatter(); f.numberStyle = .decimal; f.maximumFractionDigits = 0
    return "\(f.string(from: NSNumber(value: value)) ?? "0") دینار"
  }
  private func laniFont(_ size: CGFloat) -> Font {
    _ = FontBootstrap.ensureRegistered
    if UIFont(name: "NRTReg", size: size) != nil { return .custom("NRTReg", size: size) }
    return .system(size: size, weight: .semibold)
  }
}
private struct LaniSpringButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.scaleEffect(configuration.isPressed ? 0.94 : 1).animation(.spring(response: 0.32, dampingFraction: 0.72), value: configuration.isPressed)
  }
}
private extension View {
  @ViewBuilder func laniChipGlass(active: Bool) -> some View {
    if active {
      if #available(iOS 26.0, *) { self.glassEffect(.regular, in: RoundedRectangle(cornerRadius: 20, style: .continuous)) }
      else { self.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous)) }
    } else { self }
  }
}
private struct LaniUIKitGlass: UIViewRepresentable {
  var radius: CGFloat
  func makeUIView(context: Context) -> UIVisualEffectView {
    let view = UIVisualEffectView(); view.clipsToBounds = true; view.backgroundColor = .clear; view.isUserInteractionEnabled = false
    if #available(iOS 26.0, *) { view.effect = UIGlassEffect(style: .regular) } else { view.effect = UIBlurEffect(style: .systemThinMaterial) }
    view.layer.cornerRadius = radius; view.layer.cornerCurve = .continuous; return view
  }
  func updateUIView(_ view: UIVisualEffectView, context: Context) { view.layer.cornerRadius = radius }
}
