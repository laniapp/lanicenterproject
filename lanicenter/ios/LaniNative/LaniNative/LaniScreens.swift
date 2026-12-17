import SwiftUI
import UIKit

struct LaniShellView: View {
  @State private var tab: LaniTab = .home

  var body: some View {
    TabView(selection: $tab) {
      NavigationStack { LaniHomeScreen() }
        .tabItem { Text("سەرەکی") }
        .tag(LaniTab.home)
      NavigationStack { LaniCategoriesScreen() }
        .tabItem { Text("جۆرەکان") }
        .tag(LaniTab.categories)
      NavigationStack { LaniBagScreen() }
        .tabItem { Text("سەبەتەکەم") }
        .tag(LaniTab.bag)
      NavigationStack { LaniProfileScreen() }
        .tabItem { Text("پڕۆفایل") }
        .tag(LaniTab.profile)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(LaniChrome.canvas.ignoresSafeArea())
  }
}

struct LaniTabBar: View {
  @Binding var tab: LaniTab

  var body: some View {
    HStack(spacing: 0) {
      item(.profile, "پڕۆفایل", "person")
      item(.bag, "سەبەتەکەم", "cart")
      item(.categories, "جۆرەکان", "square.grid.2x2")
      item(.home, "سەرەکی", "house")
    }
    .padding(.horizontal, 8)
    .padding(.vertical, 8)
    .background {
      LaniUIKitGlass(radius: 28)
    }
    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    .padding(.horizontal, 16)
    .padding(.bottom, 8)
    .background(LaniChrome.canvas)
  }

  private func item(_ value: LaniTab, _ title: String, _ symbol: String) -> some View {
    let selected = tab == value
    return Button {
      withAnimation(.spring(response: 0.38, dampingFraction: 0.78)) {
        tab = value
      }
    } label: {
      VStack(spacing: 4) {
        Image(systemName: selected ? "\(symbol).fill" : symbol)
          .font(.system(size: 18, weight: .semibold))
        Text(title)
          .font(.system(size: 11, weight: .semibold))
          .lineLimit(1)
      }
      .foregroundStyle(selected ? LaniChrome.ocean : Color.primary.opacity(0.72))
      .frame(maxWidth: .infinity)
      .padding(.vertical, 6)
      .background {
        if selected {
          Capsule().fill(LaniChrome.ocean.opacity(0.12))
        }
      }
    }
    .buttonStyle(LaniSpringButtonStyle())
  }
}

struct LaniHomeScreen: View {
  @State private var products: [LaniProduct] = []
  @State private var suppliers: [LaniSupplier] = []
  @State private var phase: Load = .loading
  @State private var vertical = "shop"
  @State private var showBell = false

