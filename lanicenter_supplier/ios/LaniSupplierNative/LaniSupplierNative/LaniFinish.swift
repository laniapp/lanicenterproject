import SwiftUI
import UIKit

struct LaniSplashView: View {
  @EnvironmentObject private var model: LaniSupplierModel
  @State private var scale = 0.92

  var body: some View {
    ZStack {
      Color.white.ignoresSafeArea()
      Text("Lani Supplier")
        .font(.system(size: 34, weight: .bold))
        .foregroundStyle(LaniColor.emerald)
        .scaleEffect(scale)
    }
    .onAppear {
      withAnimation(.spring(response: 0.46, dampingFraction: 0.78)) {
        scale = 1
      }
      Task {
        try? await Task.sleep(nanoseconds: 460_000_000)
        if LaniSession.token()?.isEmpty != false {
          model.flow = "login"
        } else {
          model.flow = "hub"
          await model.loadHub()
        }
      }
    }
  }
}

final class LaniCaptureStore: ObservableObject {
  static let shared = LaniCaptureStore()
  @Published var front: UIImage?
  @Published var back: UIImage?
  @Published var selfie: UIImage?
  @Published var photos: [UIImage] = []
  @Published var cornerSource: UIImage?
}

struct LaniCategoryView: View {
  @EnvironmentObject private var model: LaniSupplierModel
  @State private var name = ""
  @State private var rows: [[String: Any]] = []
  @State private var errorKey = ""

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 8) {
        LaniBack(title: model.t("categories"))
        TextField(model.t("categories"), text: $name)
          .padding(12)
          .background(Color.white)
          .padding(.horizontal, 16)
        Button(model.t("saved")) { Task { await create() } }
          .buttonStyle(LaniEmeraldButtonStyle())
          .padding(.horizontal, 16)
          .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        if !errorKey.isEmpty { Text(model.t(errorKey)).padding(.horizontal, 16) }
        ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
          Text(laniString(row["nameCkb"]).isEmpty ? laniString(row["name"]) : laniString(row["nameCkb"]))
            .padding(.horizontal, 16)
        }
        if rows.isEmpty { Text(model.t("empty")).padding(.horizontal, 16) }
      }
    }
    .background(LaniColor.canvas)
    .task { await load() }
  }

  private func load() async {
    guard let token = LaniSession.token() else { return }
    if let json = try? await LaniApi.get("/api/categories", query: [:], token: token, lang: model.lang) {
      let list = (json as? [Any]) ?? ((json as? [String: Any])?["items"] as? [Any]) ?? []
      rows = list.compactMap { $0 as? [String: Any] }
    }
  }

  private func create() async {
    guard let token = LaniSession.token() else { return }
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty { return }
    do {
      _ = try await LaniApi.post(
        "/api/categories",
        body: [
          "name": trimmed,
          "nameEn": trimmed,
          "nameCkb": trimmed,
          "nameAr": trimmed,
          "skipAiLocalize": true,
        ],
        token: token,
        lang: model.lang
      )
      name = ""
      await load()
    } catch let error as LaniApiError {
      errorKey = error.key
    } catch {
      errorKey = "err_generic"
    }
  }
}

