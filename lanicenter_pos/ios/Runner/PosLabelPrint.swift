import UIKit

enum PosLabelPrint {
  static func printOne(name: String, barcode: String, price: String) -> String {
    let page = CGRect(x: 0, y: 0, width: 288, height: 160)
    let data = UIGraphicsPDFRenderer(bounds: page).pdfData { context in
      context.beginPage()
      let title = NSAttributedString(string: name, attributes: [.font: UIFont.systemFont(ofSize: 16, weight: .semibold)])
      let code = NSAttributedString(string: barcode, attributes: [.font: UIFont.monospacedDigitSystemFont(ofSize: 14, weight: .regular)])
      let amount = NSAttributedString(string: "\(price) IQD", attributes: [.font: UIFont.monospacedDigitSystemFont(ofSize: 20, weight: .semibold)])
      title.draw(in: CGRect(x: 16, y: 24, width: 256, height: 40))
      code.draw(in: CGRect(x: 16, y: 72, width: 256, height: 24))
      amount.draw(in: CGRect(x: 16, y: 104, width: 256, height: 32))
    }
    let controller = UIPrintInteractionController.shared
    let info = UIPrintInfo.printInfo()
    info.outputType = .general
    info.jobName = "Price labels"
    controller.printInfo = info
    controller.printingItem = data
    guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first,
          let root = scene.windows.first(where: \.isKeyWindow)?.rootViewController ?? scene.windows.first?.rootViewController else {
      return "Print failed"
    }
    controller.present(animated: true, completionHandler: nil)
    _ = root
    return "The print sheet is open."
  }
}