  private let chips = [
    ("shop", "Lani"),
    ("cars", "ئۆتۆمبێل"),
    ("realEstate", "خانووبەرە"),
    ("marketplace", "بازاڕ"),
  ]

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        chipRow
        HStack(spacing: 8) {
          Button {
            showBell = true
          } label: {
            Image(systemName: "bell")
              .font(.system(size: 18, weight: .semibold))
              .foregroundStyle(Color.primary)
              .frame(width: 48, height: 48)
              .background { LaniUIKitGlass(radius: 24) }
              .clipShape(Circle())
          }
          .buttonStyle(LaniSpringButtonStyle())
          NavigationLink {
            LaniSearchScreen()
          } label: {
            LaniGlassSearchLabel(text: "بگەڕێ بۆ بەرھەم و براند")
          }
          .buttonStyle(LaniSpringButtonStyle())
        }
        Text("چی دەتەوێت بدۆزیتەوە؟")
          .font(.system(size: 16, weight: .semibold))
          .frame(maxWidth: .infinity, alignment: .center)
        feed
      }
      .padding(16)
    }
    .background(LaniChrome.canvas)
    .navigationTitle("Lani")
    .navigationBarTitleDisplayMode(.inline)
    .refreshable { await load() }
    .task { await load() }
    .sheet(isPresented: $showBell) {
      LaniNotice(title: "ئاگادارییەکان", message: "بچۆ ژوورەوە بۆ بینینی ھەژمارەکەت")
    }
  }

  private var chipRow: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 8) {
        ForEach(chips, id: \.0) { chip in
          let selected = vertical == chip.0
          Button {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) {
              vertical = chip.0
            }
          } label: {
            Text(chip.1)
              .font(.system(size: 15, weight: .semibold))
              .foregroundStyle(selected ? Color.white : Color.primary)
              .padding(.horizontal, 16)
              .padding(.vertical, 10)
              .background {
                if selected {
                  Capsule().fill(LaniChrome.ocean)
                } else if #available(iOS 26.0, *) {
                  Color.clear.glassEffect(
                    .regular,
                    in: RoundedRectangle(cornerRadius: 20, style: .continuous)
                  )
                } else {
                  RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(.ultraThinMaterial)
                }
              }
          }
          .buttonStyle(LaniSpringButtonStyle())
        }
      }
    }
  }

  @ViewBuilder
  private var feed: some View {
    if vertical != "shop" {
      Text("ئەم بەشە بەم زووانە بە تەواوی چالاک دەبێت، ئێستا دەتوانیت کاتالۆگی Lani بگەڕێیت.")
        .font(.system(size: 16, weight: .medium))
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 12)
    } else {
      switch phase {
      case .loading:
        LaniSkeleton()
      case .failed:
        LaniRetry(message: "نەتوانرا بەرھەمەکان باربکرێن.") { await load() }
      case .ready:
        if !suppliers.isEmpty {
          VStack(alignment: .leading, spacing: 8) {
            Text("فرۆشیارەکان")
              .font(.system(size: 20, weight: .bold))
            ScrollView(.horizontal, showsIndicators: false) {
              HStack(spacing: 12) {
                ForEach(suppliers) { shop in
                  NavigationLink {
                    LaniSupplierScreen(id: shop.id)
                  } label: {
                  VStack(alignment: .leading, spacing: 0) {
                    LaniRemoteImage(url: shop.imageURL, letter: shop.name)
                      .frame(height: 88)
                    VStack(alignment: .leading, spacing: 2) {
                      Text(shop.name).font(.system(size: 15, weight: .semibold))
                      Text("\(shop.productCount) بەرھەم")
                        .font(.system(size: 13, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                    }
                    .padding(10)
                  }
                  .frame(width: 148)
                  .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                  }
                }
              }
            }
          }
        }
        if products.isEmpty {
          Text("ھێشتا ھیچ کاڵایەک لێرە دانەنراوە.")
            .font(.system(size: 16, weight: .medium))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.top, 20)
        } else {
          LaniProductGrid(products: products)
        }
      }
    }
  }

  private func load() async {
    if phase != .ready { phase = .loading }
    do {
      async let page = LaniAPI.data(path: "api/storefront/products", query: [
        URLQueryItem(name: "page", value: "1"),
        URLQueryItem(name: "pageSize", value: "24"),
      ])
      async let discovery = LaniAPI.data(path: "api/storefront/discovery")
      let (productsBody, discoveryBody) = try await (page, discovery)
      products = LaniJSON.products(from: productsBody)
      suppliers = LaniJSON.suppliers(from: discoveryBody)
      phase = .ready
    } catch {
      phase = .failed
    }
  }
}

struct LaniSearchScreen: View {
  @State private var query = ""
  @State private var products: [LaniProduct] = []
  @State private var phase: Load = .ready
  @FocusState private var focused: Bool

  var body: some View {
    VStack(spacing: 12) {
      HStack(spacing: 10) {
        Image(systemName: "magnifyingglass")
          .foregroundStyle(.secondary)
        TextField("گەڕان", text: $query)
          .textFieldStyle(.plain)
          .focused($focused)
          .submitLabel(.search)
          .onSubmit { Task { await search() } }
      }
      .padding(.horizontal, 14)
      .frame(height: 48)
      .background { LaniUIKitGlass(radius: 24) }
      .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
      .padding(.horizontal, 16)
      Group {
        switch phase {
        case .loading:
          LaniSkeleton()
        case .failed:
          LaniRetry(message: "نەتوانرا بەرھەمەکان باربکرێن.") { await search() }
        case .ready:
          if query.trimmingCharacters(in: .whitespaces).isEmpty {
            Text("بگەڕێ بۆ بەرھەم و براند")
              .foregroundStyle(.secondary)
              .frame(maxWidth: .infinity, maxHeight: .infinity)
          } else if products.isEmpty {
            Text("ھیچ بەرھەمێک بۆ گەڕانەکەت نەدۆزرایەوە.")
              .foregroundStyle(.secondary)
              .frame(maxWidth: .infinity, maxHeight: .infinity)
          } else {
            ScrollView { LaniProductGrid(products: products).padding(16) }
          }
        }
      }
    }
    .background(LaniChrome.canvas)
    .navigationTitle("گەڕان")
    .navigationBarTitleDisplayMode(.inline)
    .onAppear { focused = true }
  }

