@preconcurrency import CoreLocation
import Darwin
import SwiftUI
import UIKit

// Buyer address book. Fields and routes match lanicenter/lib/services/address_service.dart
// and lanicenter/lib/screens/addresses_screen.dart.
// GET/POST /api/storefront/addresses
// DELETE /api/storefront/addresses/:id

struct LaniAddressesScreen: View {
  var onBack: (() -> Void)? = nil

  @Environment(\.dismiss) private var dismiss
  @State private var page: AddressPage = .list
  @State private var items: [SavedAddress] = []
  @State private var loading = true
  @State private var draft = AddressDraft()
  @State private var saving = false
  @State private var deletingId: String?
  @State private var toast: String?
  @State private var toastIsError = false
  @State private var toastToken = 0

  private var lang: AddressLang { AddressLang.current }
  private var copy: AddressCopy { AddressCopy(lang) }

  var body: some View {
    ZStack {
      LaniChrome.canvas.ignoresSafeArea()
      switch page {
      case .list:
        listPage
      case .editor:
        editorPage
      case .pin:
        AddressPinPage(
          copy: copy,
          latitude: draft.latitude,
          longitude: draft.longitude,
          onCancel: { page = .editor },
          onPicked: applyPin
        )
      }
      if let toast {
        VStack {
          Spacer()
          Text(toast)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(toastIsError ? AddressPalette.danger : Color.black)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(16)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: Color.black.opacity(0.04), radius: 4, y: 2)
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .transition(.opacity)
      }
    }
    .environment(\.layoutDirection, lang.rtl ? .rightToLeft : .leftToRight)
    .task { await reload() }
  }

  private var listPage: some View {
    VStack(spacing: 0) {
      AddressBar(title: copy.t("saved_addresses"), back: copy.t("back")) {
        if let onBack { onBack() } else { dismiss() }
      }
      if loading {
        VStack(spacing: 12) {
          ForEach(0 ..< 3, id: \.self) { _ in
            RoundedRectangle(cornerRadius: 16, style: .continuous)
              .fill(AddressPalette.shimmer)
              .frame(height: 88)
          }
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
      } else if items.isEmpty {
        VStack(spacing: 16) {
          AddressPinBadge()
          Text(copy.t("no_saved_addresses"))
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(Color.black)
            .multilineTextAlignment(.center)
          AddressPrimaryButton(title: copy.t("add_address"), systemImage: "mappin.and.ellipse", enabled: true) {
            openEditor(nil)
          }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        ScrollView {
          VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, address in
              AddressRow(
                copy: copy,
                address: address,
                deleting: deletingId == address.id,
                onOpen: { openEditor(address) },
                onDelete: { Task { await remove(address) } }
              )
              if index < items.count - 1 {
                Rectangle().fill(AddressPalette.line).frame(height: 1).padding(.horizontal, 14)
              }
            }
          }
          .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
          .shadow(color: Color.black.opacity(0.04), radius: 4, y: 2)
          .padding(16)
        }
        AddressPrimaryButton(title: copy.t("add_address"), systemImage: "mappin.and.ellipse", enabled: true) {
          openEditor(nil)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 16)
      }
    }
  }

  private var editorPage: some View {
    VStack(spacing: 0) {
      AddressBar(title: draft.id.isEmpty ? copy.t("add_address") : copy.t("edit_address"), back: copy.t("back")) {
        page = .list
      }
      ScrollView {
        VStack(alignment: .leading, spacing: 12) {
          Text(draft.id.isEmpty ? copy.t("add_address") : copy.t("edit_address"))
            .font(.system(size: 18, weight: .black))
            .foregroundStyle(LaniChrome.ocean)
            .frame(maxWidth: .infinity, alignment: .leading)
          AddressField(label: copy.t("full_name"), hint: copy.t("full_name"), text: $draft.fullName, tabular: false)
          AddressPhoneField(copy: copy, text: $draft.phone, error: draft.phoneError)
          AddressField(label: copy.t("governorate"), hint: copy.t("governorate"), text: $draft.governorate, tabular: false)
          AddressField(label: copy.t("district"), hint: copy.t("district"), text: $draft.district, tabular: false)
          AddressField(label: copy.t("landmark"), hint: copy.t("landmark"), text: $draft.landmark, tabular: false)
          if let point = draft.point {
            AddressMapBox(markerLat: point.lat, markerLng: point.lng, zoom: 15, centerPin: false, interactive: false, accuracy: nil)
              .frame(height: 140)
              .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
          }
          Button {
            page = .pin
          } label: {
            Text(draft.point == nil ? copy.t("pin_on_map") : copy.t("edit_map_pin"))
              .font(.system(size: 16, weight: .semibold))
              .foregroundStyle(LaniChrome.ocean)
              .frame(maxWidth: .infinity)
              .frame(height: 48)
              .background(Color.white, in: Capsule())
              .shadow(color: Color.black.opacity(0.04), radius: 4, y: 2)
          }
          .buttonStyle(AddressPressStyle())
          Button {
            draft.isDefault.toggle()
          } label: {
            HStack(spacing: 12) {
              Text(copy.t("set_default_address"))
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.black)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
              AddressSwitch(on: draft.isDefault)
            }
          }
          .buttonStyle(AddressPressStyle())
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 16)
      }
      .scrollDismissesKeyboard(.interactively)
      AddressPrimaryButton(title: copy.t("save_address"), systemImage: "checkmark", enabled: !saving) {
        Task { await save() }
      }
      .padding(.horizontal, 20)
      .padding(.top, 8)
      .padding(.bottom, 16)
    }
  }

  private func openEditor(_ address: SavedAddress?) {
    draft = AddressDraft(address)
    page = .editor
  }

  private func applyPin(lat: Double, lng: Double, governorate: String?, district: String?, landmark: String?) {
    draft.latitude = lat
    draft.longitude = lng
    if let governorate, !governorate.isEmpty {
      draft.governorate = localizeGovernorate(governorate, lang)
    }
    if let district, !district.isEmpty { draft.district = district }
    if let landmark, !landmark.isEmpty { draft.landmark = landmark }
    page = .editor
  }

  private func reload() async {
    loading = true
    let next = await AddressAPI.load()
    if Task.isCancelled { return }
    items = next
    loading = false
  }

  private func save() async {
    if saving { return }
    draft.phoneError = nil
    if let phoneError = draft.phoneValidation(copy) {
      draft.phoneError = phoneError
      return
    }
    if let message = draft.fieldValidation(copy) {
      show(message, error: true)
      return
    }
    saving = true
    UISelectionFeedbackGenerator().selectionChanged()
    do {
      _ = try await AddressAPI.upsert(draft.model())
      page = .list
      show(copy.t("address_saved"), error: false)
      await reload()
    } catch let problem as AddressProblem {
      show(problem.message, error: true)
    } catch {
      show(copy.t("err_generic"), error: true)
    }
    saving = false
  }

  private func remove(_ address: SavedAddress) async {
    if deletingId != nil { return }
    deletingId = address.id
    do {
      try await AddressAPI.delete(id: address.id)
      await reload()
    } catch let problem as AddressProblem {
      show(problem.message, error: true)
    } catch {
      show(copy.t("err_generic"), error: true)
    }
    deletingId = nil
  }

  private func show(_ text: String, error: Bool) {
    toast = text
    toastIsError = error
    toastToken += 1
    let token = toastToken
    Task {
      try? await Task.sleep(nanoseconds: 2_600_000_000)
      if toastToken == token { toast = nil }
    }
  }
}

private enum AddressPage {
  case list
  case editor
  case pin
}

private enum AddressPalette {
  static let danger = Color(red: 220 / 255, green: 38 / 255, blue: 38 / 255)
  static let ink2 = Color(red: 60 / 255, green: 60 / 255, blue: 67 / 255)
  static let muted = Color(red: 60 / 255, green: 60 / 255, blue: 67 / 255).opacity(0.6)
  static let soft = Color(red: 239 / 255, green: 246 / 255, blue: 255 / 255)
  static let shimmer = Color(red: 216 / 255, green: 216 / 255, blue: 222 / 255)
  static let line = Color(red: 60 / 255, green: 60 / 255, blue: 67 / 255).opacity(0.29)
  static let switchOff = Color(red: 229 / 255, green: 229 / 255, blue: 234 / 255)
}

private struct AddressPressStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed ? 0.96 : 1)
      .animation(.spring(response: 0.32, dampingFraction: 0.72), value: configuration.isPressed)
  }
}

private struct AddressBar: View {
  let title: String
  let back: String
  let onBack: () -> Void

