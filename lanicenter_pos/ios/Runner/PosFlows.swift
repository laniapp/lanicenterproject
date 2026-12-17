import SwiftUI

struct PosLoginView: View {
  @ObservedObject var model: PosTillModel

  var body: some View {
    ZStack {
      PosInk.canvas.ignoresSafeArea()
      VStack(alignment: .leading, spacing: 16) {
        Text(model.say(.till))
          .font(.title.weight(.semibold))
          .foregroundStyle(PosInk.ink)
        Text(model.say(.signIn))
          .font(.title3.weight(.semibold))
          .foregroundStyle(PosInk.ink)
        languageRow
        HStack(spacing: 8) {
          PosChip(title: model.say(.signIn), selected: !model.supplierMode) { model.supplierMode = false }
          PosChip(title: model.say(.supplier), selected: model.supplierMode) { model.supplierMode = true }
        }
        field(model.say(.username), text: $model.username, secure: false)
        if model.challengeId.isEmpty {
          field(model.say(.password), text: $model.password, secure: true)
        } else {
          field(model.say(.authCode), text: $model.authCode, secure: false)
        }
        if let loginError = model.loginError {
          Text(message(loginError))
            .font(.footnote)
            .foregroundStyle(PosInk.danger)
        }
        PosPrimaryButton(title: model.say(.signIn), enabled: true) {
          model.signIn()
        }
      }
      .padding(20)
    }
  }

  private var languageRow: some View {
    HStack(spacing: 8) {
      ForEach(PosLanguage.allCases) { language in
        PosChip(title: language.title, selected: model.language == language) {
          withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
            model.language = language
          }
        }
      }
    }
  }

  private func field(_ title: String, text: Binding<String>, secure: Bool) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(title)
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(PosInk.ink)
      Group {
        if secure {
          SecureField(title, text: text)
        } else {
          TextField(title, text: text)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
        }
      }
      .padding(12)
      .background(Color.white)
      .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
  }

  private func message(_ error: PosLoginError) -> String {
    switch error {
    case .empty: return model.say(.fillFields)
    case .closed: return model.say(.dbClosed)
    case .bad: return model.say(.badLogin)
    case .hashed: return model.say(.hashLogin)
    }
  }
}

struct PosVariantSheet: View {
  @ObservedObject var model: PosTillModel

  var body: some View {
    flowCard {
      Text(model.say(.photo))
        .font(.title3.weight(.semibold))
        .foregroundStyle(PosInk.ink)
      if let product = model.pendingProduct {
        Text(product.needsName ? model.say(.unnamed) : product.displayName)
          .foregroundStyle(PosInk.secondary)
        if product.imagePaths.count > 1 {
          ForEach(product.imagePaths, id: \.self) { path in
            PosChip(title: path, selected: model.variantPick == path) {
              model.variantPick = path
            }
          }
        }
        if product.unitsPerPack > 1 {
          Text("\(model.say(.unitsInPack)) \(product.unitsPerPack)")
            .font(.body.monospacedDigit())
            .foregroundStyle(PosInk.ink)
          HStack(spacing: 8) {
            PosChip(title: model.say(.piece), selected: !model.sellPack) { model.sellPack = false }
            PosChip(title: model.say(.pack), selected: model.sellPack) { model.sellPack = true }
          }
        }
      }
      HStack(spacing: 8) {
        PosTextButton(title: model.say(.cancel), enabled: true) { model.pendingProduct = nil }
        PosPrimaryButton(title: model.say(.add), enabled: true) { model.confirmVariant() }
      }
    }
  }
}

struct PosDiscountSheet: View {
  @ObservedObject var model: PosTillModel
  @State private var draft = ""
  @State private var percent = true

  var body: some View {
    flowCard {
      Text(model.say(.discount))
        .font(.title3.weight(.semibold))
        .foregroundStyle(PosInk.ink)
      HStack(spacing: 8) {
        PosChip(title: model.say(.percent), selected: percent) { percent = true }
        PosChip(title: model.say(.money), selected: !percent) { percent = false }
      }
      TextField("0", text: $draft)
        .keyboardType(.decimalPad)
        .font(.title2.weight(.semibold).monospacedDigit())
        .padding(12)
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
      HStack(spacing: 8) {
        PosTextButton(title: model.say(.clearDiscount), enabled: true) { model.clearDiscount() }
        PosPrimaryButton(title: model.say(.apply), enabled: true) {
          model.applyDiscount(draft, percent: percent)
        }
      }
      PosTextButton(title: model.say(.close), enabled: true) { model.showDiscount = false }
    }
    .onAppear {
      draft = model.discountText
      percent = model.discountIsPercent
    }
  }
}

struct PosTenderChoice: View {
  @ObservedObject var model: PosTillModel

  var body: some View {
    flowCard {
      Text(model.say(.payment))
        .font(.title3.weight(.semibold))
        .foregroundStyle(PosInk.ink)
      Text(model.say(.cashOrCredit))
        .foregroundStyle(PosInk.secondary)
      PosPrimaryButton(title: model.say(.cash), enabled: true) { model.openTender() }
      PosPrimaryButton(title: model.say(.credit), enabled: !model.catalog.customers.isEmpty) {
        model.openCredit()
      }
      if model.catalog.customers.isEmpty {
        Text(model.say(.noCustomers))
          .font(.footnote)
          .foregroundStyle(PosInk.secondary)
      }
      PosTextButton(title: model.say(.close), enabled: true) { model.showTenderChoice = false }
    }
  }
}