  private func search() async {
    let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
    if q.isEmpty {
      products = []
      phase = .ready
      return
    }
    phase = .loading
    do {
      let body = try await LaniAPI.data(path: "api/storefront/products", query: [
        URLQueryItem(name: "q", value: q),
        URLQueryItem(name: "page", value: "1"),
        URLQueryItem(name: "pageSize", value: "24"),
      ])
      products = LaniJSON.products(from: body)
      phase = .ready
    } catch {
      phase = .failed
    }
  }
}

struct LaniCategoriesScreen: View {
  @State private var rows: [LaniCategory] = []
  @State private var phase: Load = .loading

  var body: some View {
    Group {
      switch phase {
      case .loading:
        LaniSkeleton()
      case .failed:
        LaniRetry(message: "نەتوانرا بەرھەمەکان باربکرێن.") { await load() }
      case .ready:
        if rows.isEmpty {
          Text("ھێشتا ھیچ کاڵایەک لێرە دانەنراوە.")
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
          List(rows) { row in
            NavigationLink(row.title) {
              LaniCategoryProductsScreen(category: row)
            }
          }
          .scrollContentBackground(.hidden)
        }
      }
    }
    .background(LaniChrome.canvas)
    .navigationTitle("پۆلەکان")
    .navigationBarTitleDisplayMode(.inline)
    .task { await load() }
  }

  private func load() async {
    phase = .loading
    do {
      let body = try await LaniAPI.data(path: "api/storefront/categories")
      rows = LaniJSON.categories(from: body)
      phase = .ready
    } catch {
      phase = .failed
    }
  }
}

struct LaniCategoryProductsScreen: View {
  let category: LaniCategory
  @State private var products: [LaniProduct] = []
  @State private var phase: Load = .loading

  var body: some View {
    Group {
      switch phase {
      case .loading:
        LaniSkeleton()
      case .failed:
        LaniRetry(message: "نەتوانرا بەرھەمەکان باربکرێن.") { await load() }
      case .ready:
        if products.isEmpty {
          Text("ھێشتا ھیچ کاڵایەک لێرە دانەنراوە.")
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
          ScrollView { LaniProductGrid(products: products).padding(16) }
        }
      }
    }
    .background(LaniChrome.canvas)
    .navigationTitle(category.title)
    .navigationBarTitleDisplayMode(.inline)
    .task { await load() }
  }

  private func load() async {
    do {
      let body = try await LaniAPI.data(path: "api/storefront/products", query: [
        URLQueryItem(name: "categoryId", value: category.id),
        URLQueryItem(name: "page", value: "1"),
        URLQueryItem(name: "pageSize", value: "24"),
      ])
      products = LaniJSON.products(from: body)
      phase = .ready
    } catch {
      phase = .failed
    }
  }
}

struct LaniProductScreen: View {
  let id: String
  @State private var product: LaniProduct?
  @State private var phase: Load = .loading

  var body: some View {
    Group {
      switch phase {
      case .loading:
        LaniSkeleton()
      case .failed:
        LaniRetry(message: "نەتوانرا بەرھەمەکان باربکرێن.") { await load() }
      case .ready:
        if let product {
          ScrollView {
            VStack(alignment: .leading, spacing: 12) {
              LaniRemoteImage(url: product.imageURL, letter: product.title)
                .frame(height: 240)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
              Text(product.title.isEmpty ? product.id : product.title)
                .font(.system(size: 22, weight: .bold))
              LaniPriceBlock(product: product)
              LaniWishButton(productId: product.id)
              if !product.summary.isEmpty {
                Text(product.summary)
                  .font(.system(size: 16))
                  .foregroundStyle(.secondary)
              }
            }
            .padding(16)
          }
        }
      }
    }
    .background(LaniChrome.canvas)
    .navigationBarTitleDisplayMode(.inline)
    .task { await load() }
  }

  private func load() async {
    do {
      let body = try await LaniAPI.data(path: "api/storefront/products/\(id)")
      product = LaniJSON.product(from: body)
      phase = product == nil ? .failed : .ready
    } catch {
      phase = .failed
    }
  }
}

struct LaniBagScreen: View {
  @State private var lines: [LaniCartLine] = []
  @State private var phase: BagPhase = .loading

  var body: some View {
    Group {
      switch phase {
      case .loading:
        LaniSkeleton()
      case .needsSignIn:
        Text("بچۆ ژوورەوە بۆ بینینی ھەژمارەکەت")
          .foregroundStyle(.secondary)
          .multilineTextAlignment(.center)
          .padding(24)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      case .failed:
        LaniRetry(message: "نەتوانرا بەرھەمەکان باربکرێن.") { await load() }
      case .ready:
        if lines.isEmpty {
          Text("سەبەتەی کڕینەکەت بەتاڵە")
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
          List {
            ForEach(lines) { line in
              LaniBagRow(line: line) { next in
                await setQuantity(line, next)
              }
            }
            NavigationLink("تەواوکردنی کڕین") { LaniCheckoutScreen() }
          }
          .scrollContentBackground(.hidden)
        }
      }
    }
    .background(LaniChrome.canvas)
    .navigationTitle("سەبەتەکەم")
    .navigationBarTitleDisplayMode(.inline)
    .task { await load() }
  }