struct LaniSecurityView: View {
  @EnvironmentObject private var model: LaniSupplierModel
  @State private var current = ""
  @State private var nextPassword = ""
  @State private var sessions: [[String: Any]] = []
  @State private var passkeys: [[String: Any]] = []
  @State private var totpSecret = ""
  @State private var totpCode = ""
  @State private var errorKey = ""
  @State private var notice = ""

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 8) {
        LaniBack(title: model.t("account"))
        Text(model.t("change_password")).font(.system(size: 18, weight: .bold)).padding(.horizontal, 16)
        secureField(model.t("current_password"), $current)
        secureField(model.t("new_password"), $nextPassword)
        Button(model.t("saved")) { Task { await changePassword() } }
          .buttonStyle(LaniEmeraldButtonStyle())
          .padding(.horizontal, 16)
        Text(model.t("sessions")).font(.system(size: 18, weight: .bold)).padding(.horizontal, 16)
        ForEach(Array(sessions.enumerated()), id: \.offset) { _, row in
          Text(laniString(row["device"] ?? row["userAgent"] ?? row["id"]))
            .padding(.horizontal, 16)
        }
        Button(model.t("delete")) { Task { await revoke() } }
          .padding(.horizontal, 16)
        Text(model.t("passkey")).font(.system(size: 18, weight: .bold)).padding(.horizontal, 16)
        ForEach(Array(passkeys.enumerated()), id: \.offset) { _, row in
          HStack {
            Text(laniString(row["label"] ?? row["id"]))
            Spacer()
            Button(model.t("delete")) { Task { await deletePasskey(laniString(row["id"])) } }
              .foregroundStyle(LaniColor.danger)
          }
          .padding(.horizontal, 16)
        }
        Text("TOTP").font(.system(size: 18, weight: .bold)).padding(.horizontal, 16)
        if !totpSecret.isEmpty {
          Text(totpSecret).font(.system(size: 14, weight: .semibold)).padding(.horizontal, 16).textSelection(.enabled)
        }
        Button(model.t("saved")) { Task { await beginTotp() } }.padding(.horizontal, 16)
        secureField(model.t("otp_code"), $totpCode)
        Button(model.t("sign_in")) { Task { await confirmTotp() } }.padding(.horizontal, 16)
        Button(model.t("delete")) { Task { await disableTotp() } }.padding(.horizontal, 16)
        if !errorKey.isEmpty { Text(model.t(errorKey)).foregroundStyle(LaniColor.danger).padding(.horizontal, 16) }
        if !notice.isEmpty { Text(model.t(notice)).foregroundStyle(LaniColor.emerald).padding(.horizontal, 16) }
      }
    }
    .background(LaniColor.canvas)
    .task { await reload() }
  }

  private func secureField(_ label: String, _ text: Binding<String>) -> some View {
    SecureField(label, text: text)
      .padding(12)
      .background(Color.white)
      .padding(.horizontal, 16)
  }

  private func reload() async {
    guard let token = LaniSession.token() else { return }
    if let json = try? await LaniApi.get("/api/auth/sessions", query: [:], token: token, lang: model.lang),
      let map = json as? [String: Any] {
      var list = (map["sessions"] as? [Any] ?? []).compactMap { $0 as? [String: Any] }
      if let current = map["current"] as? [String: Any] { list.insert(current, at: 0) }
      sessions = list
    }
    if let json = try? await LaniApi.get("/api/auth/passkeys", query: [:], token: token, lang: model.lang),
      let map = json as? [String: Any] {
      passkeys = (map["passkeys"] as? [Any] ?? []).compactMap { $0 as? [String: Any] }
    }
  }

  private func changePassword() async {
    guard let token = LaniSession.token() else { return }
    do {
      _ = try await LaniApi.post(
        "/api/auth/change-password",
        body: ["currentPassword": current, "newPassword": nextPassword, "confirmPassword": nextPassword],
        token: token,
        lang: model.lang
      )
      current = ""
      nextPassword = ""
      notice = "saved"
    } catch let error as LaniApiError {
      errorKey = error.key
    } catch {
      errorKey = "err_generic"
    }
  }

  private func revoke() async {
    guard let token = LaniSession.token() else { return }
    do {
      _ = try await LaniApi.post("/api/auth/revoke-other-sessions", body: [:], token: token, lang: model.lang)
      await reload()
    } catch let error as LaniApiError {
      errorKey = error.key
    } catch {
      errorKey = "err_generic"
    }
  }

  private func deletePasskey(_ id: String) async {
    guard let token = LaniSession.token(), !id.isEmpty else { return }
    let encoded = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
    do {
      try await LaniApi.delete("/api/auth/passkeys/\(encoded)", token: token, lang: model.lang)
      await reload()
    } catch let error as LaniApiError {
      errorKey = error.key
    } catch {
      errorKey = "err_generic"
    }
  }

  private func beginTotp() async {
    guard let token = LaniSession.token() else { return }
    do {
      let json = try await LaniApi.post("/api/auth/totp/setup", body: [:], token: token, lang: model.lang)
      let map = json as? [String: Any] ?? [:]
      totpSecret = laniString(map["secret"])
      if totpSecret.isEmpty { totpSecret = laniString(map["otpauthUrl"]) }
    } catch let error as LaniApiError {
      errorKey = error.key
    } catch {
      errorKey = "err_generic"
    }
  }

  private func confirmTotp() async {
    guard let token = LaniSession.token() else { return }
    do {
      _ = try await LaniApi.post("/api/auth/totp/confirm", body: ["code": totpCode], token: token, lang: model.lang)
      totpCode = ""
      notice = "saved"
    } catch let error as LaniApiError {
      errorKey = error.key
    } catch {
      errorKey = "err_generic"
    }
  }

  private func disableTotp() async {
    guard let token = LaniSession.token() else { return }
    do {
      _ = try await LaniApi.post("/api/auth/totp/disable", body: ["code": totpCode], token: token, lang: model.lang)
      totpCode = ""
      notice = "saved"
    } catch let error as LaniApiError {
      errorKey = error.key
    } catch {
      errorKey = "err_generic"
    }
  }
}

