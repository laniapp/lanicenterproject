import SwiftUI
import UIKit

enum PosInk {
  static let canvas = Color(red: 242.0 / 255.0, green: 242.0 / 255.0, blue: 247.0 / 255.0)
  static let ink = Color(red: 28.0 / 255.0, green: 28.0 / 255.0, blue: 30.0 / 255.0)
  static let secondary = Color(red: 107.0 / 255.0, green: 107.0 / 255.0, blue: 112.0 / 255.0)
  static let indigo = Color(red: 79.0 / 255.0, green: 70.0 / 255.0, blue: 229.0 / 255.0)
  static let danger = Color(red: 185.0 / 255.0, green: 28.0 / 255.0, blue: 28.0 / 255.0)
  static let good = Color(red: 21.0 / 255.0, green: 128.0 / 255.0, blue: 61.0 / 255.0)
  static let uiIndigo = UIColor(red: 79.0 / 255.0, green: 70.0 / 255.0, blue: 229.0 / 255.0, alpha: 1)
}

struct PosTillScreen: View {
  @StateObject private var model = PosTillModel()
  @State private var searchFocused = false
  @Environment(\.horizontalSizeClass) private var sizeClass

  var body: some View {
    ZStack {
      if model.desk == .till {
        tillBody
      } else {
        PosDeskView(model: model)
      }
      if model.session == nil { PosLoginView(model: model) }
      if model.pendingProduct != nil { PosVariantSheet(model: model) }
      if model.showDiscount { PosDiscountSheet(model: model) }
      if model.showTenderChoice { PosTenderChoice(model: model) }
      if model.showCredit { PosCreditSheet(model: model) }
      if model.receipt != nil { PosReceiptView(model: model) }
    }
    .environment(\.layoutDirection, model.language.rtl ? .rightToLeft : .leftToRight)
    .animation(.spring(response: 0.32, dampingFraction: 0.86), value: model.phase)
  }

  private var tillBody: some View {
    ZStack {
      PosInk.canvas.ignoresSafeArea()
      VStack(alignment: .leading, spacing: 12) {
        VStack(alignment: .leading, spacing: 2) {
          Text(model.say(.till))
            .font(.title2.weight(.semibold))
            .foregroundStyle(PosInk.ink)
          Text(model.say(.catalogAndTicket))
            .font(.subheadline)
            .foregroundStyle(PosInk.secondary)
          PosSyncLine(model: model)
          HStack(spacing: 8) {
            ForEach(PosLanguage.allCases) { language in
              PosChip(title: language.title, selected: model.language == language) {
                model.language = language
              }
            }
            Spacer(minLength: 8)
            PosTextButton(title: model.say(.menu), enabled: true) { model.desk = .menu }
            PosTextButton(title: model.say(.signOut), enabled: model.session != nil) {
              model.signOut()
            }
          }
        }
        modeRow
        searchField
        if let missing = model.missingName {
          Text("\(model.say(.noPrice)) \(missing.isEmpty ? model.say(.unnamed) : missing)")
            .font(.footnote)
            .foregroundStyle(PosInk.danger)
        }
        categoryRow
        if sizeClass == .compact {
          catalog
          ticket
        } else {
          HStack(alignment: .top, spacing: 12) {
            catalog
            ticket
          }
        }
      }
      .padding(16)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    .accessibilityIdentifier("pos_till")
    .sheet(isPresented: $model.showingTender) {
      CashTenderSheet(model: model)
    }
  }

  private var modeRow: some View {
    HStack(spacing: 8) {
      ForEach(PosPriceMode.allCases) { mode in
        PosChip(title: model.say(mode.phrase), selected: model.mode == mode) {
          withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
            model.setMode(mode)
          }
        }
      }
    }
  }