  private func load() async {
    do {
      let body = try await LaniAPI.data(path: "api/storefront/cart")
      lines = LaniJSON.cart(from: body)
      phase = .ready
    } catch LaniAPIError.unauthorized {
      phase = .needsSignIn
    } catch {
      phase = .failed
    }
  }

  private func setQuantity(_ line: LaniCartLine, _ next: Int) async {
    var body: [String: Any] = ["productId": line.productId, "quantity": next]
    if !line.variantId.isEmpty { body["variantId"] = line.variantId }
    do {
      let response = try await LaniAPI.send(path: "api/storefront/cart", method: "PUT", body: body, auth: true)
      withAnimation(.spring(response: 0.35, dampingFraction: 0.78)) {
        lines = LaniJSON.cart(from: response)
      }
    } catch {
      phase = .failed
    }
  }
}

struct LaniBagRow: View {
  let line: LaniCartLine
  let change: (Int) async -> Void

  var body: some View {
    HStack {
      VStack(alignment: .leading, spacing: 4) {
        Text(line.title.isEmpty ? line.id : line.title)
        Text(LaniJSON.iqd(line.price))
          .font(.system(size: 14, weight: .semibold).monospacedDigit())
          .foregroundStyle(LaniChrome.ocean)
      }
      Spacer()
      Button { Task { await change(line.quantity - 1) } } label: { Image(systemName: "minus.circle") }
        .buttonStyle(LaniSpringButtonStyle())
      Text("\(line.quantity)").font(.system(size: 16, weight: .bold).monospacedDigit()).frame(minWidth: 24)
      Button { Task { await change(line.quantity + 1) } } label: { Image(systemName: "plus.circle") }
        .buttonStyle(LaniSpringButtonStyle())
    }
  }
}

struct LaniPriceBlock: View {
  let product: LaniProduct
  @State private var wholesale = false

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      if product.wholesalePrice != nil {
        Picker("نرخ", selection: $wholesale) {
          Text("نرخی تاک").tag(false)
          Text("نرخی کۆ").tag(true)
        }
        .pickerStyle(.segmented)
      }
      Text(LaniJSON.iqd(shown))
        .font(.system(size: 18, weight: .bold).monospacedDigit())
        .foregroundStyle(LaniChrome.ocean)
      Text("کۆگا: \(product.stock)")
        .font(.system(size: 14, weight: .semibold).monospacedDigit())
        .foregroundStyle(.secondary)
      ForEach(Array(product.tiers.enumerated()), id: \.offset) { _, tier in
        Text("لە \(tier.minQty) · \(LaniJSON.iqd(tier.unitPrice))")
          .font(.system(size: 14).monospacedDigit())
      }
    }
  }

  private var shown: Double {
    if wholesale, let wholesale = product.wholesalePrice { return wholesale }
    return product.price
  }
}

struct LaniProfileScreen: View {
  @State private var name: String?
  @State private var phase: BagPhase = .loading