  var body: some View {
    HStack(spacing: 8) {
      Button(action: onBack) {
        Image(systemName: "chevron.backward")
          .font(.system(size: 18, weight: .semibold))
          .foregroundStyle(LaniChrome.ocean)
          .frame(width: 44, height: 44)
      }
      .buttonStyle(AddressPressStyle())
      .accessibilityLabel(back)
      Text(title)
        .font(.system(size: 17, weight: .semibold))
        .foregroundStyle(Color.black)
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(.horizontal, 8)
    .padding(.top, 8)
  }
}

private struct AddressPrimaryButton: View {
  let title: String
  let systemImage: String
  let enabled: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 8) {
        Image(systemName: systemImage)
        Text(title).font(.system(size: 16, weight: .semibold))
      }
      .foregroundStyle(Color.white)
      .frame(maxWidth: .infinity)
      .frame(height: 48)
      .background(LaniChrome.ocean.opacity(enabled ? 1 : 0.45), in: Capsule())
    }
    .buttonStyle(AddressPressStyle())
    .disabled(!enabled)
  }
}

private struct AddressPinBadge: View {
  var body: some View {
    Image(systemName: "mappin")
      .font(.system(size: 22, weight: .semibold))
      .foregroundStyle(LaniChrome.ocean)
      .frame(width: 44, height: 44)
      .background(AddressPalette.soft, in: Circle())
      .shadow(color: Color.black.opacity(0.04), radius: 4, y: 2)
  }
}

private struct AddressSwitch: View {
  let on: Bool

  var body: some View {
    ZStack(alignment: on ? .trailing : .leading) {
      Capsule().fill(on ? LaniChrome.ocean : AddressPalette.switchOff)
      Circle().fill(Color.white).padding(2).frame(width: 27, height: 27)
    }
    .frame(width: 51, height: 31)
    .environment(\.layoutDirection, .leftToRight)
    .animation(.spring(response: 0.32, dampingFraction: 0.72), value: on)
  }
}

private struct AddressField: View {
  let label: String
  let hint: String
  @Binding var text: String
  let tabular: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(label)
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(AddressPalette.ink2)
      TextField("", text: $text, prompt: Text(hint).foregroundStyle(AddressPalette.muted))
        .font(tabular ? .system(size: 16, weight: .medium).monospacedDigit() : .system(size: 16, weight: .medium))
        .foregroundStyle(Color.black)
        .padding(.horizontal, 12)
        .frame(height: 48)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .shadow(color: Color.black.opacity(0.04), radius: 4, y: 2)
    }
  }
}

private struct AddressPhoneField: View {
  let copy: AddressCopy
  @Binding var text: String
  let error: String?

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text(copy.t("phone"))
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(AddressPalette.ink2)
      HStack(spacing: 8) {
        Text("IQ")
          .font(.system(size: 14, weight: .bold))
          .foregroundStyle(Color.black)
        Text("+964")
          .font(.system(size: 14, weight: .bold).monospacedDigit())
          .foregroundStyle(Color.black)
        TextField("", text: $text, prompt: Text("770 123 4567").foregroundStyle(AddressPalette.muted))
          .keyboardType(.phonePad)
          .textContentType(.telephoneNumber)
          .autocorrectionDisabled()
          .font(.system(size: 16, weight: .medium).monospacedDigit())
          .foregroundStyle(Color.black)
          .onChange(of: text) { _, next in
            let grouped = groupIq(next)
            if grouped != next { text = grouped }
          }
      }
      .padding(.horizontal, 12)
      .frame(height: 48)
      .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
      .shadow(color: Color.black.opacity(0.04), radius: 4, y: 2)
      .environment(\.layoutDirection, .leftToRight)
      if let error {
        Text(error)
          .font(.system(size: 12, weight: .semibold))
          .foregroundStyle(AddressPalette.danger)
      }
    }
  }
}

private struct AddressRow: View {
  let copy: AddressCopy
  let address: SavedAddress
  let deleting: Bool
  let onOpen: () -> Void
  let onDelete: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(alignment: .center, spacing: 12) {
        Button(action: onOpen) {
          HStack(alignment: .center, spacing: 12) {
            AddressPinBadge()
            VStack(alignment: .leading, spacing: 4) {
              Text(address.fullName)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.black)
                .multilineTextAlignment(.leading)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
              subtitle
                .foregroundStyle(AddressPalette.muted)
                .multilineTextAlignment(.leading)
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
              if address.isDefault {
                Text(copy.t("set_default_address"))
                  .font(.system(size: 11, weight: .semibold))
                  .foregroundStyle(LaniChrome.ocean)
                  .padding(.horizontal, 8)
                  .padding(.vertical, 4)
                  .background(AddressPalette.soft, in: Capsule())
              }
            }
          }
        }
        .buttonStyle(AddressPressStyle())
        Button(action: onOpen) {
          Image(systemName: "pencil")
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(AddressPalette.ink2)
            .frame(width: 44, height: 44)
        }
        .buttonStyle(AddressPressStyle())
        .accessibilityLabel(copy.t("edit_address"))
        Button(action: onDelete) {
          Image(systemName: "trash")
            .font(.system(size: 18, weight: .semibold))
            .foregroundStyle(AddressPalette.danger.opacity(deleting ? 0.45 : 1))
            .frame(width: 44, height: 44)
        }
        .buttonStyle(AddressPressStyle())
        .disabled(deleting)
        .accessibilityLabel(copy.t("delete_address"))
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 10)
      if let point = address.point {
        AddressMapBox(markerLat: point.lat, markerLng: point.lng, zoom: 15, centerPin: false, interactive: true, accuracy: nil)
          .frame(height: 160)
          .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
          .padding(.horizontal, 14)
          .padding(.bottom, 10)
      }
    }
  }

  private var subtitle: Text {
    Text(address.phone).font(.system(size: 13).monospacedDigit())
      + Text(" · \(address.governorate) · \(address.district) · \(address.landmark)").font(.system(size: 13))
  }
}

private struct AddressMapBox: View {
  let markerLat: Double
  let markerLng: Double
  let zoom: Int
  let centerPin: Bool
  let interactive: Bool
  let accuracy: Double?
  var onReady: () -> Void = {}
  var onFailed: () -> Void = {}
  var onMove: (Double, Double, Int) -> Void = { _, _, _ in }

  @State private var generation = 0
  @State private var phase: AddressMapPhase = .loading

  var body: some View {
    ZStack {
      AddressMapRepresentable(
        markerLat: markerLat,
        markerLng: markerLng,
        zoom: zoom,
        centerPin: centerPin,
        interactive: interactive,
        accuracy: accuracy,
        generation: generation,
        onReady: {
          phase = .ready
          onReady()
        },
        onFailed: {
          phase = .failed
          onFailed()
        },
        onMove: onMove
      )
      Text("© OpenStreetMap contributors")
        .font(.system(size: 10, weight: .medium))
        .foregroundStyle(AddressPalette.ink2)
        .padding(6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
      if phase == .loading {
        ZStack {
          LaniChrome.canvas.opacity(0.72)
          VStack(spacing: 12) {
            ProgressView().tint(LaniChrome.ocean)
            Text(AddressCopy(AddressLang.current).t("map_loading"))
              .font(.system(size: 14, weight: .medium))
              .foregroundStyle(Color.black)
          }
        }
      }
      if phase == .failed {
        ZStack {
          LaniChrome.canvas.opacity(0.92)
          VStack(spacing: 12) {
            Image(systemName: "map")
              .font(.system(size: 28, weight: .semibold))
              .foregroundStyle(AddressPalette.danger)
            Text(AddressCopy(AddressLang.current).t("map_failed"))
              .font(.system(size: 15, weight: .semibold))
              .foregroundStyle(Color.black)
              .multilineTextAlignment(.center)
            AddressPrimaryButton(title: AddressCopy(AddressLang.current).t("retry"), systemImage: "arrow.clockwise", enabled: true) {
              phase = .loading
              generation += 1
            }
            .frame(maxWidth: 220)
          }
          .padding(16)
        }
      }
    }
    .environment(\.layoutDirection, .leftToRight)
  }
}

private enum AddressMapPhase {
  case loading
  case ready
  case failed
}

private struct AddressMapRepresentable: UIViewRepresentable {
  var markerLat: Double
  var markerLng: Double
  var zoom: Int
  var centerPin: Bool
  var interactive: Bool
  var accuracy: Double?
  var generation: Int
  var onReady: () -> Void
  var onFailed: () -> Void
  var onMove: (Double, Double, Int) -> Void

  func makeUIView(context: Context) -> AddressMapView {
    let view = AddressMapView()
    view.onReady = onReady
    view.onFailed = onFailed
    view.onMove = onMove
    return view
  }