struct PosCreditSheet: View {
  @ObservedObject var model: PosTillModel

  var body: some View {
    flowCard {
      Text(model.say(.credit))
        .font(.title3.weight(.semibold))
        .foregroundStyle(PosInk.ink)
      Text(model.say(.customer))
        .foregroundStyle(PosInk.secondary)
      if model.catalog.customers.isEmpty {
        Text(model.say(.noCustomers))
          .foregroundStyle(PosInk.secondary)
      } else {
        ScrollView {
          VStack(alignment: .leading, spacing: 8) {
            ForEach(model.catalog.customers) { customer in
              PosChip(title: customer.name, selected: model.customerId == customer.id) {
                model.customerId = customer.id
              }
            }
          }
        }
        .frame(maxHeight: 240)
      }
      PosPrimaryButton(title: model.say(.completeSale), enabled: model.customerId != nil) {
        model.confirmCredit()
      }
      if let saveError = model.saveError {
        Text(saveError)
          .font(.footnote)
          .foregroundStyle(PosInk.danger)
      }
      PosTextButton(title: model.say(.close), enabled: true) { model.showCredit = false }
    }
  }
}

struct PosReceiptView: View {
  @ObservedObject var model: PosTillModel

  var body: some View {
    ZStack {
      PosInk.canvas.ignoresSafeArea()
      if let receipt = model.receipt {
        ScrollView {
          VStack(alignment: .leading, spacing: 10) {
            Text(model.say(.receipt))
              .font(.title2.weight(.semibold))
              .foregroundStyle(PosInk.ink)
            if let session = model.session {
              Text("\(model.say(.cashier)) \(session.name)")
                .foregroundStyle(PosInk.secondary)
            }
            Text(receipt.method == "credit" ? model.say(.credit) : model.say(.cash))
              .font(.headline)
              .foregroundStyle(PosInk.indigo)
            if !receipt.customerName.isEmpty {
              Text("\(model.say(.customer)) \(receipt.customerName)")
                .foregroundStyle(PosInk.ink)
            }
            ForEach(receipt.lines) { line in
              HStack {
                VStack(alignment: .leading, spacing: 2) {
                  Text(line.name.isEmpty ? model.say(.unnamed) : line.name)
                    .foregroundStyle(PosInk.ink)
                  if !line.variant.isEmpty {
                    Text(line.variant)
                      .font(.footnote)
                      .foregroundStyle(PosInk.secondary)
                  }
                }
                Spacer(minLength: 8)
                Text("\(line.quantity)  \(PosMoney.text(line.lineTotal)) IQD")
                  .font(.body.weight(.semibold).monospacedDigit())
                  .foregroundStyle(PosInk.ink)
              }
            }
            amount(model.say(.subtotal), receipt.subtotal)
            if receipt.discount > 0 {
              amount(model.say(.discount), receipt.discount)
            }
            amount(model.say(.total), receipt.total)
            if receipt.method == "cash" {
              amount(model.say(.amountReceived), receipt.received)
              amount(model.say(.change), receipt.change)
            }
            Text(model.say(.saleSaved))
              .foregroundStyle(PosInk.ink)
            PosSyncLine(model: model)
            PosTextButton(title: model.say(.close), enabled: true) { model.receipt = nil }
            PosPrimaryButton(title: model.say(.newTicket), enabled: true) { model.clearTicket() }
          }
          .padding(16)
        }
      }
    }
  }

  private func amount(_ label: String, _ value: Double) -> some View {
    HStack {
      Text(label).foregroundStyle(PosInk.secondary)
      Spacer(minLength: 8)
      Text("\(PosMoney.text(value)) IQD")
        .font(.title3.weight(.semibold).monospacedDigit())
        .foregroundStyle(PosInk.ink)
    }
  }
}

struct PosSyncLine: View {
  @ObservedObject var model: PosTillModel

  var body: some View {
    let sync = model.catalog.sync
    let text: String = {
      if !sync.opened { return model.say(.syncClosed) }
      if sync.pending == 0 { return model.say(.syncEmpty) }
      return "\(model.say(.syncWaiting)) \(sync.pending)"
    }()
    VStack(alignment: .leading, spacing: 2) {
      Text(text)
        .font(.footnote.monospacedDigit())
        .foregroundStyle(PosInk.secondary)
      if !sync.lastError.isEmpty {
        Text(String(sync.lastError.prefix(120)))
          .font(.footnote)
          .foregroundStyle(PosInk.danger)
          .lineLimit(2)
      }
    }
  }
}

private struct FlowSheet<Content: View>: View {
  let content: Content

  init(@ViewBuilder content: () -> Content) {
    self.content = content()
  }

  var body: some View {
    ZStack {
      Color.black.opacity(0.28).ignoresSafeArea()
      VStack(alignment: .leading, spacing: 12) {
        content
      }
      .padding(16)
      .frame(maxWidth: 520)
      .background(PosInk.canvas)
      .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
      .padding(16)
    }
  }
}

private extension View {
  func flowCard<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
    FlowSheet(content: content)
  }
}