  private var searchField: some View {
    VStack(alignment: .leading, spacing: 6) {
      TillGlassSearch(text: $model.query, placeholder: model.say(.search)) { focused in
        withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
          searchFocused = focused
        }
      }
      .frame(height: 48)
      Rectangle()
        .fill(PosInk.indigo)
        .frame(height: 2)
        .scaleEffect(x: searchFocused ? 1 : 0.16, anchor: .leading)
        .animation(.spring(response: 0.32, dampingFraction: 0.78), value: searchFocused)
    }
  }

  private var categoryRow: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 8) {
        PosChip(title: model.say(.all), selected: model.categoryId == nil) {
          withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
            model.categoryId = nil
          }
        }
        ForEach(model.tabs) { tab in
          PosChip(title: tab.name, selected: model.categoryId == tab.id) {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
              model.categoryId = tab.id
            }
          }
        }
      }
    }
  }

  private var catalog: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(model.say(.catalog))
        .font(.headline)
        .foregroundStyle(PosInk.ink)
        .padding(12)
      if !model.catalog.opened {
        emptyCopy(model.say(.catalogClosed))
      } else if model.filtered.isEmpty {
        VStack(spacing: 8) {
          emptyCopy(model.say(.noProducts))
          if model.filtering {
            Button(model.say(.all)) { model.showAll() }
              .foregroundStyle(PosInk.indigo)
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        ScrollView {
          LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
            ForEach(model.filtered) { product in
              productRow(product)
            }
          }
          .padding(.horizontal, 12)
          .padding(.bottom, 12)
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(Color.white)
    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    .shadow(color: Color.black.opacity(0.06), radius: 10, y: 4)
  }

  private func productRow(_ product: PosProduct) -> some View {
    let price = product.unitPrice(for: model.mode)
    return Button {
      withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
        model.add(product)
      }
    } label: {
      HStack(alignment: .center, spacing: 12) {
        VStack(alignment: .leading, spacing: 4) {
          Text(product.needsName ? model.say(.unnamed) : product.displayName)
            .font(.body.weight(.semibold))
            .foregroundStyle(PosInk.ink)
            .multilineTextAlignment(.leading)
            .lineLimit(2)
          Text("\(model.say(.stock)) \(product.stock)")
            .font(.footnote.monospacedDigit())
            .foregroundStyle(product.stock <= 0 ? PosInk.danger : PosInk.secondary)
          if product.unitsPerPack > 1 {
            Text("\(model.say(.unitsInPack)) \(product.unitsPerPack)")
              .font(.footnote.monospacedDigit())
              .foregroundStyle(PosInk.secondary)
          }
        }
        Spacer(minLength: 8)
        Text(price.map { "\(PosMoney.text($0)) IQD" } ?? model.say(.noPrice))
          .font(.body.weight(.semibold).monospacedDigit())
          .foregroundStyle(price == nil ? PosInk.secondary : PosInk.indigo)
      }
      .padding(.vertical, 8)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }

  private var ticket: some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(model.say(.ticket))
        .font(.headline)
        .foregroundStyle(PosInk.ink)
        .padding(12)
      if model.lines.isEmpty {
        emptyCopy(model.say(.ticketEmpty))
      } else {
        ScrollView {
          LazyVStack(spacing: 8) {
            ForEach(model.lines) { line in
              lineRow(line)
            }
          }
          .padding(.horizontal, 12)
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.82), value: model.lines)
      }
      VStack(alignment: .leading, spacing: 8) {
        amountRow(model.say(.subtotal), model.subtotal)
        if model.discountAmount > 0 {
          amountRow(model.say(.discount), model.discountAmount)
        }
        Button(model.say(.discount)) { model.showDiscount = true }
          .font(.footnote.weight(.semibold))
          .foregroundStyle(PosInk.indigo)
        amountRow(model.say(.total), model.total)
        if model.confirmClear {
          HStack(spacing: 8) {
            Text(model.say(.clearAsk))
              .font(.footnote)
              .foregroundStyle(PosInk.ink)
            Spacer(minLength: 8)
            Button(model.say(.no)) { model.confirmClear = false }
              .foregroundStyle(PosInk.secondary)
            Button(model.say(.yes)) { model.clearTicket() }
              .foregroundStyle(PosInk.danger)
          }
        }
        HStack(spacing: 8) {
          PosTextButton(title: model.say(.clearTicket), enabled: !model.lines.isEmpty) {
            model.confirmClear = true
          }
          PosPrimaryButton(title: model.say(.payment), enabled: !model.lines.isEmpty) {
            model.openPayment()
          }
        }
      }
      .padding(12)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(Color.white)
    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    .shadow(color: Color.black.opacity(0.06), radius: 10, y: 4)
  }

  private func lineRow(_ line: TicketLine) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        VStack(alignment: .leading, spacing: 2) {
          Text(line.name.isEmpty ? model.say(.unnamed) : line.name)
            .font(.body.weight(.semibold))
            .foregroundStyle(PosInk.ink)
            .lineLimit(2)
          if !line.variant.isEmpty {
            Text(line.variant)
              .font(.footnote)
              .foregroundStyle(PosInk.secondary)
              .lineLimit(1)
          }
        }
        Spacer(minLength: 8)
        Text("\(PosMoney.text(line.lineTotal)) IQD")
          .font(.body.weight(.semibold).monospacedDigit())
          .foregroundStyle(PosInk.indigo)
      }
      HStack(spacing: 8) {
        qtyButton("−") { model.decrease(line.id) }
        Text("\(line.quantity)")
          .font(.body.weight(.semibold).monospacedDigit())
          .frame(minWidth: 28)
        qtyButton("+") { model.increase(line.id) }
        Spacer(minLength: 8)
        if model.pendingRemoveId == line.id {
          Button(model.say(.cancel)) { model.pendingRemoveId = nil }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(PosInk.secondary)
          Button(model.say(.remove)) { model.remove(line.id) }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(PosInk.danger)
        } else {
          Button(model.say(.remove)) { model.pendingRemoveId = line.id }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(PosInk.danger)
        }
      }
    }
    .padding(.vertical, 4)
  }

  private func amountRow(_ label: String, _ value: Double) -> some View {
    HStack {
      Text(label)
        .foregroundStyle(PosInk.secondary)
      Spacer(minLength: 8)
      Text("\(PosMoney.text(value)) IQD")
        .font(.title3.weight(.semibold).monospacedDigit())
        .foregroundStyle(PosInk.ink)
    }
  }

  private func qtyButton(_ title: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(title)
        .font(.body.weight(.bold))
        .foregroundStyle(PosInk.indigo)
        .frame(width: 36, height: 36)
        .background(PosInk.indigo.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
    .buttonStyle(.plain)
  }

  private func emptyCopy(_ text: String) -> some View {
    Text(text)
      .font(.body)
      .foregroundStyle(PosInk.secondary)
      .multilineTextAlignment(.leading)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .padding(12)
  }
}

