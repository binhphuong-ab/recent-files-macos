import AppKit
import UniformTypeIdentifiers

/// Icon tự vẽ cho các định dạng mà icon hệ thống chỉ là tờ giấy trắng trơn (Markdown, PDF, EPUB, HTML, ZIP khi
/// app mặc định không có icon riêng). Vẽ bằng vector nên sắc nét ở mọi cỡ (30 pt trong danh
/// sách, 40 pt ở cột xem trước).
enum DocIcons {
    static func icon(for ext: String) -> NSImage? {
        switch ext {
        case "md", "markdown", "mdown", "mkd", "mkdn":
            return page { rect in markdownBadge(in: rect) }
        case "pdf":
            // Cùng kiểu với cả bộ: trang trắng, nhãn đỏ dưới đáy, chữ trắng.
            // Ô đỏ góc vuông (không bo) cho khác các loại kia.
            return page { rect in textBadge("PDF", color: NSColor(srgbRed: 0.80, green: 0.18, blue: 0.16, alpha: 1),
                                            cornerRadius: 0, in: rect) }
        case "epub":
            // Nhãn vàng, chữ đen — tách hẳn khỏi PDF (đỏ) và Markdown (xám đậm).
            return page { rect in
                textBadge("EPUB", color: NSColor(srgbRed: 0.98, green: 0.78, blue: 0.10, alpha: 1),
                          textColor: NSColor(white: 0.08, alpha: 1), fontSize: 6.4, in: rect)
            }
        case "html", "htm":
            // Cam của logo HTML5, chữ trắng.
            return page { rect in
                textBadge("HTML", color: NSColor(srgbRed: 0.89, green: 0.31, blue: 0.15, alpha: 1),
                          fontSize: 6.4, in: rect)
            }
        case "zip", "rar", "7z":
            // Nâu "thùng hàng" cho file nén, chữ trắng; ghi đúng đuôi (ZIP / RAR / 7Z).
            // .dmg giữ icon ổ đĩa của hệ thống.
            return page { rect in
                textBadge(ext.uppercased(), color: NSColor(srgbRed: 0.55, green: 0.40, blue: 0.29, alpha: 1),
                          in: rect)
            }
        default:
            return nil
        }
    }

    // MARK: - Tờ giấy

    /// Khung 32×32 (toạ độ lật: y đi xuống). Tờ giấy gấp góc phải trên, vài dòng chữ mờ,
    /// nhãn màu nằm ngang phía dưới và chìa ra hai bên mép giấy giống icon tài liệu của macOS.
    private static func page(badge: @escaping (NSRect) -> Void) -> NSImage {
        NSImage(size: NSSize(width: 32, height: 32), flipped: true) { _ in
            drawSheet(dx: 0, dy: 0)
            badge(NSRect(x: 3, y: 17, width: 26, height: 10))
            return true
        }
    }

    /// Một tờ giấy gấp góc (khung 32×32, lệch đi dx/dy) với ba dòng chữ mờ.
    private static func drawSheet(dx: CGFloat, dy: CGFloat, shade: CGFloat = 1) {
        let left: CGFloat = 6 + dx, right: CGFloat = 26 + dx, top: CGFloat = 2 + dy, bottom: CGFloat = 30 + dy
        let fold: CGFloat = 6

        let sheet = NSBezierPath()
        sheet.move(to: NSPoint(x: left, y: top))
        sheet.line(to: NSPoint(x: right - fold, y: top))
        sheet.line(to: NSPoint(x: right, y: top + fold))
        sheet.line(to: NSPoint(x: right, y: bottom))
        sheet.line(to: NSPoint(x: left, y: bottom))
        sheet.close()

        // Bóng đổ rất nhẹ cho tờ giấy nổi trên nền tối lẫn nền sáng.
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.25)
        shadow.shadowOffset = NSSize(width: 0, height: -0.5)
        shadow.shadowBlurRadius = 1
        shadow.set()
        NSGradient(starting: NSColor(white: shade, alpha: 1), ending: NSColor(white: 0.93 * shade, alpha: 1))!
            .draw(in: sheet, angle: 90)
        NSGraphicsContext.restoreGraphicsState()

        NSColor.black.withAlphaComponent(0.18).setStroke()
        sheet.lineWidth = 0.5
        sheet.stroke()

        // Góc gấp.
        let flap = NSBezierPath()
        flap.move(to: NSPoint(x: right - fold, y: top))
        flap.line(to: NSPoint(x: right - fold, y: top + fold))
        flap.line(to: NSPoint(x: right, y: top + fold))
        flap.close()
        NSColor(white: 0.84 * shade, alpha: 1).setFill()
        flap.fill()
        NSColor.black.withAlphaComponent(0.18).setStroke()
        flap.lineWidth = 0.5
        flap.stroke()