struct LaniStaffStatusView: View {
  @EnvironmentObject private var model: LaniSupplierModel
  @State private var rows: [[String: Any]] = []
  @State private var reason = ""
  @State private var errorKey = ""

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 8) {
        LaniBack(title: model.t("staff"))
        TextField(model.t("counter_note"), text: $reason)
          .padding(12)
          .background(Color.white)
          .padding(.horizontal, 16)
        if !errorKey.isEmpty { Text(model.t(errorKey)).padding(.horizontal, 16) }
        ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
          VStack(alignment: .leading, spacing: 6) {
            Text(laniString(row["name"])).font(.system(size: 16, weight: .bold))
            Text(laniString(row["status"]).isEmpty ? "ACTIVE" : laniString(row["status"]))
              .foregroundStyle(LaniColor.emerald)
            HStack {
              Button(model.t("temp_ban_staff")) { Task { await act(row, "temp_ban") } }
              Button(model.t("ban_staff")) { Task { await act(row, "perm_ban") } }
              Button(model.t("reinstate_staff")) { Task { await act(row, "reinstate") } }
            }
            .foregroundStyle(LaniColor.emerald)
          }
          .padding(12)
          .frame(maxWidth: .infinity, alignment: .leading)
          .background(Color.white)
          .padding(.horizontal, 16)
        }
      }
    }
    .background(LaniColor.canvas)
    .task { await load() }
  }

  private func load() async {
    guard let token = LaniSession.token() else { return }
    if let json = try? await LaniApi.get("/api/admins", query: [:], token: token, lang: model.lang) {
      let list = (json as? [Any]) ?? ((json as? [String: Any])?["items"] as? [Any]) ?? []
      rows = list.compactMap { $0 as? [String: Any] }
    }
  }

  private func act(_ row: [String: Any], _ action: String) async {
    if action != "reinstate" && reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      errorKey = "err_generic"
      return
    }
    guard let token = LaniSession.token() else { return }
    let id = laniString(row["id"])
    let encoded = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
    var body: [String: Any] = ["action": action]
    if action != "reinstate" { body["reason"] = reason.trimmingCharacters(in: .whitespacesAndNewlines) }
    if action == "temp_ban" {
      body["bannedUntil"] = ISO8601DateFormatter().string(from: Date().addingTimeInterval(86400))
    }
    do {
      _ = try await LaniApi.post("/api/admins/\(encoded)/status", body: body, token: token, lang: model.lang)
      await load()
    } catch let error as LaniApiError {
      errorKey = error.key
    } catch {
      errorKey = "err_generic"
    }
  }
}