  func updateUIView(_ view: AddressMapView, context: Context) {
    view.onReady = onReady
    view.onFailed = onFailed
    view.onMove = onMove
    view.apply(
      markerLat: markerLat,
      markerLng: markerLng,
      zoom: zoom,
      centerPin: centerPin,
      interactive: interactive,
      accuracy: accuracy,
      generation: generation
    )
  }
}

private final class AddressMapView: UIView, UIGestureRecognizerDelegate {
  var onReady: () -> Void = {}
  var onFailed: () -> Void = {}
  var onMove: (Double, Double, Int) -> Void = { _, _, _ in }

  private var markerLat = 35.5613
  private var markerLng = 45.4304
  private var viewLat = 35.5613
  private var viewLng = 45.4304
  private var zoom = 15
  private var centerPin = false
  private var interactive = false
  private var accuracy: Double?
  private var generation = -1
  private var appliedLat = Double.nan
  private var appliedLng = Double.nan
  private var drag = CGPoint.zero
  private var pinchStart = 15
  private var images: [String: UIImage] = [:]
  private var inflight: Set<String> = []
  private var readySent = false
  private var failSent = false
  private var loadGeneration = 0
  private var failWork: DispatchWorkItem?
  private let tile: CGFloat = 256

  override init(frame: CGRect) {
    super.init(frame: frame)
    clipsToBounds = true
    isOpaque = true
    backgroundColor = UIColor(red: 242 / 255, green: 242 / 255, blue: 247 / 255, alpha: 1)
    semanticContentAttribute = .forceLeftToRight
    let pan = UIPanGestureRecognizer(target: self, action: #selector(panned(_:)))
    pan.delegate = self
    let pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinched(_:)))
    pinch.delegate = self
    addGestureRecognizer(pan)
    addGestureRecognizer(pinch)
  }

  required init?(coder: NSCoder) { nil }

  func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
    true
  }

  func apply(markerLat: Double, markerLng: Double, zoom: Int, centerPin: Bool, interactive: Bool, accuracy: Double?, generation: Int) {
    let markerChanged = markerLat != appliedLat || markerLng != appliedLng
    self.markerLat = markerLat
    self.markerLng = markerLng
    appliedLat = markerLat
    appliedLng = markerLng
    self.centerPin = centerPin
    self.interactive = interactive
    self.accuracy = accuracy
    isUserInteractionEnabled = interactive
    if markerChanged {
      viewLat = markerLat
      viewLng = markerLng
      drag = .zero
    }
    if self.zoom != zoom {
      self.zoom = zoom
      images = images.filter { $0.key.hasPrefix("\(zoom)/") }
    }
    if self.generation != generation {
      self.generation = generation
      loadGeneration += 1
      readySent = false
      failSent = false
      images.removeAll()
      inflight.removeAll()
      armTimeout()
    }
    reloadTiles()
    setNeedsDisplay()
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    reloadTiles()
    setNeedsDisplay()
  }

  override func draw(_ rect: CGRect) {
    guard bounds.width > 1, bounds.height > 1 else { return }
    let canvas = UIColor(red: 242 / 255, green: 242 / 255, blue: 247 / 255, alpha: 1)
    canvas.setFill()
    UIBezierPath(rect: bounds).fill()
    let scale = Double(tile) * Darwin.pow(2.0, Double(zoom))
    let center = world(lat: viewLat, lng: viewLng, scale: scale)
    let originX = center.x - Double(bounds.width) / 2 - Double(drag.x)
    let originY = center.y - Double(bounds.height) / 2 - Double(drag.y)
    let n = 1 << zoom
    let x0 = Int(Darwin.floor(originX / Double(tile)))
    let y0 = Int(Darwin.floor(originY / Double(tile)))
    let x1 = Int(Darwin.floor((originX + Double(bounds.width)) / Double(tile)))
    let y1 = Int(Darwin.floor((originY + Double(bounds.height)) / Double(tile)))
    if y0 <= y1 && x0 <= x1 {
      for ty in y0 ... y1 {
        if ty < 0 || ty >= n { continue }
        for tx in x0 ... x1 {
          let wrapped = wrap(tx, n)
          let key = "\(zoom)/\(wrapped)/\(ty)"
          guard let image = images[key] else { continue }
          let dx = CGFloat(tx) * tile - CGFloat(originX)
          let dy = CGFloat(ty) * tile - CGFloat(originY)
          image.draw(in: CGRect(x: dx, y: dy, width: tile, height: tile))
        }
      }
    }
    let point: CGPoint
    if centerPin {
      point = CGPoint(x: bounds.midX, y: bounds.midY)
    } else {
      let marker = world(lat: markerLat, lng: markerLng, scale: scale)
      point = CGPoint(x: marker.x - originX, y: marker.y - originY)
    }
    if centerPin, let accuracy, accuracy > 0, accuracy < 500 {
      let mpp = 156543.03392 * Darwin.cos(viewLat * .pi / 180) / Darwin.pow(2.0, Double(zoom))
      let radius = CGFloat(accuracy / mpp)
      let ocean = UIColor(red: 37 / 255, green: 99 / 255, blue: 235 / 255, alpha: 0.12)
      ocean.setFill()
      UIBezierPath(ovalIn: CGRect(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)).fill()
    }
    drawPin(at: point)
  }

  private func drawPin(at point: CGPoint) {
    let ocean = UIColor(red: 37 / 255, green: 99 / 255, blue: 235 / 255, alpha: 1)
    ocean.setFill()
    let head = CGPoint(x: point.x, y: point.y - 16)
    let path = UIBezierPath()
    path.move(to: point)
    path.addLine(to: CGPoint(x: head.x - 6, y: head.y))
    path.addLine(to: CGPoint(x: head.x + 6, y: head.y))
    path.close()
    path.fill()
    UIBezierPath(ovalIn: CGRect(x: head.x - 8, y: head.y - 8, width: 16, height: 16)).fill()
    UIColor.white.setFill()
    UIBezierPath(ovalIn: CGRect(x: head.x - 3, y: head.y - 3, width: 6, height: 6)).fill()
  }

  @objc private func panned(_ gesture: UIPanGestureRecognizer) {
    guard interactive else { return }
    let translation = gesture.translation(in: self)
    if gesture.state == .changed {
      drag = translation
      reloadTiles()
      setNeedsDisplay()
    } else if gesture.state == .ended || gesture.state == .cancelled {
      commitDrag()
    }
  }

  @objc private func pinched(_ gesture: UIPinchGestureRecognizer) {
    guard interactive, centerPin else { return }
    if gesture.state == .began { pinchStart = zoom }
    if gesture.state == .ended {
      let scale = Double(gesture.scale)
      let step = scale > 0 ? Int(Darwin.log2(scale).rounded()) : 0
      zoom = min(19, max(5, pinchStart + step))
      images = images.filter { $0.key.hasPrefix("\(zoom)/") }
      onMove(viewLat, viewLng, zoom)
      reloadTiles()
      setNeedsDisplay()
    }
  }

  private func commitDrag() {
    let scale = Double(tile) * Darwin.pow(2.0, Double(zoom))
    let center = world(lat: viewLat, lng: viewLng, scale: scale)
    let raw = latLng(x: center.x - Double(drag.x), y: center.y - Double(drag.y), scale: scale)
    guard let next = clampGeo(lat: raw.lat, lng: raw.lng) else {
      drag = .zero
      setNeedsDisplay()
      return
    }
    drag = .zero
    viewLat = next.lat
    viewLng = next.lng
    if centerPin {
      markerLat = next.lat
      markerLng = next.lng
      appliedLat = next.lat
      appliedLng = next.lng
      onMove(next.lat, next.lng, zoom)
    }
    reloadTiles()
    setNeedsDisplay()
  }

  private func reloadTiles() {
    guard bounds.width > 1, bounds.height > 1 else { return }
    let scale = Double(tile) * Darwin.pow(2.0, Double(zoom))
    let center = world(lat: viewLat, lng: viewLng, scale: scale)
    let originX = center.x - Double(bounds.width) / 2 - Double(drag.x)
    let originY = center.y - Double(bounds.height) / 2 - Double(drag.y)
    let n = 1 << zoom
    let x0 = Int(Darwin.floor(originX / Double(tile)))
    let y0 = Int(Darwin.floor(originY / Double(tile)))
    let x1 = Int(Darwin.floor((originX + Double(bounds.width)) / Double(tile)))
    let y1 = Int(Darwin.floor((originY + Double(bounds.height)) / Double(tile)))
    guard y0 <= y1, x0 <= x1 else { return }
    for ty in y0 ... y1 where ty >= 0 && ty < n {
      for tx in x0 ... x1 {
        fetch(z: zoom, x: wrap(tx, n), y: ty)
      }
    }
  }

  private func fetch(z: Int, x: Int, y: Int) {
    let key = "\(z)/\(x)/\(y)"
    if images[key] != nil || inflight.contains(key) { return }
    if let cached = AddressTileCache.shared.object(forKey: key as NSString) {
      images[key] = cached
      markReady()
      return
    }
    guard let url = URL(string: "https://tile.openstreetmap.org/\(z)/\(x)/\(y).png") else { return }
    inflight.insert(key)
    var request = URLRequest(url: url)
    request.setValue(AddressHTTP.userAgent, forHTTPHeaderField: "User-Agent")
    request.timeoutInterval = 12
    let gen = loadGeneration
    URLSession.shared.dataTask(with: request) { data, response, _ in
      let code = (response as? HTTPURLResponse)?.statusCode ?? 0
      let image: UIImage? = (code == 200) ? data.flatMap { UIImage(data: $0) } : nil
      DispatchQueue.main.async {
        self.inflight.remove(key)
        guard gen == self.loadGeneration else { return }
        if let image {
          AddressTileCache.shared.setObject(image, forKey: key as NSString)
          self.images[key] = image
          self.markReady()
          self.setNeedsDisplay()
        } else if self.inflight.isEmpty && self.images.isEmpty {
          self.markFailed()
        }
      }
    }.resume()
  }

  private func armTimeout() {
    failWork?.cancel()
    let work = DispatchWorkItem { [weak self] in
      guard let self, !self.readySent else { return }
      self.markFailed()
    }
    failWork = work
    DispatchQueue.main.asyncAfter(deadline: .now() + 12, execute: work)
  }

  private func markReady() {
    guard !readySent else { return }
    readySent = true
    failSent = false
    failWork?.cancel()
    DispatchQueue.main.async { [weak self] in self?.onReady() }
  }

  private func markFailed() {
    guard !readySent, !failSent else { return }
    failSent = true
    DispatchQueue.main.async { [weak self] in self?.onFailed() }
  }

  private func wrap(_ value: Int, _ count: Int) -> Int {
    let mod = value % count
    return mod < 0 ? mod + count : mod
  }

  private func world(lat: Double, lng: Double, scale: Double) -> (x: Double, y: Double) {
    let clamped = min(max(lat, -85.05112878), 85.05112878)
    let x = (lng + 180.0) / 360.0 * scale
    let s = min(max(Darwin.sin(clamped * .pi / 180), -0.9999), 0.9999)
    let y = (0.5 - Darwin.log((1 + s) / (1 - s)) / (4 * .pi)) * scale
    return (x, y)
  }

  private func latLng(x: Double, y: Double, scale: Double) -> (lat: Double, lng: Double) {
    let lng = x / scale * 360.0 - 180.0
    let n = .pi - 2.0 * .pi * y / scale
    let lat = Darwin.atan(Darwin.sinh(n)) * 180.0 / .pi
    return (lat, lng)
  }
}