struct CashTenderSheet: View {
  @ObservedObject var model: PosTillModel

  var body: some View {
    ZStack {
      PosInk.canvas.ignoresSafeArea()
      ScrollView {
        VStack(alignment: .leading, spacing: 12) {
          Text("Cash")
            .font(.title2.weight(.semibold))
            .foregroundStyle(PosInk.ink)
          Text("\(PosMoney.text(model.total)) IQD")
            .font(.largeTitle.weight(.semibold).monospacedDigit())
            .foregroundStyle(PosInk.ink)
          Text("Total")
            .font(.subheadline)
            .foregroundStyle(PosInk.secondary)
          Text("Amount received (IQD)")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(PosInk.ink)
          TextField("0", text: Binding(
            get: { model.receivedText },
            set: { model.setReceived($0) }
          ))
          .keyboardType(.numberPad)
          .font(.title.weight(.semibold).monospacedDigit())
          .padding(12)
          .background(Color.white)
          .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
          Text("Change \(PosMoney.text(model.change)) IQD")
            .font(.title3.weight(.semibold).monospacedDigit())
            .foregroundStyle(model.canFinish ? PosInk.good : PosInk.secondary)
          Text("Quick cash")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(PosInk.ink)
          LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
            ForEach(PosTillModel.quickCash, id: \.self) { amount in
              Button {
                model.addCash(amount)
              } label: {
                Text(PosMoney.text(amount))
                  .font(.body.weight(.semibold).monospacedDigit())
                  .foregroundStyle(PosInk.ink)
                  .frame(maxWidth: .infinity)
                  .padding(.vertical, 10)
                  .background(Color.white)
                  .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
              }
              .buttonStyle(.plain)
            }
          }
          if let note = model.tenderNote {
            Text(note)
              .font(.body)
              .foregroundStyle(PosInk.ink)
              .fixedSize(horizontal: false, vertical: true)
          }
          HStack(spacing: 8) {
            PosTextButton(title: "Clear", enabled: true) { model.clearReceived() }
            PosTextButton(title: "Close", enabled: true) { model.showingTender = false }
          }
          PosPrimaryButton(title: "Complete sale", enabled: model.canFinish) {
            model.confirmTender()
          }
          .accessibilityIdentifier("cashier_complete_sale")
          if let saveError = model.saveError {
            Text(saveError)
              .font(.footnote)
              .foregroundStyle(PosInk.danger)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
        .padding(16)
      }
    }
    .accessibilityIdentifier("pos_cash_tender")
  }
}

struct PosChip: View {
  let title: String
  let selected: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Text(title)
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(selected ? Color.white : PosInk.ink)
        .lineLimit(1)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(selected ? PosInk.indigo : PosInk.indigo.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
    .buttonStyle(.plain)
  }
}

struct PosPrimaryButton: View {
  let title: String
  let enabled: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Text(title)
        .font(.body.weight(.semibold))
        .foregroundStyle(Color.white)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(PosInk.indigo.opacity(enabled ? 1 : 0.35))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
    .buttonStyle(.plain)
    .disabled(!enabled)
  }
}

