import CoreImage.CIFilterBuiltins
import UIKit

/// **A CLAIM LINK ON PAPER (the owner, 2026-12-18).** Print, beside Copy and
/// Share once a link is made: one page with the amount and the link as a QR
/// code, sent straight to the system print sheet. The QR lives only on the
/// paper: it is never drawn on a screen, and never where an address shows
/// (Receive stays QR-free). Whoever holds the card can claim it, and the
/// card says so.
@MainActor
enum ClaimLinkPrint {

    /// A US Letter page, in points.
    static let page = CGRect(x: 0, y: 0, width: 612, height: 792)
    /// The QR's side: three inches, scannable from across a table.
    static let side: CGFloat = 216

    /// Raises the print sheet for `url`'s card, `figure` its amount ("25 USDC").
    static func print(url: String, figure: String) {
        guard let pdf = card(url: url, figure: figure) else { return }
        let info = UIPrintInfo(dictionary: nil)
        info.outputType = .general
        info.jobName = String(localized: "Casberi link")
        let controller = UIPrintInteractionController.shared
        controller.printInfo = info
        controller.printingItem = pdf
        controller.present(animated: true)
        NSLog("claimLinks| print | %d bytes", pdf.count)
    }

    /// The page: the amount, the QR under it, and one line saying what holding it means.
    static func card(url: String, figure: String) -> Data? {
        guard let code = qr(url) else { return nil }
        let ink = UIColor.black
        let title: [NSAttributedString.Key: Any] = [.font: UIFont(name: DSFont.extraBold, size: 40) ?? .boldSystemFont(ofSize: 40),
                                                    .foregroundColor: ink]
        let body: [NSAttributedString.Key: Any] = [.font: UIFont(name: DSFont.regular, size: 15) ?? .systemFont(ofSize: 15),
                                                   .foregroundColor: ink]
        let top: CGFloat = 96
        return UIGraphicsPDFRenderer(bounds: page).pdfData { context in
            context.beginPage()
            let x = (page.width - side) / 2
            let amount = NSAttributedString(string: figure, attributes: title)
            amount.draw(at: CGPoint(x: (page.width - amount.size().width) / 2, y: top))
            let lead = NSAttributedString(string: String(localized: "Scan to claim it."), attributes: body)
            lead.draw(at: CGPoint(x: (page.width - lead.size().width) / 2, y: top + 58))
            // One module a cell, scaled without smoothing so every edge stays sharp.
            let cg = context.cgContext
            cg.interpolationQuality = .none
            code.draw(in: CGRect(x: x, y: top + 100, width: side, height: side))
            let foot = NSAttributedString(string: String(localized: "Anyone holding this card can claim it."), attributes: body)
            foot.draw(at: CGPoint(x: (page.width - foot.size().width) / 2, y: top + 100 + side + 24))
        }
    }

    /// `text` as a QR code, one pixel a module.
    private static func qr(_ text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage,
              let cg = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}