private final class AddressTileCache {
  static let shared: NSCache<NSString, UIImage> = {
    let cache = NSCache<NSString, UIImage>()
    cache.countLimit = 80
    return cache
  }()
}

private struct AddressPinPage: View {
  let copy: AddressCopy
  let latitude: Double?
  let longitude: Double?
  let onCancel: () -> Void
  let onPicked: (Double, Double, String?, String?, String?) -> Void

  @StateObject private var locator = AddressLocator()
  @State private var centerLat: Double
  @State private var centerLng: Double
  @State private var zoom: Int

  init(
    copy: AddressCopy,
    latitude: Double?,
    longitude: Double?,
    onCancel: @escaping () -> Void,
    onPicked: @escaping (Double, Double, String?, String?, String?) -> Void
  ) {
    self.copy = copy
    self.latitude = latitude
    self.longitude = longitude
    self.onCancel = onCancel
    self.onPicked = onPicked
    let seeded: (Double, Double)? = {
      guard let latitude, let longitude, AddressGeo.valid(latitude, longitude) else { return nil }
      return (latitude, longitude)
    }()
    _centerLat = State(initialValue: seeded?.0 ?? 35.5613)
    _centerLng = State(initialValue: seeded?.1 ?? 45.4304)
    _zoom = State(initialValue: seeded == nil ? 14 : 16)
  }
  @State private var mapReady = false
  @State private var mapFailed = false
  @State private var confirming = false
  @State private var locating = false
  @State private var usedGps = false
  @State private var accuracy: Double?
  @State private var preview: GeoHint?
  @State private var geocoding = false
  @State private var notice: String?
  @State private var noticeAction: AddressNoticeAction?
  @State private var didAuto = false

  var body: some View {
    ZStack {
      AddressMapBox(
        markerLat: centerLat,
        markerLng: centerLng,
        zoom: zoom,
        centerPin: true,
        interactive: true,
        accuracy: usedGps ? accuracy : nil,
        onReady: { mapReady = true; mapFailed = false },
        onFailed: { mapFailed = true; mapReady = false },
        onMove: { lat, lng, nextZoom in
          centerLat = lat
          centerLng = lng
          zoom = nextZoom
          if usedGps {
            usedGps = false
            accuracy = nil
          }
        }
      )
      .ignoresSafeArea()
      VStack(spacing: 0) {
        HStack {
          Button(action: onCancel) {
            Image(systemName: "chevron.backward")
              .font(.system(size: 18, weight: .semibold))
              .foregroundStyle(LaniChrome.ocean)
              .frame(width: 44, height: 44)
              .background(Color.white.opacity(0.92), in: Circle())
          }
          .buttonStyle(AddressPressStyle())
          .accessibilityLabel(copy.t("back"))
          Text(copy.t("pin_location"))
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(Color.black)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.white.opacity(0.92), in: Capsule())
          Spacer(minLength: 8)
          Button {
            Task { await locate(silentDenied: false) }
          } label: {
            Group {
              if locating {
                ProgressView().tint(LaniChrome.ocean)
              } else {
                Image(systemName: "location")
                  .font(.system(size: 18, weight: .semibold))
                  .foregroundStyle(LaniChrome.ocean)
              }
            }
            .frame(width: 44, height: 44)
            .background(Color.white.opacity(0.92), in: Circle())
          }
          .buttonStyle(AddressPressStyle())
          .disabled(locating || !mapReady)
          .accessibilityLabel(copy.t("use_my_location"))
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        if locating {
          banner(copy.t("getting_location"), action: nil)
        } else if usedGps, let accuracy, accuracy > 35, mapReady {
          HStack(spacing: 0) {
            Text("±")
            Text("\(Int(accuracy.rounded()))")
              .font(.system(size: 13, weight: .medium).monospacedDigit())
            Text(" m — move the map to fine-tune")
          }
          .font(.system(size: 13, weight: .medium))
          .foregroundStyle(Color.black)
          .frame(maxWidth: .infinity)
          .padding(8)
          .background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
          .padding(.horizontal, 16)
          .padding(.top, 12)
        }
        if let notice {
          banner(notice, action: noticeAction)
        }
        Spacer()
        VStack(spacing: 8) {
          if mapReady && !mapFailed {
            if geocoding || previewLine != nil {
              HStack(spacing: 8) {
                Image(systemName: "mappin")
                  .foregroundStyle(LaniChrome.ocean)
                Text(previewLine ?? "…")
                  .font(.system(size: 13, weight: .semibold))
                  .foregroundStyle(Color.black)
                  .lineLimit(2)
                  .frame(maxWidth: .infinity, alignment: .leading)
                if geocoding {
                  ProgressView().tint(LaniChrome.ocean)
                }
              }
              .padding(.horizontal, 12)
              .padding(.vertical, 10)
              .background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            Text(copy.t("map_pin_hint"))
              .font(.system(size: 13, weight: .medium))
              .foregroundStyle(Color.black)
              .multilineTextAlignment(.center)
              .frame(maxWidth: .infinity)
              .padding(.horizontal, 12)
              .padding(.vertical, 8)
              .background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
          }
          AddressPrimaryButton(title: copy.t("confirm_location"), systemImage: "checkmark", enabled: mapReady && !mapFailed && !confirming) {
            Task { await confirm() }
          }
        }
        .padding(16)
      }
    }
    .onChange(of: mapReady) { _, ready in
      let missing = latitude == nil || longitude == nil
      guard ready, !didAuto, missing else { return }
      didAuto = true
      Task { await locate(silentDenied: true) }
    }
    .task(id: "\(centerLat),\(centerLng),\(mapReady)") {
      guard mapReady, !mapFailed else { return }
      try? await Task.sleep(nanoseconds: 550_000_000)
      if Task.isCancelled { return }
      await refreshPreview()
    }
  }

  private var previewLine: String? {
    guard let preview else { return nil }
    var parts: [String] = []
    if let value = preview.landmark?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty { parts.append(value) }
    if let value = preview.district?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty { parts.append(value) }
    if let value = preview.governorate?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty { parts.append(value) }
    if parts.isEmpty, let name = preview.displayName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
      return name
    }
    if parts.isEmpty { return nil }
    return parts.prefix(3).joined(separator: " · ")
  }

