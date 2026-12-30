import SwiftUI
import UIKit

private enum Page {
  case loading
  case failed
  case signedOut
  case ready
}

struct LaniMoreLinks: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      NavigationLink("ئۆفەرەکان") { LaniDealsHost() }
      NavigationLink("دڵخوازەکان") { LaniWishlistScreen() }
      NavigationLink("شوێنکەوتن") { LaniFollowingScreen() }
      NavigationLink("خەڵاتی Lani") { LaniLoyaltyScreen() }
      NavigationLink("جزدان") { LaniWalletScreen() }
      NavigationLink("ناونیشانە پاشەکەوتکراوەکان") { LaniAddressesScreen() }
      NavigationLink("دەستکاری ھەژمار") { LaniEditProfileScreen() }
      NavigationLink("ئاگادارییەکان") { LaniNotificationsScreen() }
      NavigationLink("یاریدەدەر") { LaniAiScreen() }
      NavigationLink("شار") { LaniCityScreen() }
      NavigationLink("ڕێکخستنەکان") { LaniSettingsGate() }
      NavigationLink("پشتگیری") { LaniSupportChatView() }
      NavigationLink("یاسا و پاراستنی نھێنی") { LaniLegalScreen() }
      NavigationLink("ڕاپۆرتی کێشە") { LaniBugScreen() }
    }
    .font(.system(size: 17, weight: .semibold))
    .foregroundStyle(LaniChrome.ocean)
  }
}

struct LaniWishButton: View {
  let productId: String
  @State private var wished = false
  @State private var note = ""

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Button(wished ? "سڕینەوە لە دڵخوازەکان" : "زیادکردن بۆ دڵخوازەکان") {
        Task { await toggle() }
      }
      .buttonStyle(LaniSpringButtonStyle())
      if !note.isEmpty {
        Text(note).font(.system(size: 14)).foregroundStyle(.secondary)
      }
    }
  }

  private func toggle() async {
    do {
      let body = try await LaniAPI.send(
        path: "api/storefront/wishlist/toggle",
        method: "POST",
        body: ["productId": productId],
        auth: true
      )
      wished = ((body as? [String: Any])?["wished"] as? Bool) == true
      note = ""
    } catch LaniAPIError.unauthorized {
      note = "بچۆ ژوورەوە بۆ بینینی ھەژمارەکەت"
    } catch {
      note = "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە."
    }
  }
}

struct LaniStoredDealsScreen: View {
  @State private var rows: [DealRow] = []
  @State private var page: Page = .loading