struct LaniProductPhotosView: View {
  @EnvironmentObject private var model: LaniSupplierModel
  @ObservedObject private var store = LaniCaptureStore.shared
  @State private var productId = ""
  @State private var showLibrary = false
  @State private var showCamera = false
  @State private var errorKey = ""
  @State private var notice = ""

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 8) {
        LaniBack(title: model.t("nav_products"))
        TextField(model.t("sku"), text: $productId)
          .padding(12)
          .background(Color.white)
          .padding(.horizontal, 16)
        Button(model.t("counter_scan")) { showCamera = true }.padding(.horizontal, 16)
        Button(model.t("saved")) { showLibrary = true }.padding(.horizontal, 16)
        if store.photos.isEmpty {
          Text(model.t("empty")).padding(.horizontal, 16)
        }
        ForEach(Array(store.photos.indices), id: \.self) { index in
          VStack(alignment: .leading) {
            Image(uiImage: store.photos[index])
              .resizable()
              .scaledToFit()
              .frame(maxHeight: 180)
            HStack {
              Button("90°") { store.photos[index] = laniRotate(store.photos[index]) }
              Button(model.t("delete")) { store.photos.remove(at: index) }
              Button("BG") { Task { await removeBg(index) } }
            }
            .foregroundStyle(LaniColor.emerald)
          }
          .padding(.horizontal, 16)
        }
        Button(model.t("saved")) { Task { await save() } }
          .buttonStyle(LaniEmeraldButtonStyle())
          .padding(.horizontal, 16)
          .disabled(productId.trimmingCharacters(in: .whitespaces).isEmpty || store.photos.isEmpty)
        if !errorKey.isEmpty { Text(model.t(errorKey)).padding(.horizontal, 16) }
        if !notice.isEmpty { Text(model.t(notice)).padding(.horizontal, 16) }
      }
    }
    .background(LaniColor.canvas)
    .sheet(isPresented: $showLibrary) {
      LaniImagePicker(camera: false, front: false) { image in
        store.photos.append(image)
        showLibrary = false
      }
    }
    .sheet(isPresented: $showCamera) {
      LaniImagePicker(camera: true, front: false) { image in
        store.photos.append(image)
        showCamera = false
      }
    }
  }

  private func removeBg(_ index: Int) async {
    guard let token = LaniSession.token(), let data = store.photos[index].jpegData(compressionQuality: 0.85) else { return }
    let payload = "data:image/jpeg;base64,\(data.base64EncodedString())"
    do {
      let json = try await LaniApi.post(
        "/api/admin/ai/enhance-product-image",
        body: ["mode": "bg-remove", "image": payload],
        token: token,
        lang: model.lang
      )
      let raw = laniString((json as? [String: Any])?["image"])
      if let image = laniImageFromDataUrl(raw) {
        store.photos[index] = image
      } else {
        errorKey = "err_generic"
      }
    } catch let error as LaniApiError {
      errorKey = error.key
    } catch {
      errorKey = "err_generic"
    }
  }

  private func save() async {
    guard let token = LaniSession.token() else { return }
    let urls = store.photos.compactMap { $0.jpegData(compressionQuality: 0.85) }.map {
      "data:image/jpeg;base64,\($0.base64EncodedString())"
    }
    if urls.isEmpty { return }
    let id = productId.trimmingCharacters(in: .whitespacesAndNewlines)
    let encoded = id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? id
    do {
      _ = try await LaniApi.put(
        "/api/products/\(encoded)",
        body: ["images": urls, "image": urls[0]],
        token: token,
        lang: model.lang
      )
      notice = "saved"
    } catch let error as LaniApiError {
      errorKey = error.key
    } catch {
      errorKey = "err_generic"
    }
  }
}

struct LaniKycCaptureView: View {
  @EnvironmentObject private var model: LaniSupplierModel
  @ObservedObject private var store = LaniCaptureStore.shared
  var kind: String
  var frontCamera: Bool
  @State private var showCamera = true
  @State private var errorKey = ""
  @State private var notice = ""

  var body: some View {
    let image = kind == "selfie" ? store.selfie : store.front
    VStack(alignment: .leading, spacing: 12) {
      LaniBack(title: model.t("kyc_title"))
      if let image {
        Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 280).padding(.horizontal, 16)
      } else {
        Text(model.t("empty")).padding(.horizontal, 16)
      }
      Button(model.t("saved")) { Task { await upload(image) } }
        .buttonStyle(LaniEmeraldButtonStyle())
        .padding(.horizontal, 16)
        .disabled(image == nil)
      if !errorKey.isEmpty { Text(model.t(errorKey)).padding(.horizontal, 16) }
      if !notice.isEmpty { Text(model.t(notice)).padding(.horizontal, 16) }
      Spacer()
    }
    .background(LaniColor.canvas)
    .sheet(isPresented: $showCamera) {
      LaniImagePicker(camera: true, front: frontCamera) { picked in
        if kind == "selfie" {
          store.selfie = picked
        } else {
          store.front = picked
        }
        showCamera = false
      }
    }
  }

  private func upload(_ image: UIImage?) async {
    guard let token = LaniSession.token(), let image, let data = image.jpegData(compressionQuality: 0.85) else { return }
    do {
      _ = try await LaniApi.post(
        "/api/seller/kyc/documents",
        body: [
          "kind": kind,
          "image": "data:image/jpeg;base64,\(data.base64EncodedString())",
          "cameraCapture": true,
          "captureSource": "camera",
          "clientQuality": "ok",
        ],
        token: token,
        lang: model.lang
      )
      notice = "saved"
    } catch let error as LaniApiError {
      errorKey = error.key
    } catch {
      errorKey = "err_generic"
    }
  }
}