  private func banner(_ text: String, action: AddressNoticeAction?) -> some View {
    VStack(spacing: 8) {
      Text(text)
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(Color.black)
        .multilineTextAlignment(.center)
      if let action {
        Button(action.title) { action.run() }
          .font(.system(size: 14, weight: .semibold))
          .foregroundStyle(LaniChrome.ocean)
      }
    }
    .frame(maxWidth: .infinity)
    .padding(12)
    .background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    .padding(.horizontal, 16)
    .padding(.top, 12)
  }

  private func locate(silentDenied: Bool) async {
    if locating || !mapReady { return }
    locating = true
    notice = nil
    let fix = await locator.fix()
    locating = false
    switch fix {
    case let .success(lat, lng, acc):
      guard AddressGeo.valid(lat, lng) else {
        notice = copy.t("location_failed")
        noticeAction = nil
        return
      }
      centerLat = lat
      centerLng = lng
      usedGps = true
      accuracy = acc
      if let acc {
        if acc > 60 { zoom = 16 }
        else if acc > 25 { zoom = 17 }
        else { zoom = 18 }
      } else {
        zoom = 18
      }
    case .denied:
      if silentDenied { return }
      notice = copy.t("location_permission_required")
      noticeAction = AddressNoticeAction(title: copy.t("open_settings")) {
        if let url = URL(string: UIApplication.openSettingsURLString) {
          UIApplication.shared.open(url)
        }
      }
    case .disabled:
      notice = copy.t("location_services_disabled")
      noticeAction = AddressNoticeAction(title: copy.t("enable_location")) {
        if let url = URL(string: "App-Prefs:Privacy&path=LOCATION") {
          UIApplication.shared.open(url)
        }
      }
    case .failed:
      notice = copy.t("location_failed")
      noticeAction = nil
    }
  }

  private func refreshPreview() async {
    geocoding = true
    let hint = await AddressGeocoder.reverse(lat: centerLat, lng: centerLng, accept: copy.lang.accept)
    if Task.isCancelled { return }
    preview = hint
    geocoding = false
  }

  private func confirm() async {
    if confirming || !mapReady || mapFailed { return }
    confirming = true
    let chosen: GeoHint
    if let preview, preview.usableForConfirm {
      chosen = preview
    } else {
      chosen = await AddressGeocoder.reverse(lat: centerLat, lng: centerLng, accept: copy.lang.accept)
    }
    let mark = chosen.landmark.flatMap { $0.isEmpty ? nil : $0 } ?? chosen.displayName.flatMap { $0.isEmpty ? nil : $0 }
    onPicked(centerLat, centerLng, chosen.governorate, chosen.district, mark)
    confirming = false
  }
}

private struct AddressNoticeAction {
  let title: String
  let run: () -> Void
}

private enum AddressFix {
  case success(Double, Double, Double?)
  case denied(permanent: Bool)
  case disabled
  case failed
}

private final class AddressLocator: NSObject, ObservableObject, CLLocationManagerDelegate, @unchecked Sendable {
  private let manager = CLLocationManager()
  private var wait: CheckedContinuation<AddressFix, Never>?
  private var resumed = true
  private var asked = false
  private var timeout: DispatchWorkItem?

  override init() {
    super.init()
    manager.delegate = self
    manager.desiredAccuracy = kCLLocationAccuracyBest
  }

  func fix() async -> AddressFix {
    await withCheckedContinuation { continuation in
      DispatchQueue.main.async {
        self.begin(continuation)
      }
    }
  }

  private func begin(_ continuation: CheckedContinuation<AddressFix, Never>) {
    if !resumed { finish(.failed) }
    resumed = false
    wait = continuation
    asked = false
    let work = DispatchWorkItem { [weak self] in self?.finish(.failed) }
    timeout = work
    DispatchQueue.main.asyncAfter(deadline: .now() + 12, execute: work)
    guard CLLocationManager.locationServicesEnabled() else {
      finish(.disabled)
      return
    }
    switch manager.authorizationStatus {
    case .authorizedAlways, .authorizedWhenInUse:
      manager.requestLocation()
    case .notDetermined:
      let declared = Bundle.main.object(forInfoDictionaryKey: "NSLocationWhenInUseUsageDescription") != nil
        || Bundle.main.object(forInfoDictionaryKey: "NSLocationAlwaysAndWhenInUseUsageDescription") != nil
      if !declared {
        finish(.denied(permanent: true))
        return
      }
      asked = true
      manager.requestWhenInUseAuthorization()
    case .denied, .restricted:
      finish(.denied(permanent: true))
    @unknown default:
      finish(.failed)
    }
  }

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    guard asked else { return }
    switch manager.authorizationStatus {
    case .authorizedAlways, .authorizedWhenInUse:
      asked = false
      manager.requestLocation()
    case .denied, .restricted:
      finish(.denied(permanent: true))
    case .notDetermined:
      break
    @unknown default:
      finish(.failed)
    }
  }

  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    guard let location = locations.last else {
      finish(.failed)
      return
    }
    let lat = location.coordinate.latitude
    let lng = location.coordinate.longitude
    guard AddressGeo.valid(lat, lng) else {
      finish(.failed)
      return
    }
    let accuracy = location.horizontalAccuracy >= 0 ? location.horizontalAccuracy : nil
    finish(.success(lat, lng, accuracy))
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    finish(.failed)
  }

  private func finish(_ fix: AddressFix) {
    var result = fix
    if case .failed = result, let last = manager.location {
      let age = Date().timeIntervalSince(last.timestamp)
      if age <= 180, last.horizontalAccuracy >= 0, last.horizontalAccuracy <= 100,
         AddressGeo.valid(last.coordinate.latitude, last.coordinate.longitude) {
        result = .success(last.coordinate.latitude, last.coordinate.longitude, last.horizontalAccuracy)
      }
    }
    guard !resumed else { return }
    resumed = true
    timeout?.cancel()
    let continuation = wait
    wait = nil
    continuation?.resume(returning: result)
  }
}

private struct SavedAddress {
  var id: String
  var fullName: String
  var phone: String
  var governorate: String
  var district: String
  var landmark: String
  var latitude: Double?
  var longitude: Double?
  var isDefault: Bool

  var point: (lat: Double, lng: Double)? {
    guard let latitude, let longitude, AddressGeo.valid(latitude, longitude) else { return nil }
    return (latitude, longitude)
  }

  init(id: String, fullName: String, phone: String, governorate: String, district: String, landmark: String, latitude: Double?, longitude: Double?, isDefault: Bool) {
    self.id = id
    self.fullName = fullName
    self.phone = phone
    self.governorate = governorate
    self.district = district
    self.landmark = landmark
    self.latitude = latitude
    self.longitude = longitude
    self.isDefault = isDefault
  }

  init(json: [String: Any]) {
    id = AddressJSON.text(json["id"])
    fullName = AddressJSON.text(json["fullName"])
    phone = AddressJSON.text(json["phone"])
    governorate = AddressJSON.text(json["governorate"])
    district = AddressJSON.text(json["district"])
    landmark = AddressJSON.text(json["landmark"])
    latitude = AddressJSON.double(json["latitude"])
    longitude = AddressJSON.double(json["longitude"])
    isDefault = (json["isDefault"] as? Bool) == true
  }

  func jsonBody() -> [String: Any] {
    var body: [String: Any] = [
      "fullName": fullName,
      "phone": phone,
      "governorate": governorate,
      "district": district,
      "landmark": landmark,
      "isDefault": isDefault,
    ]
    if !id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { body["id"] = id }
    if let latitude { body["latitude"] = latitude }
    if let longitude { body["longitude"] = longitude }
    return body
  }
}

private struct AddressDraft {
  var id = ""
  var fullName = ""
  var phone = ""
  var governorate = ""
  var district = ""
  var landmark = ""
  var latitude: Double?
  var longitude: Double?
  var isDefault = false
  var phoneError: String?

  var point: (lat: Double, lng: Double)? {
    guard let latitude, let longitude, AddressGeo.valid(latitude, longitude) else { return nil }
    return (latitude, longitude)
  }

  init() {}

  init(_ address: SavedAddress?) {
    guard let address else { return }
    id = address.id
    fullName = address.fullName
    phone = groupIq(nationalDigits(address.phone))
    governorate = address.governorate
    district = address.district
    landmark = address.landmark
    latitude = address.latitude
    longitude = address.longitude
    isDefault = address.isDefault
  }