  var body: some View {
    Group {
      switch page {
      case .loading:
        LaniSkeleton()
      case .failed:
        LaniRetry(message: "نەتوانرا بەرھەمەکان باربکرێن.") { await load() }
      case .signedOut, .ready:
        if rows.isEmpty {
          Text("لە ئێستادا ھیچ داشکاندنێک بەردەست نییە")
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
        } else {
          ScrollView {
            VStack(alignment: .leading, spacing: 12) {
              ForEach(rows) { row in
                VStack(alignment: .leading, spacing: 4) {
                  NavigationLink {
                    LaniProductScreen(id: row.product.id)
                  } label: {
                    HStack {
                      LaniRemoteImage(url: row.product.imageURL, letter: row.product.title).frame(width: 72, height: 72)
                      VStack(alignment: .leading, spacing: 4) {
                        Text(row.product.title.isEmpty ? row.product.id : row.product.title)
                          .font(.system(size: 16, weight: .semibold))
                          .foregroundStyle(.primary)
                        Text(LaniJSON.iqd(row.product.price))
                          .font(.system(size: 15, weight: .bold).monospacedDigit())
                          .foregroundStyle(LaniChrome.ocean)
                        if row.discount > 0 {
                          Text("\(row.discount)%")
                            .font(.system(size: 13, weight: .semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                        }
                      }
                      Spacer()
                    }
                  }
                  .buttonStyle(LaniSpringButtonStyle())
                }
                .padding(10)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
              }
            }
            .padding(16)
          }
        }
      }
    }
    .background(LaniChrome.canvas)
    .navigationTitle("ئۆفەرەکان")
    .navigationBarTitleDisplayMode(.inline)
    .task { await load() }
  }

  private func load() async {
    do {
      let body = try await LaniAPI.data(path: "api/storefront/deals")
      let list = ((body as? [String: Any])?["products"] as? [Any]) ?? []
      rows = list.compactMap { row in
        guard let product = LaniJSON.product(from: row) else { return nil }
        let pct = ((row as? [String: Any])?["discountPercent"] as? NSNumber)?.intValue ?? 0
        return DealRow(product: product, discount: pct)
      }
      page = .ready
    } catch {
      page = .failed
    }
  }
}

struct LaniStoredWishlistScreen: View {
  @State private var products: [LaniProduct] = []
  @State private var page: Page = .loading

  var body: some View {
    Group {
      switch page {
      case .loading:
        LaniSkeleton()
      case .failed:
        LaniRetry(message: "نەتوانرا بەرھەمەکان باربکرێن.") { await load() }
      case .signedOut:
        Text("بچۆ ژوورەوە بۆ بینینی ھەژمارەکەت").foregroundStyle(.secondary).padding(16)
      case .ready:
        if products.isEmpty {
          Text("ھیچ بەرھەمێک لە دڵخوازەکان نییە.\nپەنجە بنێ بە ئایکۆنی دڵ لەسەر ھەر بەرھەمێک بۆ پاشەکەوتکردنی لێرە.")
            .foregroundStyle(.secondary)
            .padding(16)
        } else {
          List(products) { product in
            VStack(alignment: .leading, spacing: 6) {
              NavigationLink(product.title.isEmpty ? product.id : product.title) {
                LaniProductScreen(id: product.id)
              }
              Text(LaniJSON.iqd(product.price))
                .font(.system(size: 14, weight: .semibold).monospacedDigit())
                .foregroundStyle(LaniChrome.ocean)
              Button("سڕینەوە لە دڵخوازەکان") {
                Task { await toggle(product.id) }
              }
              .buttonStyle(LaniSpringButtonStyle())
            }
          }
        }
      }
    }
    .background(LaniChrome.canvas)
    .navigationTitle("دڵخوازەکان")
    .navigationBarTitleDisplayMode(.inline)
    .task { await load() }
  }

  private func load() async {
    do {
      let body = try await LaniAPI.data(path: "api/storefront/wishlist")
      let items = ((body as? [String: Any])?["items"] as? [Any]) ?? []
      let rows: [Any] = items.compactMap { row in
        let map = row as? [String: Any]
        return map?["product"] ?? row
      }
      products = LaniJSON.products(from: ["items": rows])
      page = .ready
    } catch LaniAPIError.unauthorized {
      page = .signedOut
    } catch {
      page = .failed
    }
  }

  private func toggle(_ id: String) async {
    do {
      _ = try await LaniAPI.send(
        path: "api/storefront/wishlist/toggle",
        method: "POST",
        body: ["productId": id],
        auth: true
      )
      await load()
    } catch LaniAPIError.unauthorized {
      page = .signedOut
    } catch {
      page = .failed
    }
  }
}

struct LaniSupplierScreen: View {
  let id: String
  @State private var name = ""
  @State private var followers = 0
  @State private var rating: Double?
  @State private var following = false
  @State private var products: [LaniProduct] = []
  @State private var page: Page = .loading
  @State private var note = ""

  var body: some View {
    Group {
      switch page {
      case .loading:
        LaniSkeleton()
      case .failed:
        LaniRetry(message: "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە.") { await load() }
      case .signedOut, .ready:
        ScrollView {
          VStack(alignment: .leading, spacing: 12) {
            Text(name.isEmpty ? "Lani" : name).font(.system(size: 22, weight: .bold))
            Text("\(followers) شوێنکەوتوو")
              .font(.system(size: 14, weight: .medium).monospacedDigit())
              .foregroundStyle(.secondary)
            if let rating {
              Text(String(format: "%.1f", rating))
                .font(.system(size: 14, weight: .semibold).monospacedDigit())
            }
            Button(following ? "لابردنی شوێنکەوتن" : "شوێن بکەوە") {
              Task { await save() }
            }
            .buttonStyle(LaniSpringButtonStyle())
            if !note.isEmpty { Text(note).foregroundStyle(.secondary) }
            if products.isEmpty {
              Text("ھێشتا ھیچ کاڵایەک لێرە دانەنراوە.").foregroundStyle(.secondary)
            } else {
              LaniProductGrid(products: products)
            }
          }
          .padding(16)
          .frame(maxWidth: .infinity, alignment: .leading)
        }
      }
    }
    .background(LaniChrome.canvas)
    .navigationTitle("فرۆشیار")
    .navigationBarTitleDisplayMode(.inline)
    .task { await load() }
  }

  private func load() async {
    do {
      let body = try await LaniAPI.data(path: "api/storefront/suppliers/\(id)")
      let supplier = (body as? [String: Any])?["supplier"] as? [String: Any] ?? [:]
      let named = [supplier["nameCkb"], supplier["name"], supplier["nameAr"], supplier["nameEn"]]
        .compactMap { $0 as? String }
        .first { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
      name = named ?? "Lani"
      followers = (supplier["followerCount"] as? NSNumber)?.intValue ?? 0
      if let value = supplier["ratingAvg"] as? NSNumber { rating = value.doubleValue }
      following = (supplier["following"] as? Bool) == true
      products = LaniJSON.products(from: body)
      page = .ready
    } catch {
      page = .failed
    }
  }

  private func save() async {
    do {
      _ = try await LaniAPI.send(
        path: "api/storefront/suppliers/\(id)/save",
        method: following ? "DELETE" : "POST",
        body: nil,
        auth: true
      )
      following.toggle()
      note = ""
      await load()
    } catch LaniAPIError.unauthorized {
      note = "بچۆ ژوورەوە بۆ بینینی ھەژمارەکەت"
    } catch {
      note = "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە."
    }
  }
}

struct LaniFollowingScreen: View {
  @State private var shops: [LaniSupplier] = []
  @State private var products: [LaniProduct] = []
  @State private var page: Page = .loading

  var body: some View {
    Group {
      switch page {
      case .loading:
        LaniSkeleton()
      case .failed:
        LaniRetry(message: "نەتوانرا بەرھەمەکان باربکرێن.") { await load() }
      case .signedOut:
        Text("بچۆ ژوورەوە بۆ بینینی ھەژمارەکەت").foregroundStyle(.secondary).padding(16)
      case .ready:
        if shops.isEmpty && products.isEmpty {
          Text("ھێشتا شوێنی ھیچ فرۆشیارێکت نەکەوتووە.\nپەڕەی فرۆشیار بکەرەوە و شوێنی بکەوە.")
            .foregroundStyle(.secondary)
            .padding(16)
        } else {
          ScrollView {
            VStack(alignment: .leading, spacing: 12) {
              ForEach(shops) { shop in
                NavigationLink(shop.name) { LaniSupplierScreen(id: shop.id) }
                  .font(.system(size: 17, weight: .semibold))
              }
              LaniProductGrid(products: products)
            }
            .padding(16)
          }
        }
      }
    }
    .background(LaniChrome.canvas)
    .navigationTitle("شوێنکەوتن")
    .navigationBarTitleDisplayMode(.inline)
    .task { await load() }
  }

  private func load() async {
    do {
      let saved = try await LaniAPI.data(path: "api/storefront/suppliers/saved")
      let feed = try await LaniAPI.data(path: "api/storefront/suppliers/saved/feed")
      shops = LaniJSON.suppliers(from: saved)
      products = LaniJSON.products(from: feed)
      page = .ready
    } catch LaniAPIError.unauthorized {
      page = .signedOut
    } catch {
      page = .failed
    }
  }
}

struct LaniStoredLoyaltyScreen: View {
  @State private var tier = ""
  @State private var points = 0
  @State private var preview = 0
  @State private var page: Page = .loading

  var body: some View {
    Group {
      switch page {
      case .loading:
        LaniSkeleton()
      case .failed:
        LaniRetry(message: "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە.") { await load() }
      case .signedOut:
        Text("بچۆ ژوورەوە بۆ بینینی ھەژمارەکەت").foregroundStyle(.secondary).padding(16)
      case .ready:
        VStack(alignment: .leading, spacing: 10) {
          Text("ئاست: \(tierLabel(tier))").font(.system(size: 22, weight: .bold))
          Text("\(points) خاڵ").font(.system(size: 16, weight: .semibold).monospacedDigit())
          if points == 0 {
            Text("چۆن خاڵ بەدەست بھێنیت").font(.system(size: 15, weight: .bold))
            Text("دوای تەواوبوونی داواکاری خاڵ وەردەگریت. ئاستی بەرزتر ڕێژەی باشتر دەدات. خاڵەکان دوای سەرکەوتنی پارەدان دەردەکەون.")
              .foregroundStyle(.secondary)
          }
          Text("خاڵ لەسەر ئەم سەبەتە").font(.system(size: 15, weight: .semibold))
          Text("نزیکەی \(preview) خاڵ").font(.system(size: 15).monospacedDigit())
          Text("خاڵ لە دوای تەواوبوونی داواکاری. ئاستەکان ڕێژەی باشتر دەکەنەوە.")
            .foregroundStyle(.secondary)
          Spacer()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
      }
    }
    .background(LaniChrome.canvas)
    .navigationTitle("خەڵاتی Lani")
    .navigationBarTitleDisplayMode(.inline)
    .task { await load() }
  }

  private func load() async {
    do {
      let cart = try? await LaniAPI.data(path: "api/storefront/cart")
      let total = cartTotal(cart)
      let loyalty = try await LaniAPI.data(path: "api/storefront/loyalty")
      let earn = try await LaniAPI.data(
        path: "api/storefront/loyalty/earn-preview",
        query: [URLQueryItem(name: "cartTotal", value: String(total))]
      )
      let row = (loyalty as? [String: Any])?["loyalty"] as? [String: Any] ?? (loyalty as? [String: Any] ?? [:])
      tier = (row["tier"] as? String) ?? "BRONZE"
      points = (row["points"] as? NSNumber)?.intValue ?? (row["balance"] as? NSNumber)?.intValue ?? 0
      preview = ((earn as? [String: Any])?["pointsPreview"] as? NSNumber)?.intValue ?? 0
      page = .ready
    } catch LaniAPIError.unauthorized {
      page = .signedOut
    } catch {
      page = .failed
    }
  }
}

struct LaniWalletScreen: View {
  @State private var balance: Double = 0
  @State private var entries: [[String: Any]] = []
  @State private var page: Page = .loading
  @State private var amount = ""
  @State private var method = "FIB"
  @State private var note = ""

  var body: some View {
    Group {
      switch page {
      case .loading:
        LaniSkeleton()
      case .failed:
        LaniRetry(message: "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە.") { await load() }
      case .signedOut:
        Text("بچۆ ژوورەوە بۆ بینینی ھەژمارەکەت").foregroundStyle(.secondary).padding(16)
      case .ready:
        ScrollView {
          VStack(alignment: .leading, spacing: 12) {
            Text("باڵانس").foregroundStyle(.secondary)
            Text(LaniJSON.iqd(balance)).font(.system(size: 32, weight: .bold).monospacedDigit())
            TextField("بڕ بە IQD", text: $amount).keyboardType(.numberPad)
              .padding(12)
              .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            HStack {
              ForEach(["FIB", "FASTPAY", "ZAIN", "QI", "ASIAPAY"], id: \.self) { id in
                Button(id) { method = id }
                  .font(.system(size: 12, weight: .semibold))
                  .padding(.horizontal, 8)
                  .padding(.vertical, 6)
                  .background(method == id ? LaniChrome.ocean : Color.white, in: Capsule())
                  .foregroundStyle(method == id ? Color.white : Color.primary)
              }
            }
            Button("پارە بخەرە ناو") { Task { await topUp() } }
              .buttonStyle(LaniSpringButtonStyle())
            if !note.isEmpty { Text(note).foregroundStyle(.secondary) }
            Text("جوڵەکان").font(.system(size: 17, weight: .bold))
            if entries.isEmpty {
              Text("ھێشتا ھیچ جوڵەیەک نییە. دەتوانیت پارە بخەیتە ناو جزدانەکە.")
                .foregroundStyle(.secondary)
            } else {
              ForEach(Array(entries.enumerated()), id: \.offset) { _, row in
                let direction = (row["direction"] as? String) == "credit" ? "+" : "−"
                let money = (row["amountIqd"] as? NSNumber)?.doubleValue ?? 0
                Text("\(row["provider"] as? String ?? "") · \(direction)\(LaniJSON.iqd(money))")
                  .font(.system(size: 15, weight: .medium).monospacedDigit())
                let stamp = row["createdAt"] as? String ?? ""
                let extra = row["note"] as? String ?? ""
                if !stamp.isEmpty || !extra.isEmpty {
                  Text([stamp, extra].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                }
              }
            }
          }
          .padding(16)
          .frame(maxWidth: .infinity, alignment: .leading)
        }
      }
    }
    .background(LaniChrome.canvas)
    .navigationTitle("جزدان")
    .navigationBarTitleDisplayMode(.inline)
    .task { await load() }
  }

  private func load() async {
    do {
      let body = try await LaniAPI.data(path: "api/storefront/wallet")
      let obj = body as? [String: Any] ?? [:]
      balance = (obj["balanceIqd"] as? NSNumber)?.doubleValue ?? 0
      entries = (obj["entries"] as? [Any])?.compactMap { $0 as? [String: Any] } ?? []
      page = .ready
    } catch LaniAPIError.unauthorized {
      page = .signedOut
    } catch {
      page = .failed
    }
  }

  private func topUp() async {
    let iqd = Int(amount) ?? 0
    if iqd < 1000 || iqd > 20_000_000 {
      note = "بڕ بە IQD"
      return
    }
    do {
      let body = try await LaniAPI.send(
        path: "api/storefront/wallet/topup",
        method: "POST",
        body: ["amountIqd": iqd, "paymentMethod": method],
        auth: true
      )
      let top = (body as? [String: Any])?["topup"] as? [String: Any] ?? [:]
      let payment = top["payment"] as? [String: Any] ?? [:]
      let raw = (payment["payUrl"] as? String) ?? (payment["personalAppLink"] as? String) ?? ""
      if let url = URL(string: raw), url.scheme != nil {
        await UIApplication.shared.open(url)
      }
      let id = top["id"] as? String ?? ""
      if id.isEmpty {
        note = "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە."
        return
      }
      note = "چاوەڕوانی پارەدان"
      for _ in 0 ..< 12 {
        try await Task.sleep(nanoseconds: 2_000_000_000)
        let status = try await LaniAPI.data(path: "api/storefront/wallet/topup/\(id)")
        let row = (status as? [String: Any])?["topup"] as? [String: Any] ?? [:]
        let pay = row["paymentStatus"] as? String ?? ""
        if pay == "PAID" {
          note = "پارەکە گەیشت"
          await load()
          return
        }
        if pay == "FAILED" || pay == "EXPIRED" {
          note = "پارەدانەکە نەکرا یان کاتەکەی بەسەرچوو. سەبەتەکەت وەک خۆی ماوەتەوە."
          return
        }
      }
    } catch LaniAPIError.unauthorized {
      page = .signedOut
    } catch {
      note = "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە."
    }
  }
}

struct LaniStoredAddressesScreen: View {
  @State private var rows: [[String: Any]] = []
  @State private var page: Page = .loading
  @State private var adding = false
  @State private var fullName = ""
  @State private var phone = ""
  @State private var governorate = "Sulaymaniyah"
  @State private var district = ""
  @State private var landmark = ""
  @State private var pinLat: Double?
  @State private var pinLng: Double?
  @State private var note = ""

  var body: some View {
    Group {
      switch page {
      case .loading:
        LaniSkeleton()
      case .failed:
        LaniRetry(message: "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە.") { await load() }
      case .signedOut:
        Text("بچۆ ژوورەوە بۆ بینینی ھەژمارەکەت").foregroundStyle(.secondary).padding(16)
      case .ready:
        ScrollView {
          VStack(alignment: .leading, spacing: 12) {
            Button("زیادکردنی ناونیشان") { adding.toggle() }
              .buttonStyle(LaniSpringButtonStyle())
            if adding {
              TextField("ناوی تەواو", text: $fullName).textFieldStyle(.roundedBorder)
              TextField("ژمارەی مۆبایل", text: $phone).textFieldStyle(.roundedBorder)
              Picker("شار", selection: $governorate) {
                ForEach(LaniCity.all) { city in
                  Text(city.ckb).tag(city.en)
                }
              }
              TextField("قەزا / ناوچە", text: $district).textFieldStyle(.roundedBorder)
              TextField("نیشانە / تێبینی ناونیشان", text: $landmark).textFieldStyle(.roundedBorder)
              LaniPinMap(latitude: $pinLat, longitude: $pinLng)
              Button("پاشەکەوتکردنی ناونیشان") { Task { await save() } }
                .buttonStyle(LaniSpringButtonStyle())
            }
            if !note.isEmpty { Text(note).foregroundStyle(.secondary) }
            if rows.isEmpty {
              Text("ھیچ ناونیشانێکی پاشەکەوتکراو نییە").foregroundStyle(.secondary)
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
              VStack(alignment: .leading, spacing: 4) {
                Text(row["fullName"] as? String ?? "")
                Text(row["phone"] as? String ?? "").font(.system(.body, design: .monospaced))
                Text("\(row["governorate"] as? String ?? "") · \(row["district"] as? String ?? "")")
                  .foregroundStyle(.secondary)
                Text(row["landmark"] as? String ?? "").foregroundStyle(.secondary)
                if let id = row["id"] as? String, !id.isEmpty {
                  Button("سڕینەوە") { Task { await remove(id) } }
                    .buttonStyle(LaniSpringButtonStyle())
                }
              }
              .padding(12)
              .frame(maxWidth: .infinity, alignment: .leading)
              .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
          }
          .padding(16)
        }
      }
    }
    .background(LaniChrome.canvas)
    .navigationTitle("ناونیشانە پاشەکەوتکراوەکان")
    .navigationBarTitleDisplayMode(.inline)
    .task { await load() }
  }

  private func load() async {
    do {
      let body = try await LaniAPI.data(path: "api/storefront/addresses")
      rows = ((body as? [String: Any])?["items"] as? [Any])?.compactMap { $0 as? [String: Any] } ?? []
      page = .ready
    } catch LaniAPIError.unauthorized {
      page = .signedOut
    } catch {
      page = .failed
    }
  }

  private func save() async {
    if fullName.trimmingCharacters(in: .whitespaces).count < 2 ||
      phone.trimmingCharacters(in: .whitespaces).count < 2 ||
      district.trimmingCharacters(in: .whitespaces).count < 2 ||
      landmark.trimmingCharacters(in: .whitespaces).count < 2 {
      note = "پێویستە"
      return
    }
    do {
      var payload: [String: Any] = [
        "fullName": fullName.trimmingCharacters(in: .whitespaces),
        "phone": phone.trimmingCharacters(in: .whitespaces),
        "governorate": governorate,
        "district": district.trimmingCharacters(in: .whitespaces),
        "landmark": landmark.trimmingCharacters(in: .whitespaces),
        "isDefault": false,
      ]
      if let pinLat, let pinLng {
        payload["latitude"] = pinLat
        payload["longitude"] = pinLng
      }
      _ = try await LaniAPI.send(
        path: "api/storefront/addresses",
        method: "POST",
        body: payload,
        auth: true
      )
      note = "ناونیشان پاشەکەوت کرا"
      adding = false
      await load()
    } catch LaniAPIError.unauthorized {
      page = .signedOut
    } catch {
      note = "ناونیشان پاشەکەوت نەبوو. داواکاری ھەر جێبەجێ دەبێت."
    }
  }

  private func remove(_ id: String) async {
    do {
      _ = try await LaniAPI.send(path: "api/storefront/addresses/\(id)", method: "DELETE", body: nil, auth: true)
      await load()
    } catch {
      note = "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە."
    }
  }
}

struct LaniEditProfileScreen: View {
  @State private var name = ""
  @State private var email = ""
  @State private var phone = ""
  @State private var currentPassword = ""
  @State private var newPassword = ""
  @State private var confirmPassword = ""
  @State private var page: Page = .loading
  @State private var note = ""

  var body: some View {
    Group {
      switch page {
      case .loading:
        LaniSkeleton()
      case .failed:
        LaniRetry(message: "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە.") { await load() }
      case .signedOut:
        Text("بچۆ ژوورەوە بۆ بینینی ھەژمارەکەت").foregroundStyle(.secondary).padding(16)
      case .ready:
        VStack(alignment: .leading, spacing: 12) {
          TextField("ناوی تەواو", text: $name).textFieldStyle(.roundedBorder)
          TextField("ئیمەیڵ", text: $email).textFieldStyle(.roundedBorder).keyboardType(.emailAddress)
          TextField("ژمارەی مۆبایل", text: $phone).textFieldStyle(.roundedBorder)
          LaniAvatarButton(name: name, email: email, phone: phone) { note = $0 }
          SecureField("وشەی نھێنی ئێستا", text: $currentPassword).textFieldStyle(.roundedBorder)
          SecureField("وشەی نھێنی نوێ", text: $newPassword).textFieldStyle(.roundedBorder)
          SecureField("پشتڕاستکردنەوەی وشەی نھێنی نوێ", text: $confirmPassword).textFieldStyle(.roundedBorder)
          Button("پاشەکەوتکردنی پڕۆفایل") { Task { await save() } }
            .buttonStyle(LaniSpringButtonStyle())
          if !note.isEmpty { Text(note).foregroundStyle(.secondary) }
          Spacer()
        }
        .padding(16)
      }
    }
    .background(LaniChrome.canvas)
    .navigationTitle("دەستکاری ھەژمار")
    .navigationBarTitleDisplayMode(.inline)
    .task { await load() }
  }

  private func load() async {
    do {
      let body = try await LaniAPI.data(path: "api/storefront/auth/me")
      let buyer = (body as? [String: Any])?["buyer"] as? [String: Any] ?? [:]
      name = buyer["name"] as? String ?? ""
      email = buyer["email"] as? String ?? ""
      phone = buyer["phone"] as? String ?? ""
      page = .ready
    } catch LaniAPIError.unauthorized {
      page = .signedOut
    } catch {
      page = .failed
    }
  }

  private func save() async {
    if name.trimmingCharacters(in: .whitespaces).count < 2 {
      note = "پێویستە"
      return
    }
    let nextPassword = newPassword.trimmingCharacters(in: .whitespaces)
    if !nextPassword.isEmpty {
      if currentPassword.trimmingCharacters(in: .whitespaces).isEmpty {
        note = "وشەی نھێنی ئێستا"
        return
      }
      let hasLetter = nextPassword.range(of: "[A-Za-z]", options: .regularExpression) != nil
      let hasDigit = nextPassword.range(of: "[0-9]", options: .regularExpression) != nil
      if nextPassword.count < 8 || !hasLetter || !hasDigit {
        note = "وشەی نھێنی دەبێت لانیکەم 8 پیت بێت و پیت و ژمارە لەخۆبگرێت."
        return
      }
      if nextPassword != confirmPassword {
        note = "وشە نھێنییەکان یەکسان نین."
        return
      }
    }
    do {
      var payload: [String: Any] = [
        "name": name.trimmingCharacters(in: .whitespaces),
        "email": email.trimmingCharacters(in: .whitespaces),
        "phone": phone.trimmingCharacters(in: .whitespaces),
      ]
      if !nextPassword.isEmpty {
        payload["password"] = nextPassword
        payload["currentPassword"] = currentPassword
      }
      let body = try await LaniAPI.send(
        path: "api/storefront/auth/me",
        method: "PATCH",
        body: payload,
        auth: true
      )
      if ((body as? [String: Any])?["buyer"] as? [String: Any]) != nil {
        note = "پڕۆفایل پاشەکەوت کرا"
      } else {
        note = "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە."
      }
    } catch LaniAPIError.unauthorized {
      page = .signedOut
    } catch {
      note = "ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە."
    }
  }
}

struct LaniNotesScreen: View {
  @State private var rows: [(String, String)] = []
  @State private var page: Page = .loading

  var body: some View {
    Group {
      switch page {
      case .loading:
        LaniSkeleton()
      case .failed:
        VStack(spacing: 12) {
          Text("پەیوەندیت بە ئینتەرنێتەوە نییە. دوای پەیوەستبوونەوە دووبارە ھەوڵبدەرەوە.")
          Button("دووبارە ھەوڵبدەرەوە") { Task { await load() } }
            .buttonStyle(LaniSpringButtonStyle())
        }
        .padding(16)
      case .signedOut:
        Text("بچۆ ژوورەوە بۆ بینینی ھەژمارەکەت").foregroundStyle(.secondary).padding(16)
      case .ready:
        if rows.isEmpty {
          Text("ھیچ ئاگادارییەک نییە. نوێکردنەوەی داواکاری لێرە دەردەکەوێت.")
            .foregroundStyle(.secondary)
            .padding(16)
        } else {
          List(rows, id: \.0) { row in
            NavigationLink {
              LaniOrderScreen(id: row.0)
            } label: {
              VStack(alignment: .leading) {
                Text(row.0).font(.system(.body, design: .monospaced))
                Text(row.1).foregroundStyle(.secondary)
              }
            }
          }
        }
      }
    }
    .background(LaniChrome.canvas)
    .navigationTitle("ئاگادارییەکان")
    .navigationBarTitleDisplayMode(.inline)
    .task { await load() }
  }

  private func load() async {
    do {
      let body = try await LaniAPI.data(path: "api/storefront/orders")
      let list = ((body as? [String: Any])?["items"] as? [Any]) ?? ((body as? [String: Any])?["orders"] as? [Any]) ?? []
      rows = list.compactMap { row in
        guard let obj = row as? [String: Any] else { return nil }
        let id = (obj["id"] as? String) ?? (obj["orderId"] as? String) ?? ""
        if id.isEmpty { return nil }
        return (id, obj["status"] as? String ?? "")
      }
      page = .ready
    } catch LaniAPIError.unauthorized {
      page = .signedOut
    } catch {
      page = .failed
    }
  }
}

struct LaniAiScreen: View {
  @State private var draft = ""
  @State private var lines: [(String, String)] = []
  @State private var productIds: [String] = []
  @State private var openCheckout = false
  @State private var note = ""
  @State private var sending = false

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      if lines.isEmpty {
        Text("ھەر پرسیارێک دەربارەی کڕین…").foregroundStyle(.secondary)
      }
      ScrollView {
        VStack(alignment: .leading, spacing: 8) {
          ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
            Text(line.0).font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
            Text(line.1)
          }
          ForEach(productIds, id: \.self) { id in
            NavigationLink("کردنەوەی بەرھەم") { LaniProductScreen(id: id) }
          }
          if openCheckout {
            NavigationLink("تەواوکردنی کڕین") { LaniCheckoutScreen() }
          }
        }
      }
      TextField("ھەر پرسیارێک دەربارەی کڕین…", text: $draft).textFieldStyle(.roundedBorder)
      if !note.isEmpty { Text(note).foregroundStyle(.secondary) }
      Button("ناردن") { Task { await send() } }
        .buttonStyle(LaniSpringButtonStyle())
        .disabled(sending)
    }
    .padding(16)
    .background(LaniChrome.canvas)
    .navigationTitle("Lani")
    .navigationBarTitleDisplayMode(.inline)
  }

  private func send() async {
    let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
    if text.isEmpty || sending { return }
    sending = true
    note = ""
    let history: [[String: String]] = lines.map { ["role": $0.0 == "Lani" ? "assistant" : "user", "content": $0.1] }
    do {
      let body = try await LaniAPI.send(
        path: "api/storefront/ai-chat",
        method: "POST",
        body: ["message": text, "locale": "ckb", "history": history],
        auth: true
      )
      let reply = ((body as? [String: Any])?["reply"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
      lines.append(("تۆ", text))
      draft = ""
      if reply.isEmpty {
        note = "نەمتوانی وەڵام بنووسم. دووبارە ھەوڵبدەرەوە یان گەڕان بکەرەوە."
      } else {
        lines.append(("Lani", reply))
      }
      productIds = ((body as? [String: Any])?["productIds"] as? [String]) ?? []
      openCheckout = ((body as? [String: Any])?["openCheckout"] as? Bool) == true
    } catch LaniAPIError.unauthorized {
      note = "بۆ یاریدەدەری زیرەک بچۆ ژوورەوە"
    } catch {
      note = "نەمتوانی وەڵام بنووسم. دووبارە ھەوڵبدەرەوە یان گەڕان بکەرەوە."
    }
    sending = false
  }
}

struct LaniStoredSettingsScreen: View {
  @AppStorage("flutter.sysLang") private var lang = ""

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        Text("زمان").font(.system(size: 15, weight: .bold))
        language("کوردی", "ckb")
        language("بادینی", "bad")
        language("العربية", "ar")
        language("English", "en")
        NavigationLink("یاسا و پاراستنی نھێنی") { LaniLegalScreen() }
        NavigationLink("ڕاپۆرتی کێشە") { LaniBugScreen() }
        NavigationLink("ناونیشانە پاشەکەوتکراوەکان") { LaniAddressesScreen() }
        NavigationLink("شار") { LaniCityScreen() }
      }
      .font(.system(size: 17, weight: .semibold))
      .padding(16)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .background(LaniChrome.canvas)
    .navigationTitle("ڕێکخستنەکان")
    .navigationBarTitleDisplayMode(.inline)
  }

  private func language(_ title: String, _ code: String) -> some View {
    Button(title) { lang = code }
      .buttonStyle(LaniSpringButtonStyle())
      .foregroundStyle(lang == code ? LaniChrome.ocean : Color.primary)
  }
}

struct LaniLegalScreen: View {
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Text("سیاسەتی پاراستنی نھێنی").font(.system(size: 18, weight: .bold))
        Text("Lani زانیاری کڕیار (ناو، مۆبایل، ناونیشان، داواکاری) تەنھا بۆ جێبەجێکردن، گەیاندن و پشتگیری بەکاردەھێنێت. زانیارییەکان بە ھیچ جۆرێک نافرۆشرێن؛ ھاوبەشانی پارەدان و گەیاندن تەنھا ئەوە وەردەگرن کە پێویستە.")
        Text("مەرجەکانی بەکارھێنان").font(.system(size: 18, weight: .bold))
        Text("بە بەکارھێنانی ئەپەکە، تۆ لەگەڵ مەرجەکانی کڕین، نرخی IQD، ڕێساکانی کەمترین بڕی داواکاری (MOQ) و سیاسەتی گەیاندن ڕازیت. پارەدان لە ڕێگەی پارەدان بە کاش لە کاتی گەیاندن یان جزدانە عێراقییەکان (FIB، FastPay، ZainCash، Qi) ئەنجام دەدرێت کاتێک کارا بن.")
      }
      .padding(16)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .background(LaniChrome.canvas)
    .navigationTitle("یاسا و پاراستنی نھێنی")
    .navigationBarTitleDisplayMode(.inline)
  }
}

struct LaniBugScreen: View {
  @State private var message = ""
  @State private var category = "other"
  @State private var note = ""
  @State private var sending = false

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Text("کێشەکە بە زمانی خۆت بنووسە. پوختەی ئینگلیزی دەنێردرێت بۆ Lani OPS.")
          .foregroundStyle(.secondary)
        ForEach(
          [("otp", "کۆدی چوونەژوورەوە"), ("crash", "داخستنی خۆکار"), ("ui", "شاشە"), ("payment", "پارەدان"), ("ai", "یاریدەدەر"), ("other", "ھیتر")],
          id: \.0
        ) { row in
          Button(row.1) { category = row.0 }
            .buttonStyle(LaniSpringButtonStyle())
            .foregroundStyle(category == row.0 ? LaniChrome.ocean : Color.primary)
        }
        TextField("چی ڕوویدا؟", text: $message, axis: .vertical).textFieldStyle(.roundedBorder)
        if !note.isEmpty { Text(note).foregroundStyle(.secondary) }
        Button("ناردنی ڕاپۆرت") { Task { await send() } }
          .buttonStyle(LaniSpringButtonStyle())
          .disabled(sending)
      }
      .padding(16)
    }
    .background(LaniChrome.canvas)
    .navigationTitle("ڕاپۆرتی کێشە")
    .navigationBarTitleDisplayMode(.inline)
  }

  private func send() async {
    let text = message.trimmingCharacters(in: .whitespacesAndNewlines)
    if text.isEmpty {
      note = "سەرەتا کورتە باسێک بنووسە."
      return
    }
    sending = true
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    do {
      let body = try await LaniAPI.send(
        path: "api/storefront/ops/tickets",
        method: "POST",
        body: [
          "category": category,
          "originalText": text,
          "locale": "ckb",
          "breadcrumbs": [String](),
          "appVersion": version,
          "platform": "ios",
        ],
        auth: true
      )
      let id = (body as? [String: Any])?["ticketId"] as? String ?? ""
      note = id.isEmpty ? "ڕاپۆرت نێردرا. سوپاس." : "ڕاپۆرت نێردرا (\(id)). سوپاس."
    } catch LaniAPIError.unauthorized {
      note = "بچۆ ژوورەوە، پاشان ڕاپۆرتەکە بنێرە."
    } catch {
      note = "ڕاپۆرت نەنێردرا. دووبارە ھەوڵ بدە."
    }
    sending = false
  }
}

private struct DealRow: Identifiable {
  let product: LaniProduct
  let discount: Int
  var id: String { product.id }
}

private func tierLabel(_ raw: String) -> String {
  switch raw.uppercased() {
  case "BRONZE": return "برۆنز"
  case "SILVER": return "زیو"
  case "GOLD": return "زێڕ"
  case "PLATINUM": return "پلاتین"
  default: return raw
  }
}

private func cartTotal(_ body: Any?) -> Double {
  guard let obj = body as? [String: Any] else { return 0 }
  if let subtotal = obj["subtotal"] as? NSNumber { return subtotal.doubleValue }
  let items = obj["items"] as? [Any] ?? []
  return items.reduce(0) { sum, row in
    guard let map = row as? [String: Any] else { return sum }
    let price = (map["price"] as? NSNumber)?.doubleValue ?? (map["unitPrice"] as? NSNumber)?.doubleValue ?? 0
    let qty = (map["quantity"] as? NSNumber)?.doubleValue ?? 1
    return sum + price * qty
  }
}
