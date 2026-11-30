import CoreText
import PDFKit
import UIKit

/// Mise en page PDF A4 : texte qui s'écoule de page en page, tableaux simples, images
/// et pages PDF jointes. Sobre et lisible à l'impression (noir sur blanc, un seul accent).
final class PDFComposer {
    static let pageRect = CGRect(x: 0, y: 0, width: 595.2, height: 841.8)
    static let margin: CGFloat = 48
    static let footerHeight: CGFloat = 36

    static let ink = UIColor(hex: 0x152326)
    static let secondary = UIColor(hex: 0x55686C)
    static let accent = UIColor(hex: 0x096A70)
    static let rule = UIColor(hex: 0xD5DDE0)

    enum Style {
        case title
        case heading
        case body
        case bodyBold
        case small
        case caption

        var font: UIFont {
            switch self {
            case .title: return .systemFont(ofSize: 22, weight: .bold)
            case .heading: return .systemFont(ofSize: 13, weight: .semibold)
            case .body: return .systemFont(ofSize: 10.5, weight: .regular)
            case .bodyBold: return .systemFont(ofSize: 10.5, weight: .semibold)
            case .small: return .systemFont(ofSize: 9, weight: .regular)
            case .caption: return .systemFont(ofSize: 8, weight: .regular)
            }
        }
    }

    private let context: UIGraphicsPDFRendererContext
    private let footerText: String
    private let totalPages: Int
    private(set) var pageNumber = 0
    private(set) var y: CGFloat = 0

    var contentWidth: CGFloat { Self.pageRect.width - 2 * Self.margin }
    private var bottom: CGFloat { Self.pageRect.height - Self.margin - Self.footerHeight }

    init(context: UIGraphicsPDFRendererContext, footerText: String, totalPages: Int) {
        self.context = context
        self.footerText = footerText
        self.totalPages = totalPages
    }

    func beginPage() {
        context.beginPage()
        pageNumber += 1
        y = Self.margin
        let footerY: CGFloat = Self.pageRect.height - Self.margin - 22
        Self.rule.setStroke()
        let line = UIBezierPath()
        line.move(to: CGPoint(x: Self.margin, y: footerY - 8))
        line.addLine(to: CGPoint(x: Self.pageRect.width - Self.margin, y: footerY - 8))
        line.lineWidth = 0.5
        line.stroke()
        draw(footerText, style: .caption, color: Self.secondary, in: CGRect(x: Self.margin, y: footerY, width: contentWidth - 70, height: 24))
        let pages: String = totalPages > 0 ? "\(pageNumber) / \(totalPages)" : "\(pageNumber)"
        draw(pages, style: .caption, color: Self.secondary, in: CGRect(x: Self.pageRect.width - Self.margin - 80, y: footerY, width: 80, height: 14), alignment: .right)
    }

    /// Passe à la page suivante si la hauteur demandée ne tient plus.
    func ensure(_ height: CGFloat) {
        if y + height > bottom { beginPage() }
    }

    func space(_ amount: CGFloat) {
        y += amount
    }