        // Dòng chữ mờ.
        NSColor(white: 0.80 * shade, alpha: 1).setFill()
        for (i, w) in [CGFloat(9), 12, 10].enumerated() {
            NSBezierPath(roundedRect: NSRect(x: left + 3, y: 7 + dy + CGFloat(i) * 2.6, width: w, height: 1.1),
                         xRadius: 0.55, yRadius: 0.55).fill()
        }
    }

    // MARK: - Icon cho từng nhóm ở thanh bên

    private static var kindCache: [FileKind: NSImage] = [:]

    /// Icon của một nhóm định dạng — thanh bên chỉ hiện icon, không có chữ.
    static func kindIcon(_ kind: FileKind) -> NSImage {
        if let img = kindCache[kind] { return img }
        let img: NSImage
        switch kind {
        case .all:        img = stackIcon()
        case .markdown:   img = icon(for: "md")!
        case .pdf:        img = icon(for: "pdf")!
        // Word / Excel / PowerPoint: dùng icon tài liệu do hệ thống cung cấp (của bộ Office đã cài)
        // — trùng với icon trong danh sách file.
        case .word:       img = systemIcon("docx")
        case .excel:      img = systemIcon("xlsx")
        case .powerpoint: img = systemIcon("pptx")
        case .html:       img = icon(for: "html")!
        case .ebook:      img = icon(for: "epub")!
        case .archive:    img = icon(for: "zip")!
        }
        kindCache[kind] = img
        return img
    }

    private static func systemIcon(_ ext: String) -> NSImage {
        NSWorkspace.shared.icon(for: UTType(filenameExtension: ext) ?? .data)
    }

    /// "Tất cả tài liệu": hai tờ giấy chồng nhau, tờ trước có ba ô màu (PDF, Word, Excel).
    private static func stackIcon() -> NSImage {
        NSImage(size: NSSize(width: 32, height: 32), flipped: true) { _ in
            drawSheet(dx: 2.5, dy: -1.5, shade: 0.86)
            drawSheet(dx: -1.5, dy: 1, shade: 1)
            let colors = [
                NSColor(srgbRed: 0.89, green: 0.20, blue: 0.18, alpha: 1),
                NSColor(srgbRed: 0.17, green: 0.34, blue: 0.60, alpha: 1),
                NSColor(srgbRed: 0.13, green: 0.45, blue: 0.27, alpha: 1),
            ]
            for (i, c) in colors.enumerated() {
                c.setFill()
                NSBezierPath(roundedRect: NSRect(x: 7 + CGFloat(i) * 5.2, y: 20.5, width: 4.2, height: 4.2),
                             xRadius: 1, yRadius: 1).fill()
            }
            return true
        }
    }

    // MARK: - Nhãn

    private static func textBadge(_ text: String, color: NSColor, textColor: NSColor = .white,
                                  fontSize: CGFloat = 7.2, cornerRadius: CGFloat = 2.2, in rect: NSRect) {
        fillBadge(color, cornerRadius: cornerRadius, in: rect)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: fontSize, weight: .heavy),
            .foregroundColor: textColor,
            .kern: 0.4,
        ]
        let s = NSAttributedString(string: text, attributes: attrs)
        let size = s.size()
        s.draw(at: NSPoint(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2))
    }

    /// Biểu tượng Markdown quen thuộc: chữ M và mũi tên chỉ xuống, trắng trên nền xám đậm.
    private static func markdownBadge(in rect: NSRect) {
        fillBadge(NSColor(srgbRed: 0.16, green: 0.18, blue: 0.22, alpha: 1), in: rect)
        NSColor.white.setStroke()
        NSColor.white.setFill()

        let h: CGFloat = 4.6                         // chiều cao chữ M và mũi tên
        let y0 = rect.midY - h / 2, y1 = rect.midY + h / 2
        let mx = rect.midX - 6.2                     // mép trái chữ M
        let m = NSBezierPath()
        m.move(to: NSPoint(x: mx, y: y1))
        m.line(to: NSPoint(x: mx, y: y0))
        m.line(to: NSPoint(x: mx + 2.6, y: y0 + 2.6))
        m.line(to: NSPoint(x: mx + 5.2, y: y0))
        m.line(to: NSPoint(x: mx + 5.2, y: y1))
        m.lineWidth = 1.3
        m.lineJoinStyle = .miter
        m.lineCapStyle = .butt
        m.stroke()

        let ax = rect.midX + 3.6                     // trục mũi tên
        let shaft = NSBezierPath()
        shaft.move(to: NSPoint(x: ax, y: y0))
        shaft.line(to: NSPoint(x: ax, y: y1 - 1.6))
        shaft.lineWidth = 1.3
        shaft.stroke()
        let head = NSBezierPath()
        head.move(to: NSPoint(x: ax - 2.2, y: y1 - 2.2))
        head.line(to: NSPoint(x: ax + 2.2, y: y1 - 2.2))
        head.line(to: NSPoint(x: ax, y: y1 + 0.2))
        head.close()
        head.fill()
    }

    private static func fillBadge(_ color: NSColor, cornerRadius: CGFloat = 2.2, in rect: NSRect) {
        let path = NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius)
        NSGradient(starting: color.blended(withFraction: 0.12, of: .white) ?? color,
                   ending: color)!.draw(in: path, angle: 90)
    }
}