  func model() -> SavedAddress {
    SavedAddress(
      id: id,
      fullName: fullName.trimmingCharacters(in: .whitespacesAndNewlines),
      phone: "964" + normalizeIqNational(phone),
      governorate: governorate.trimmingCharacters(in: .whitespacesAndNewlines),
      district: district.trimmingCharacters(in: .whitespacesAndNewlines),
      landmark: landmark.trimmingCharacters(in: .whitespacesAndNewlines),
      latitude: latitude,
      longitude: longitude,
      isDefault: isDefault
    )
  }

  func phoneValidation(_ copy: AddressCopy) -> String? {
    let message = copy.t("validation_phone")
    return iraqPhoneOk(model().phone) ? nil : message
  }

  func fieldValidation(_ copy: AddressCopy) -> String? {
    if requiredMin(fullName, 2) { return copy.t("validation_name") }
    if requiredMin(governorate, 2) { return copy.t("required") }
    if requiredMin(district, 2) { return copy.t("required") }
    if requiredMin(landmark, 2) { return copy.t("required") }
    return nil
  }

  private func requiredMin(_ raw: String, _ min: Int) -> Bool {
    raw.trimmingCharacters(in: .whitespacesAndNewlines).count < min
  }
}

private enum AddressJSON {
  static func text(_ value: Any?) -> String {
    if let value = value as? String { return value }
    if value == nil || value is NSNull || value is Bool { return "" }
    if let number = value as? NSNumber { return number.stringValue }
    return ""
  }

  static func double(_ value: Any?) -> Double? {
    if value == nil || value is NSNull || value is Bool { return nil }
    if let number = value as? NSNumber { return number.doubleValue }
    return nil
  }
}

private enum AddressGeo {
  static func valid(_ lat: Double, _ lng: Double) -> Bool {
    lat.isFinite && lng.isFinite && lat >= -90 && lat <= 90 && lng >= -180 && lng <= 180
  }
}

private func clampGeo(lat: Double, lng: Double) -> (lat: Double, lng: Double)? {
  guard lat.isFinite, lng.isFinite else { return nil }
  let la = min(max(lat, -90), 90)
  var ln = lng
  while ln > 180 { ln -= 360 }
  while ln < -180 { ln += 360 }
  return (la, ln)
}

private func digitsOnly(_ raw: String) -> String {
  raw.filter { $0 >= "0" && $0 <= "9" }
}

private func normalizeIqNational(_ raw: String) -> String {
  var digits = digitsOnly(raw)
  while digits.hasPrefix("0") { digits.removeFirst() }
  if digits.count > 10 { digits = String(digits.prefix(10)) }
  return digits
}

private func groupIq(_ raw: String) -> String {
  let digits = normalizeIqNational(raw)
  var out = ""
  for (index, char) in digits.enumerated() {
    if index == 3 || index == 6 { out.append(" ") }
    out.append(char)
  }
  return out
}

private func nationalDigits(_ raw: String) -> String {
  var digits = digitsOnly(raw)
  if digits.hasPrefix("00") { digits = String(digits.dropFirst(2)) }
  if digits.hasPrefix("964") {
    digits = String(digits.dropFirst(3))
    while digits.hasPrefix("0") { digits.removeFirst() }
    return digits
  }
  if digits.hasPrefix("0") { digits = String(digits.dropFirst(1)) }
  return digits
}

private func normalizeIraqPhone(_ raw: String) -> String {
  var digits = digitsOnly(raw)
  if digits.hasPrefix("00") { digits = String(digits.dropFirst(2)) }
  if digits.hasPrefix("964") {
    var national = String(digits.dropFirst(3))
    if national.hasPrefix("0") { national = String(national.dropFirst()) }
    return "964" + national
  }
  if digits.hasPrefix("0") { digits = String(digits.dropFirst()) }
  if digits.hasPrefix("7") { return "964" + digits }
  return digits
}

private func iraqPhoneOk(_ raw: String) -> Bool {
  let digits = normalizeIraqPhone(raw)
  guard digits.count == 13, digits.hasPrefix("964") else { return false }
  let national = String(digits.dropFirst(3))
  return national.range(of: "^7[3-9][0-9]{8}$", options: .regularExpression) != nil
}

private struct IraqGovernorate {
  let en: String
  let ckb: String
  let ar: String
  let aliases: [String]

  func label(_ lang: AddressLang) -> String {
    switch lang {
    case .ar: return ar
    case .en: return en
    case .ckb, .bad: return ckb
    }
  }
}

private let iraqGovernorates: [IraqGovernorate] = [
  IraqGovernorate(en: "Erbil", ckb: "ھەولێر", ar: "أربيل", aliases: ["hawler", "hewlêr", "irbil", "arbil"]),
  IraqGovernorate(en: "Sulaymaniyah", ckb: "سلێمانی", ar: "السليمانية", aliases: ["as-sulaymaniyah", "slemani", "sulaimani", "sulaymaniyah governorate"]),
  IraqGovernorate(en: "Duhok", ckb: "دھۆک", ar: "دهوك", aliases: ["dahuk", "dihok"]),
  IraqGovernorate(en: "Halabja", ckb: "ھەڵەبجە", ar: "حلبجة", aliases: ["halabjah"]),
  IraqGovernorate(en: "Baghdad", ckb: "بەغدا", ar: "بغداد", aliases: []),
  IraqGovernorate(en: "Basra", ckb: "بەسرە", ar: "البصرة", aliases: ["al-basrah", "basrah"]),
  IraqGovernorate(en: "Najaf", ckb: "نەجەف", ar: "النجف", aliases: ["an-najaf"]),
  IraqGovernorate(en: "Karbala", ckb: "کەربەلا", ar: "كربلاء", aliases: ["karbalaa"]),
  IraqGovernorate(en: "Kirkuk", ckb: "کەرکووک", ar: "كركوك", aliases: []),
  IraqGovernorate(en: "Mosul", ckb: "مووسڵ", ar: "الموصل", aliases: ["ninawa", "nineveh"]),
]

private func normPlace(_ raw: String) -> String {
  raw.trimmingCharacters(in: .whitespacesAndNewlines)
    .lowercased()
    .replacingOccurrences(of: "governorate", with: "")
    .replacingOccurrences(of: "province", with: "")
    .replacingOccurrences(of: "محافظة", with: "")
    .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
    .trimmingCharacters(in: .whitespacesAndNewlines)
}

private func localizeGovernorate(_ raw: String, _ lang: AddressLang) -> String {
  let key = normPlace(raw)
  if key.isEmpty { return raw }
  for place in iraqGovernorates {
    let names = ([place.en, place.ckb, place.ar] + place.aliases).map(normPlace)
    if names.contains(key) || names.contains(where: { !$0.isEmpty && (key.contains($0) || $0.contains(key)) }) {
      return place.label(lang)
    }
  }
  return raw
}

private struct AddressProblem: Error {
  let message: String
}

private enum AddressHTTP {
  static let userAgent = "LaniCenter/2.0 (+https://lanicenter.com; maps@lanicenter.com)"
}

private enum AddressDisk {
  private static var cleared = false
  static func purgeLegacy() {
    if cleared { return }
    cleared = true
    let prefs = UserDefaults.standard
    prefs.removeObject(forKey: "flutter.lani_saved_addresses_v1")
    prefs.removeObject(forKey: "lani_saved_addresses_v1")
  }
}

private enum AddressAPI {
  static func load() async -> [SavedAddress] {
    AddressDisk.purgeLegacy()
    do {
      let (_, body) = try await call(url: collectionURL(), method: "GET", body: nil)
      let rows = body?["items"] as? [Any] ?? []
      return rows.compactMap { row in
        guard let map = row as? [String: Any] else { return nil }
        return SavedAddress(json: map)
      }
    } catch {
      return []
    }
  }

  static func upsert(_ address: SavedAddress) async throws -> SavedAddress {
    AddressDisk.purgeLegacy()
    let (_, body) = try await call(url: collectionURL(), method: "POST", body: address.jsonBody())
    guard let body else { throw AddressProblem(message: AddressCopy(AddressLang.current).t("err_generic")) }
    return SavedAddress(json: body)
  }

  static func delete(id: String) async throws {
    AddressDisk.purgeLegacy()
    _ = try await call(url: collectionURL().appendingPathComponent(id), method: "DELETE", body: nil)
  }

  private static func collectionURL() -> URL {
    LaniAPI.base
      .appendingPathComponent("api")
      .appendingPathComponent("storefront")
      .appendingPathComponent("addresses")
  }