    private func attributed(_ text: String, style: Style, color: UIColor, alignment: NSTextAlignment = .left) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = alignment
        paragraph.lineBreakMode = .byWordWrapping
        paragraph.lineSpacing = 1.5
        return NSAttributedString(string: text, attributes: [.font: style.font, .foregroundColor: color, .paragraphStyle: paragraph])
    }

    func height(of text: String, style: Style, width: CGFloat) -> CGFloat {
        ceil(attributed(text, style: style, color: Self.ink).boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height)
    }

    private func draw(_ text: String, style: Style, color: UIColor, in rect: CGRect, alignment: NSTextAlignment = .left) {
        attributed(text, style: style, color: color, alignment: alignment).draw(with: rect, options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
    }

    /// Texte de longueur quelconque : il continue sur les pages suivantes si nécessaire.
    func text(_ text: String, style: Style = .body, color: UIColor = PDFComposer.ink, indent: CGFloat = 0, spacingAfter: CGFloat = 6) {
        guard !text.isEmpty else { return }
        let string: NSAttributedString = attributed(text, style: style, color: color)
        let framesetter: CTFramesetter = CTFramesetterCreateWithAttributedString(string)
        var location = 0
        let width: CGFloat = contentWidth - indent
        while location < string.length {
            if bottom - y < style.font.lineHeight + 2 { beginPage() }
            let available = CGSize(width: width, height: bottom - y)
            var fit = CFRange()
            let size: CGSize = CTFramesetterSuggestFrameSizeWithConstraints(framesetter, CFRange(location: location, length: 0), nil, available, &fit)
            guard fit.length > 0 else {
                beginPage()
                continue
            }
            let rect = CGRect(x: Self.margin + indent, y: y, width: width, height: ceil(size.height))
            let cg: CGContext = context.cgContext
            cg.saveGState()
            cg.textMatrix = .identity
            cg.translateBy(x: 0, y: rect.maxY + rect.minY)
            cg.scaleBy(x: 1, y: -1)
            let frame: CTFrame = CTFramesetterCreateFrame(framesetter, CFRange(location: location, length: fit.length), CGPath(rect: rect, transform: nil), nil)
            CTFrameDraw(frame, cg)
            cg.restoreGState()
            y += ceil(size.height)
            location += fit.length
        }
        y += spacingAfter
    }

    func heading(_ title: String) {
        ensure(46)
        y += 10
        draw(title.uppercased(), style: .heading, color: Self.accent, in: CGRect(x: Self.margin, y: y, width: contentWidth, height: 18))
        y += 20
        rule()
        y += 8
    }

    func rule() {
        Self.rule.setStroke()
        let line = UIBezierPath()
        line.move(to: CGPoint(x: Self.margin, y: y))
        line.addLine(to: CGPoint(x: Self.pageRect.width - Self.margin, y: y))
        line.lineWidth = 0.5
        line.stroke()
    }

    /// Bandeau de titre de la première page.
    func banner(title: String, subtitle: String, detail: String) {
        let height: CGFloat = 104
        Self.accent.setFill()
        UIBezierPath(roundedRect: CGRect(x: Self.margin, y: y, width: contentWidth, height: height), cornerRadius: 10).fill()
        draw(subtitle.uppercased(), style: .small, color: UIColor.white.withAlphaComponent(0.85), in: CGRect(x: Self.margin + 20, y: y + 18, width: contentWidth - 40, height: 14))
        draw(title, style: .title, color: .white, in: CGRect(x: Self.margin + 20, y: y + 34, width: contentWidth - 40, height: 30))
        draw(detail, style: .body, color: UIColor.white.withAlphaComponent(0.92), in: CGRect(x: Self.margin + 20, y: y + 70, width: contentWidth - 40, height: 16))
        y += height + 14
    }

    /// Lignes « libellé : valeur » sur deux colonnes.
    func facts(_ rows: [(label: String, value: String)]) {
        let labelWidth: CGFloat = 150
        for row in rows {
            let valueHeight: CGFloat = height(of: row.value, style: .bodyBold, width: contentWidth - labelWidth)
            let rowHeight: CGFloat = max(16, valueHeight) + 5
            ensure(rowHeight)
            draw(row.label, style: .body, color: Self.secondary, in: CGRect(x: Self.margin, y: y, width: labelWidth - 8, height: rowHeight))
            draw(row.value, style: .bodyBold, color: Self.ink, in: CGRect(x: Self.margin + labelWidth, y: y, width: contentWidth - labelWidth, height: rowHeight))
            y += rowHeight
        }
    }

    struct Column {
        var text: String
        /// Part de la largeur utile, de 0 à 1.
        var fraction: CGFloat
        var alignment: NSTextAlignment = .left
        var style: Style = .body
        var color: UIColor = PDFComposer.ink
    }

    /// Une ligne de tableau. Elle ne se coupe pas entre deux pages.
    func row(_ columns: [Column], padding: CGFloat = 5) {
        let widths: [CGFloat] = columns.map { $0.fraction * contentWidth }
        let heights: [CGFloat] = zip(columns, widths).map { height(of: $0.text, style: $0.style, width: $1 - 8) }
        let rowHeight: CGFloat = (heights.max() ?? 14) + padding
        ensure(rowHeight)
        var x: CGFloat = Self.margin
        for (column, width) in zip(columns, widths) {
            draw(column.text, style: column.style, color: column.color, in: CGRect(x: x, y: y, width: width - 8, height: rowHeight), alignment: column.alignment)
            x += width
        }
        y += rowHeight
    }

    /// Image ajustée à la largeur utile et à la hauteur restante (page suivante si elle est trop petite).
    func image(_ image: UIImage, caption: String?) {
        if let caption { text(caption, style: .small, color: Self.secondary, spacingAfter: 4) }
        var available: CGFloat = bottom - y
        if available < 220 {
            beginPage()
            available = bottom - y
        }
        let ratio: CGFloat = min(contentWidth / max(1, image.size.width), available / max(1, image.size.height), 1.0 * contentWidth / max(1, image.size.width))
        let size = CGSize(width: image.size.width * ratio, height: image.size.height * ratio)
        image.draw(in: CGRect(x: Self.margin + (contentWidth - size.width) / 2, y: y, width: size.width, height: size.height))
        y += size.height + 12
    }

    /// Ajoute chaque page d'un PDF joint, une par page du dossier, avec une légende.
    func pdfPages(of document: PDFDocument, caption: String) {
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index) else { continue }
            beginPage()
            let label: String = document.pageCount > 1 ? "\(caption) (\(index + 1)/\(document.pageCount))" : caption
            text(label, style: .small, color: Self.secondary, spacingAfter: 6)
            let bounds: CGRect = page.bounds(for: .mediaBox)
            let available = CGSize(width: contentWidth, height: bottom - y)
            let scale: CGFloat = min(available.width / max(1, bounds.width), available.height / max(1, bounds.height))
            let cg: CGContext = context.cgContext
            cg.saveGState()
            cg.translateBy(x: Self.margin + (available.width - bounds.width * scale) / 2, y: y + bounds.height * scale)
            cg.scaleBy(x: scale, y: -scale)
            cg.translateBy(x: -bounds.minX, y: -bounds.minY)
            page.draw(with: .mediaBox, to: cg)
            cg.restoreGState()
            y = bottom
        }
    }

    /// Rend un document en deux passes : la première compte les pages, la seconde les numérote « n / total ».
    static func render(to url: URL, title: String, footerText: String, body: (PDFComposer) -> Void) throws -> Int {
        var format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [kCGPDFContextTitle as String: title, kCGPDFContextCreator as String: "Garago"]
        var total = 0
        _ = UIGraphicsPDFRenderer(bounds: pageRect, format: format).pdfData { context in
            let composer = PDFComposer(context: context, footerText: footerText, totalPages: 0)
            composer.beginPage()
            body(composer)
            total = composer.pageNumber
        }
        format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [kCGPDFContextTitle as String: title, kCGPDFContextCreator as String: "Garago"]
        try UIGraphicsPDFRenderer(bounds: pageRect, format: format).writePDF(to: url) { context in
            let composer = PDFComposer(context: context, footerText: footerText, totalPages: total)
            composer.beginPage()
            body(composer)
        }
        try? (url as NSURL).setResourceValue(URLFileProtection.complete, forKey: .fileProtectionKey)
        return total
    }
}