struct LaniIdScanView: View {
  @EnvironmentObject private var model: LaniSupplierModel
  @ObservedObject private var store = LaniCaptureStore.shared
  @State private var side = "front"
  @State private var showCamera = false

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      LaniBack(title: model.t("kyc_title"))
      Text(side == "front" ? "front" : "back")
        .padding(.horizontal, 16)
        .foregroundStyle(LaniColor.ink2)
      if let image = side == "front" ? store.front : store.back {
        Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 220).padding(.horizontal, 16)
      } else {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .stroke(LaniColor.emerald, lineWidth: 2)
          .aspectRatio(85.6 / 53.98, contentMode: .fit)
          .padding(.horizontal, 24)
      }
      Button(model.t("counter_scan")) { showCamera = true }
        .buttonStyle(LaniEmeraldButtonStyle())
        .padding(.horizontal, 16)
      if store.front != nil {
        Button("back") {
          side = "back"
          showCamera = true
        }
        .padding(.horizontal, 16)
      }
      if store.front != nil && store.back != nil {
        Button(model.t("saved")) {
          store.cornerSource = store.front
          model.flow = "id-corners"
        }
        .buttonStyle(LaniEmeraldButtonStyle())
        .padding(.horizontal, 16)
      }
      Spacer()
    }
    .background(LaniColor.canvas)
    .sheet(isPresented: $showCamera) {
      LaniImagePicker(camera: true, front: false) { image in
        if side == "front" { store.front = image } else { store.back = image }
        showCamera = false
      }
    }
  }
}

struct LaniCornerView: View {
  @EnvironmentObject private var model: LaniSupplierModel
  @ObservedObject private var store = LaniCaptureStore.shared
  @State private var tl = CGPoint(x: 0.12, y: 0.18)
  @State private var tr = CGPoint(x: 0.88, y: 0.18)
  @State private var bl = CGPoint(x: 0.12, y: 0.82)
  @State private var br = CGPoint(x: 0.88, y: 0.82)

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      LaniBack(title: model.t("kyc_title"))
      if let image = store.cornerSource ?? store.front {
        GeometryReader { geo in
          ZStack {
            Image(uiImage: image).resizable().scaledToFit()
            corner($tl, geo.size)
            corner($tr, geo.size)
            corner($bl, geo.size)
            corner($br, geo.size)
          }
        }
        .frame(height: 320)
        .padding(.horizontal, 16)
        Button(model.t("saved")) {
          let cropped = laniCrop(image, tl: tl, tr: tr, bl: bl, br: br)
          store.front = cropped
          model.flow = "id-review"
        }
        .buttonStyle(LaniEmeraldButtonStyle())
        .padding(.horizontal, 16)
      } else {
        Text(model.t("empty")).padding(.horizontal, 16)
      }
      Spacer()
    }
    .background(LaniColor.canvas)
  }

  private func corner(_ point: Binding<CGPoint>, _ size: CGSize) -> some View {
    Circle()
      .fill(LaniColor.emerald)
      .frame(width: 22, height: 22)
      .position(x: point.wrappedValue.x * size.width, y: point.wrappedValue.y * size.height)
      .gesture(
        DragGesture().onChanged { value in
          point.wrappedValue = CGPoint(
            x: min(1, max(0, value.location.x / size.width)),
            y: min(1, max(0, value.location.y / size.height))
          )
        }
      )
  }
}