  var body: some View {
    Group {
      switch phase {
      case .loading:
        LaniSkeleton()
      case .needsSignIn:
        ScrollView {
        VStack(spacing: 12) {
          Text("بەخێربێیت، میوان")
            .font(.system(size: 22, weight: .bold))
          Text("بچۆ ژوورەوە بۆ ھاوکاتکردنی داواکاری و لیستی دڵخواز")
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
          NavigationLink("چوونەژوورەوە") { LaniLoginScreen() }
          LaniMoreLinks()
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        }
      case .failed:
        LaniRetry(message: "نەتوانرا بەرھەمەکان باربکرێن.") { await load() }
      case .ready:
        ScrollView {
        VStack(spacing: 16) {
          Text(name ?? "Lani").font(.system(size: 22, weight: .bold))
          NavigationLink("داواکارییەکان") { LaniOrdersScreen() }
          LaniMoreLinks()
          Button("دەرچوون") {
            LaniSession.token = nil
            phase = .needsSignIn
          }
          .buttonStyle(LaniSpringButtonStyle())
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        }
      }
    }
    .background(LaniChrome.canvas)
    .navigationTitle("پڕۆفایل")
    .navigationBarTitleDisplayMode(.inline)
    .task { await load() }
  }

  private func load() async {
    do {
      let body = try await LaniAPI.data(path: "api/storefront/auth/me")
      name = LaniJSON.profileName(from: body)
      phase = .ready
    } catch LaniAPIError.unauthorized {
      phase = .needsSignIn
    } catch {
      phase = .failed
    }
  }
}

struct LaniProductGrid: View {
  let products: [LaniProduct]

  var body: some View {
    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
      ForEach(products) { product in
        NavigationLink {
          LaniProductScreen(id: product.id)
        } label: {
          VStack(alignment: .leading, spacing: 8) {
            LaniRemoteImage(url: product.imageURL, letter: product.title)
              .frame(height: 110)
              .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text(product.title.isEmpty ? product.id : product.title)
              .font(.system(size: 14, weight: .semibold))
              .foregroundStyle(Color.primary)
              .lineLimit(2)
            Text(LaniJSON.iqd(product.price))
              .font(.system(size: 14, weight: .bold).monospacedDigit())
              .foregroundStyle(LaniChrome.ocean)
          }
          .padding(10)
          .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(LaniSpringButtonStyle())
      }
    }
  }
}

struct LaniGlassSearchLabel: View {
  let text: String

  var body: some View {
    HStack(spacing: 10) {
      Image(systemName: "magnifyingglass")
        .foregroundStyle(.secondary)
      Text(text)
        .foregroundStyle(.secondary)
        .lineLimit(1)
      Spacer(minLength: 0)
    }
    .padding(.horizontal, 14)
    .frame(maxWidth: .infinity)
    .frame(height: 48)
    .background { LaniUIKitGlass(radius: 24) }
    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
  }
}

struct LaniRemoteImage: View {
  let url: URL?
  let letter: String

  var body: some View {
    ZStack {
      LaniChrome.ocean.opacity(0.12)
      if let url {
        AsyncImage(url: url) { phase in
          if case .success(let image) = phase {
            image.resizable().scaledToFill()
          } else {
            Text(String(letter.prefix(1)))
              .font(.system(size: 28, weight: .bold))
              .foregroundStyle(LaniChrome.ocean)
          }
        }
      } else {
        Text(String(letter.prefix(1)))
          .font(.system(size: 28, weight: .bold))
          .foregroundStyle(LaniChrome.ocean)
      }
    }
    .clipped()
  }
}

struct LaniSkeleton: View {
  var body: some View {
    VStack(spacing: 12) {
      ForEach(0 ..< 3, id: \.self) { _ in
        RoundedRectangle(cornerRadius: 16, style: .continuous)
          .fill(Color.white.opacity(0.8))
          .frame(height: 88)
      }
    }
    .padding(16)
    .redacted(reason: .placeholder)
  }
}

struct LaniRetry: View {
  let message: String
  let action: () async -> Void

  var body: some View {
    VStack(spacing: 12) {
      Text(message)
        .multilineTextAlignment(.center)
      Button("دووبارە ھەوڵبدەرەوە") {
        Task { await action() }
      }
      .buttonStyle(LaniSpringButtonStyle())
      .font(.system(size: 16, weight: .semibold))
      .foregroundStyle(.white)
      .padding(.horizontal, 18)
      .padding(.vertical, 12)
      .background(LaniChrome.ocean, in: Capsule())
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .padding(24)
  }
}

struct LaniNotice: View {
  let title: String
  let message: String

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(title).font(.system(size: 22, weight: .bold))
      Text(message).foregroundStyle(.secondary)
      Spacer()
    }
    .padding(20)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(LaniChrome.canvas)
  }
}

enum Load {
  case loading
  case ready
  case failed
}

private enum BagPhase {
  case loading
  case ready
  case needsSignIn
  case failed
}

struct LaniSpringButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed ? 0.94 : 1)
      .animation(.spring(response: 0.32, dampingFraction: 0.72), value: configuration.isPressed)
  }
}

private struct LaniUIKitGlass: UIViewRepresentable {
  var radius: CGFloat

  func makeUIView(context: Context) -> UIVisualEffectView {
    let view = UIVisualEffectView()
    view.clipsToBounds = true
    view.backgroundColor = .clear
    view.isUserInteractionEnabled = false
    paint(view)
    return view
  }

  func updateUIView(_ view: UIVisualEffectView, context: Context) {
    view.layer.cornerRadius = radius
    view.layer.cornerCurve = .continuous
    paint(view)
  }

  private func paint(_ view: UIVisualEffectView) {
    if #available(iOS 26.0, *) {
      view.effect = UIGlassEffect(style: .regular)
    } else {
      view.effect = UIBlurEffect(style: .systemThinMaterial)
    }
  }
}