  private static func call(url: URL, method: String, body: [String: Any]?) async throws -> (Int, [String: Any]?) {
    var request = URLRequest(url: url)
    request.httpMethod = method
    request.timeoutInterval = 20
    request.setValue("application/json", forHTTPHeaderField: "Accept")
    if let token = LaniSession.token, !token.isEmpty {
      request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    }
    if let body {
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.httpBody = try JSONSerialization.data(withJSONObject: body)
    }
    let data: Data
    let response: URLResponse
    do {
      (data, response) = try await URLSession.shared.data(for: request)
    } catch let error as URLError {
      let copy = AddressCopy(AddressLang.current)
      if error.code == .timedOut { throw AddressProblem(message: copy.t("err_timeout")) }
      throw AddressProblem(message: copy.t("err_network"))
    }
    let code = (response as? HTTPURLResponse)?.statusCode ?? 0
    let obj = data.isEmpty ? nil : (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    if (200 ... 299).contains(code) { return (code, obj ?? [:]) }
    throw AddressProblem(message: AddressCopy(AddressLang.current).message(status: code, body: obj))
  }
}

private struct GeoHint {
  var governorate: String?
  var district: String?
  var landmark: String?
  var displayName: String?

  var usable: Bool {
    !(governorate ?? "").isEmpty || !(district ?? "").isEmpty || !(landmark ?? "").isEmpty
  }

  var usableForConfirm: Bool {
    usable || !(displayName ?? "").isEmpty
  }
}

private final class AddressOnce<T>: @unchecked Sendable {
  private var done = false

  func resume(_ continuation: CheckedContinuation<T, Never>, _ value: T) {
    DispatchQueue.main.async {
      if self.done { return }
      self.done = true
      continuation.resume(returning: value)
    }
  }
}

private enum AddressGeocoder {
  static func reverse(lat: Double, lng: Double, accept: String) async -> GeoHint {
    let platform = await platformHint(lat: lat, lng: lng, accept: accept)
    if platform?.usable == true, let platform { return platform }
    let osm = await nominatim(lat: lat, lng: lng, accept: accept)
    guard let osm else { return platform ?? GeoHint(governorate: nil, district: nil, landmark: nil, displayName: nil) }
    return GeoHint(
      governorate: clean(osm.governorate) ?? platform?.governorate,
      district: clean(osm.district) ?? platform?.district,
      landmark: clean(osm.landmark) ?? platform?.landmark,
      displayName: clean(osm.displayName) ?? platform?.displayName
    )
  }

  private static func platformHint(lat: Double, lng: Double, accept: String) async -> GeoHint? {
    let location = CLLocation(latitude: lat, longitude: lng)
    let locale = Locale(identifier: platformLocale(accept))
    let gate = AddressOnce<GeoHint?>()
    return await withCheckedContinuation { continuation in
      let geocoder = CLGeocoder()
      DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
        geocoder.cancelGeocode()
        gate.resume(continuation, nil)
      }
      DispatchQueue.main.async {
        geocoder.reverseGeocodeLocation(location, preferredLocale: locale) { marks, _ in
          gate.resume(continuation, marks?.first.map(fromPlacemark))
        }
      }
    }
  }

  private static func fromPlacemark(_ place: CLPlacemark) -> GeoHint {
    let governorate = clean(place.administrativeArea) ?? clean(place.subAdministrativeArea)
    let districtRaw = clean(place.subLocality) ?? clean(place.locality) ?? clean(place.subAdministrativeArea)
    let district = districtRaw == governorate ? nil : districtRaw
    let landmark = street(place) ?? clean(place.name) ?? clean(place.thoroughfare)
    var parts: [String] = []
    if let landmark { parts.append(landmark) }
    if let district, district != landmark { parts.append(district) }
    if let governorate, governorate != district { parts.append(governorate) }
    if let country = clean(place.country) { parts.append(country) }
    return GeoHint(
      governorate: governorate,
      district: district,
      landmark: landmark,
      displayName: parts.isEmpty ? nil : parts.joined(separator: ", ")
    )
  }

  private static func street(_ place: CLPlacemark) -> String? {
    let number = clean(place.subThoroughfare)
    let road = clean(place.thoroughfare)
    guard let road else { return number }
    guard let number else { return road }
    if road.hasPrefix(number) { return road }
    return "\(number) \(road)"
  }

  private static func nominatim(lat: Double, lng: Double, accept: String) async -> GeoHint? {
    var parts = URLComponents(string: "https://nominatim.openstreetmap.org/reverse")
    parts?.queryItems = [
      URLQueryItem(name: "format", value: "jsonv2"),
      URLQueryItem(name: "lat", value: String(format: "%.7f", locale: Locale(identifier: "en_US_POSIX"), lat)),
      URLQueryItem(name: "lon", value: String(format: "%.7f", locale: Locale(identifier: "en_US_POSIX"), lng)),
      URLQueryItem(name: "zoom", value: "18"),
      URLQueryItem(name: "addressdetails", value: "1"),
      URLQueryItem(name: "accept-language", value: accept),
    ]
    guard let url = parts?.url else { return nil }
    var request = URLRequest(url: url)
    request.timeoutInterval = 6
    request.setValue(AddressHTTP.userAgent, forHTTPHeaderField: "User-Agent")
    request.setValue(accept, forHTTPHeaderField: "Accept-Language")
    do {
      let (data, response) = try await URLSession.shared.data(for: request)
      guard (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
      guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
      let display = obj["display_name"] as? String
      guard let address = obj["address"] as? [String: Any] else {
        return GeoHint(governorate: nil, district: nil, landmark: nil, displayName: display)
      }
      return GeoHint(
        governorate: first(address, ["state", "province", "region", "state_district", "county", "ISO3166-2-lvl4"]),
        district: first(address, ["city", "town", "municipality", "city_district", "suburb", "village", "county", "district"]),
        landmark: first(address, ["road", "pedestrian", "neighbourhood", "quarter", "residential", "hamlet", "building", "amenity", "shop"]),
        displayName: display
      )
    } catch {
      return nil
    }
  }

  private static func first(_ address: [String: Any], _ keys: [String]) -> String? {
    for key in keys {
      if let value = address[key] as? String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
      }
    }
    return nil
  }

  private static func clean(_ raw: String?) -> String? {
    guard let raw else { return nil }
    let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if value.isEmpty { return nil }
    let junk: Set<String> = ["unnamed road", "unnamed", "null", "undefined", "-", "n/a", "iraq", "iq"]
    if junk.contains(value.lowercased()) { return nil }
    return value
  }

  private static func platformLocale(_ accept: String) -> String {
    let primary = accept.split(separator: ",").first.map { String($0).trimmingCharacters(in: .whitespaces).lowercased() } ?? ""
    if primary.hasPrefix("ar") { return "ar" }
    if primary.hasPrefix("ckb") || primary.hasPrefix("ku") || primary.hasPrefix("kmr") || primary.hasPrefix("bad") || primary.hasPrefix("hac") {
      return "ar"
    }
    if primary.hasPrefix("en") || primary.count < 2 { return "en" }
    return String(primary.prefix(2))
  }
}

private enum AddressLang {
  case ckb
  case bad
  case ar
  case en

  static var current: AddressLang {
    let raw = (UserDefaults.standard.string(forKey: "flutter.sysLang") ?? "")
      .trimmingCharacters(in: .whitespacesAndNewlines)
      .lowercased()
    switch raw {
    case "en": return .en
    case "ar": return .ar
    case "bad", "badini", "bahdini": return .bad
    default: return .ckb
    }
  }

  var rtl: Bool { self != .en }

  var accept: String {
    switch self {
    case .ar: return "ar,ckb,en"
    case .en: return "en,ar,ckb,kmr"
    case .ckb, .bad: return "ckb,ku,ar,en"
    }
  }
}

private struct AddressCopy {
  let lang: AddressLang

  init(_ lang: AddressLang) { self.lang = lang }

  func t(_ key: String) -> String {
    if key == "back" {
      switch lang {
      case .ckb: return "گەڕانەوە"
      case .bad: return "زڤڕین"
      case .ar: return "رجوع"
      case .en: return "Back"
      }
    }
    if let value = Self.table(lang)[key], !value.isEmpty { return value }
    if lang == .bad, let value = Self.table(.ckb)[key], !value.isEmpty { return value }
    return key
  }

  func message(status: Int, body: [String: Any]?) -> String {
    if let key = body?["errorKey"] as? String {
      let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
      if !trimmed.isEmpty {
        let translated = t(trimmed)
        return translated
      }
    }
    if status == 401 || status == 403 { return t("err_unauthorized") }
    if [502, 503, 504, 520, 522, 523, 530].contains(status) { return t("err_network") }
    return t("err_generic")
  }

  private static func table(_ lang: AddressLang) -> [String: String] {
    switch lang {
    case .ckb: return ckb
    case .bad: return bad
    case .ar: return ar
    case .en: return en
    }
  }