struct LaniIdReviewView: View {
  @EnvironmentObject private var model: LaniSupplierModel
  @ObservedObject private var store = LaniCaptureStore.shared
  @State private var notice = ""
  @State private var errorKey = ""

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        LaniBack(title: model.t("kyc_title"))
        reviewImage(store.front, "front")
        reviewImage(store.back, "back")
        reviewImage(store.selfie, "selfie")
        Button(model.t("saved")) { Task { await uploadAll() } }
          .buttonStyle(LaniEmeraldButtonStyle())
          .padding(.horizontal, 16)
          .disabled(store.front == nil && store.back == nil && store.selfie == nil)
        if !notice.isEmpty { Text(model.t(notice)).padding(.horizontal, 16) }
        if !errorKey.isEmpty { Text(model.t(errorKey)).padding(.horizontal, 16) }
      }
    }
    .background(LaniColor.canvas)
  }

  @ViewBuilder
  private func reviewImage(_ image: UIImage?, _ label: String) -> some View {
    if let image {
      VStack(alignment: .leading) {
        Text(label).foregroundStyle(LaniColor.ink2)
        Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 160)
      }
      .padding(.horizontal, 16)
    }
  }

  private func uploadAll() async {
    guard let token = LaniSession.token() else { return }
    let pairs: [(String, UIImage?)] = [("id_front", store.front), ("id_back", store.back), ("selfie", store.selfie)]
    do {
      for pair in pairs {
        guard let image = pair.1, let data = image.jpegData(compressionQuality: 0.85) else { continue }
        _ = try await LaniApi.post(
          "/api/seller/kyc/documents",
          body: [
            "kind": pair.0,
            "image": "data:image/jpeg;base64,\(data.base64EncodedString())",
            "cameraCapture": true,
            "captureSource": "camera",
            "clientQuality": "ok",
          ],
          token: token,
          lang: model.lang
        )
      }
      notice = "saved"
    } catch let error as LaniApiError {
      errorKey = error.key
    } catch {
      errorKey = "err_generic"
    }
  }
}

struct LaniImagePicker: UIViewControllerRepresentable {
  var camera: Bool
  var front: Bool
  var onImage: (UIImage) -> Void

  func makeCoordinator() -> Coordinator { Coordinator(onImage: onImage) }

  func makeUIViewController(context: Context) -> UIImagePickerController {
    let picker = UIImagePickerController()
    if camera && UIImagePickerController.isSourceTypeAvailable(.camera) {
      picker.sourceType = .camera
      picker.cameraDevice = front ? .front : .rear
    } else {
      picker.sourceType = .photoLibrary
    }
    picker.delegate = context.coordinator
    return picker
  }

  func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

  final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    var onImage: (UIImage) -> Void
    init(onImage: @escaping (UIImage) -> Void) { self.onImage = onImage }
    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
      if let image = info[.originalImage] as? UIImage { onImage(image) }
      picker.dismiss(animated: true)
    }
    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
      picker.dismiss(animated: true)
    }
  }
}

func laniRotate(_ image: UIImage) -> UIImage {
  let size = CGSize(width: image.size.height, height: image.size.width)
  let renderer = UIGraphicsImageRenderer(size: size)
  return renderer.image { ctx in
    ctx.cgContext.translateBy(x: size.width, y: 0)
    ctx.cgContext.rotate(by: .pi / 2)
    image.draw(in: CGRect(origin: .zero, size: image.size))
  }
}

func laniCrop(_ image: UIImage, tl: CGPoint, tr: CGPoint, bl: CGPoint, br: CGPoint) -> UIImage {
  let minX = min(tl.x, tr.x, bl.x, br.x)
  let maxX = max(tl.x, tr.x, bl.x, br.x)
  let minY = min(tl.y, tr.y, bl.y, br.y)
  let maxY = max(tl.y, tr.y, bl.y, br.y)
  let rect = CGRect(
    x: minX * image.size.width,
    y: minY * image.size.height,
    width: max(1, (maxX - minX) * image.size.width),
    height: max(1, (maxY - minY) * image.size.height)
  )
  guard let cg = image.cgImage?.cropping(to: rect) else { return image }
  return UIImage(cgImage: cg, scale: image.scale, orientation: image.imageOrientation)
}

func laniImageFromDataUrl(_ raw: String) -> UIImage? {
  let payload = raw.split(separator: ",").last.map(String.init) ?? raw
  guard let data = Data(base64Encoded: payload) else { return nil }
  return UIImage(data: data)
}