struct PosTextButton: View {
  let title: String
  let enabled: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Text(title)
        .font(.body.weight(.semibold))
        .foregroundStyle(enabled ? PosInk.indigo : PosInk.secondary)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
    }
    .buttonStyle(.plain)
    .disabled(!enabled)
  }
}

final class TillGlassSearchView: UIView {
  let effectView = UIVisualEffectView()
  let field = UITextField()

  override init(frame: CGRect) {
    super.init(frame: frame)
    clipsToBounds = true
    layer.cornerRadius = 12
    layer.cornerCurve = .continuous
    effectView.frame = bounds
    effectView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    field.borderStyle = .none
    field.backgroundColor = .clear
    field.font = .systemFont(ofSize: 17)
    field.textColor = UIColor(red: 28.0 / 255.0, green: 28.0 / 255.0, blue: 30.0 / 255.0, alpha: 1)
    field.tintColor = PosInk.uiIndigo
    field.autocorrectionType = .no
    field.autocapitalizationType = .none
    field.returnKeyType = .search
    field.accessibilityLabel = "Search for Product"
    field.attributedPlaceholder = NSAttributedString(
      string: "Search for Product",
      attributes: [
        .foregroundColor: UIColor(red: 107.0 / 255.0, green: 107.0 / 255.0, blue: 112.0 / 255.0, alpha: 1),
      ]
    )
    effectView.contentView.addSubview(field)
    addSubview(effectView)
    applyEffect()
    let tap = UITapGestureRecognizer(target: self, action: #selector(focusField))
    tap.cancelsTouchesInView = false
    addGestureRecognizer(tap)
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    effectView.frame = bounds
    field.frame = effectView.contentView.bounds.insetBy(dx: 12, dy: 0)
  }

  override var intrinsicContentSize: CGSize {
    CGSize(width: UIView.noIntrinsicMetric, height: 48)
  }

  func setPlaceholder(_ value: String) {
    field.accessibilityLabel = value
    field.attributedPlaceholder = NSAttributedString(
      string: value,
      attributes: [
        .foregroundColor: UIColor(red: 107.0 / 255.0, green: 107.0 / 255.0, blue: 112.0 / 255.0, alpha: 1),
      ]
    )
  }

  func applyDirection(rtl: Bool) {
    let attribute: UISemanticContentAttribute = rtl ? .forceRightToLeft : .forceLeftToRight
    semanticContentAttribute = attribute
    effectView.semanticContentAttribute = attribute
    field.semanticContentAttribute = attribute
    field.textAlignment = .natural
  }

  @objc private func focusField() {
    field.becomeFirstResponder()
  }

  private func applyEffect() {
    if #available(iOS 26.0, *) {
      let glass = UIGlassEffect(style: .regular)
      glass.isInteractive = true
      glass.tintColor = PosInk.uiIndigo.withAlphaComponent(0.12)
      effectView.effect = glass
    } else {
      effectView.effect = UIBlurEffect(style: .systemUltraThinMaterialLight)
    }
  }
}

struct TillGlassSearch: UIViewRepresentable {
  @Binding var text: String
  var placeholder: String
  var onFocus: (Bool) -> Void

  func makeCoordinator() -> Coordinator {
    Coordinator(text: $text, onFocus: onFocus)
  }

  func makeUIView(context: Context) -> TillGlassSearchView {
    let view = TillGlassSearchView()
    view.field.delegate = context.coordinator
    view.field.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .editingChanged)
    return view
  }

  func updateUIView(_ uiView: TillGlassSearchView, context: Context) {
    if uiView.field.text != text {
      uiView.field.text = text
    }
    uiView.setPlaceholder(placeholder)
    uiView.applyDirection(rtl: context.environment.layoutDirection == .rightToLeft)
    context.coordinator.text = $text
    context.coordinator.onFocus = onFocus
  }

  final class Coordinator: NSObject, UITextFieldDelegate {
    var text: Binding<String>
    var onFocus: (Bool) -> Void

    init(text: Binding<String>, onFocus: @escaping (Bool) -> Void) {
      self.text = text
      self.onFocus = onFocus
    }

    @objc func changed(_ field: UITextField) {
      text.wrappedValue = field.text ?? ""
    }

    func textFieldDidBeginEditing(_ textField: UITextField) {
      onFocus(true)
    }

    func textFieldDidEndEditing(_ textField: UITextField) {
      onFocus(false)
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
      textField.resignFirstResponder()
      return true
    }
  }
}