  private static let ckb = parse(#"{"add_address":"زیادکردنی ناونیشان","address_saved":"ناونیشان پاشەکەوت کرا","confirm_location":"پشتڕاستکردنەوەی شوێن","delete_address":"سڕینەوە","district":"قەزا / ناوچە","edit_address":"دەستکاری ناونیشان","edit_map_pin":"دەستکاری پین لەسەر نەخشە","enable_location":"کاراکردن","err_generic":"ھەڵەیەک ڕوویدا. دووبارە ھەوڵبدەرەوە.","err_network":"کێشەی ھێڵی ئینتەرنێت ھەیە. تکایە دووبارە ھەوڵبدەرەوە.","err_timeout":"وەڵامەکە زۆر دواکەوت. دووبارە ھەوڵبدەرەوە.","err_unauthorized":"تکایە دووبارە بچۆ ژوورەوە.","full_name":"ناوی تەواو","getting_location":"شوێنەکەت وەردەگیرێت…","governorate":"پارێزگا","landmark":"نیشانە / تێبینی ناونیشان","location_failed":"نەتوانرا شوێنی ئێستات وەربگیرێت. لە دەرەوە دووبارە ھەوڵبدەرەوە.","location_permission_required":"مۆڵەتی شوێن پێویستە بۆ دانانی پین لەسەر نەخشە","location_services_disabled":"تکایە شوێن / GPS کارا بکە","map_failed":"نەخشە بار نەبوو. پەیوەندی بپشکنە و دووبارە ھەوڵ بدە.","map_loading":"نەخشە بار دەبێت…","map_pin_hint":"نەخشەکە بجوڵێنە بۆ دانانی پین لە شوێنی خۆت","no_saved_addresses":"ھیچ ناونیشانێکی پاشەکەوتکراو نییە","open_settings":"کردنەوەی ڕێکخستنەکان","phone":"ژمارەی مۆبایل","pin_location":"دیاریکردنی شوێن","pin_on_map":"دیاریکردن لەسەر نەخشە","required":"پێویستە","retry":"دووبارە ھەوڵبدەرەوە","save_address":"پاشەکەوتکردنی ناونیشان","saved_addresses":"ناونیشانە پاشەکەوتکراوەکان","set_default_address":"وەک ناونیشانی بنەڕەتی دیاریبکە","use_my_location":"شوێنی ئێستام بەکاربھێنە","validation_name":"ناوی تەواوی خۆت بنووسە (لانیکەم 2 پیت)","validation_phone":"ژمارەیەکی دروستی مۆبایلی عێراق بنووسە"}"#)

  private static let bad = parse(#"{"add_address":"زێدەکرنا ناڤنیشان","address_saved":"ناڤنیشان پاشەکەوت کر","confirm_location":"پشتڕاستکرنا شوێن","delete_address":"ژێبەرن","district":"قەزا / ناوچە","edit_address":"دەستکاری ناڤنیشان","edit_map_pin":"دەستکاری پین ل سەر نەخشە","enable_location":"کاراکرن","err_generic":"ھەڵەیەک ڕوویدا. ژنوو ھەول بدەڤە.","err_network":"کێشەی ھێڵی ئینتەرنێت ھەیە. ھیڤی دکەم ژنوو ھەول بدەڤە.","err_timeout":"سێرڤەر گەلەک درەنگ کەت. ھیڤی دکەم ژنوو ھەول بدەڤە.","err_unauthorized":"ھیڤی دکەم ژنوو بچە ژوورێ.","full_name":"ناوی تەواو","getting_location":"شوێنا تە وەردەگیرێت…","governorate":"پارێزگا","landmark":"نیشانە / تێبینی ناڤنیشان","location_failed":"نەشێت شوێنی نوکەت وەربگیرێت. ژ دەرەوە ژنوو ھەول بدەڤە.","location_permission_required":"مۆڵەتی شوێن پێدڤیە بو دانانی پین ل سەر نەخشە","location_services_disabled":"ھیڤی دکەم شوێن / GPS کارا بکە","map_failed":"نەخشە بار نەبوو. پەیوەندی بپشکنە و ژنوو ھەوڵ بدە.","map_loading":"نەخشە بار دبێ…","map_pin_hint":"نەخشێ بجوڵێنە بو دانانی پین ژ شوێنی خۆت","no_saved_addresses":"ھیچ ناڤنیشانێکی پاشەکەوتکری نییە","open_settings":"ڤەکرنا ڕێکخستن","phone":"ژمارەی مۆبایل","pin_location":"دیاریکرنا شوێن","pin_on_map":"دیاریکرن ل سەر نەخشە","required":"پێدڤیە","retry":"ژنوو ھەول بدەڤە","save_address":"پاشەکەوتکرنا ناڤنیشان","saved_addresses":"ناڤنیشانە پاشەکەوتکریێن","set_default_address":"وەک ناڤنیشانی بنەڕەتی دیاریبکە","use_my_location":"شوێنی نوکەم بەکاربھێنە","validation_name":"ناوی تەواوی خۆت بنووسە (لانیکەم 2 پیت)","validation_phone":"ژمارەیەکی دروستی مۆبایلی عێراق بنووسە"}"#)

  private static let ar = parse(#"{"add_address":"إضافة عنوان","address_saved":"تم حفظ العنوان بنجاح","confirm_location":"تأكيد الموقع","delete_address":"حذف","district":"المنطقة / القضاء","edit_address":"تعديل العنوان","edit_map_pin":"تعديل موقع الدبوس","enable_location":"تفعيل","err_generic":"حدث خطأ غير متوقع. يرجى المحاولة مجدداً.","err_network":"مشكلة في الاتصال بالشبكة. يرجى المحاولة مجدداً.","err_timeout":"استغرق الخادم وقتاً طويلاً. يرجى المحاولة مجدداً.","err_unauthorized":"انتهت الجلسة. يرجى تسجيل الدخول مرة أخرى.","full_name":"الاسم الكامل","getting_location":"جاري تحديد موقعك…","governorate":"المحافظة","landmark":"نقطة دالة / ملاحظات العنوان","location_failed":"تعذر الحصول على موقعك الحالي. حاول مجدداً في مكان مفتوح.","location_permission_required":"إذن الموقع مطلوب لتحديد موقعك على الخريطة","location_services_disabled":"يرجى تفعيل خدمات الموقع / GPS","map_failed":"تعذر تحميل الخريطة. تحقق من الاتصال وحاول مرة أخرى.","map_loading":"جاري تحميل الخريطة…","map_pin_hint":"حرك الخريطة لوضع الدبوس في موقعك","no_saved_addresses":"لا توجد عناوين محفوظة","open_settings":"فتح الإعدادات","phone":"رقم الهاتف","pin_location":"تحديد الموقع","pin_on_map":"تحديد على الخريطة","required":"مطلوب","retry":"إعادة المحاولة","save_address":"حفظ العنوان","saved_addresses":"العناوين المحفوظة","set_default_address":"تعيين كعنوان افتراضي","use_my_location":"استخدام موقعي الحالي","validation_name":"أدخل اسمك الكامل (حرفان على الأقل)","validation_phone":"أدخل رقم هاتف عراقي صالح"}"#)

  private static let en = parse(#"{"add_address":"Add address","address_saved":"Address saved","confirm_location":"Confirm location","delete_address":"Delete","district":"District","edit_address":"Edit address","edit_map_pin":"Edit map pin","enable_location":"Enable","err_generic":"Something went wrong. Try again.","err_network":"Network problem. Please try again.","err_timeout":"The server took too long. Please try again.","err_unauthorized":"Please sign in again.","full_name":"Full name","getting_location":"Getting your location…","governorate":"Governorate","landmark":"Landmark / address notes","location_failed":"Could not get your current location. Try again outdoors.","location_permission_required":"Location permission is required to place your pin","location_services_disabled":"Please turn on location / GPS","map_failed":"Map failed to load. Check connection and try again.","map_loading":"Loading map…","map_pin_hint":"Move the map to place the pin","no_saved_addresses":"No saved addresses","open_settings":"Open Settings","phone":"Phone","pin_location":"Pin location","pin_on_map":"Pin on map","required":"Required","retry":"Retry","save_address":"Save address","saved_addresses":"Saved addresses","set_default_address":"Default address","use_my_location":"Use my location","validation_name":"Enter your full name (2+ characters)","validation_phone":"Enter a valid Iraq phone number"}"#)

  private static func parse(_ raw: String) -> [String: String] {
    guard let data = raw.data(using: .utf8),
          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
    var map: [String: String] = [:]
    for (key, value) in obj {
      if let text = value as? String { map[key] = text }
    }
    return map
  }
}
