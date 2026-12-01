import AppKit

/// Icon tự vẽ cho các định dạng mà icon hệ thống chỉ là tờ giấy trắng trơn (Markdown, PDF, EPUB, HTML, ZIP khi
/// app mặc định không có icon riêng). Vẽ bằng vector nên sắc nét ở mọi cỡ (30 pt trong danh
/// sách, 40 pt ở cột xem trước).
enum DocIcons {
    static func icon(for ext: String) -> NSImage? {
        switch ext {
        case "md", "markdown", "mdown", "mkd", "mkdn":
            return page { rect in markdownBadge(in: rect) }
        case "pdf":
            return page { rect in textBadge("PDF", color: NSColor(srgbRed: 0.89, green: 0.20, blue: 0.18, alpha: 1), in: rect) }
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
        let img = NSImage(size: NSSize(width: 32, height: 32), flipped: true) { _ in
            let left: CGFloat = 6, right: CGFloat = 26, top: CGFloat = 2, bottom: CGFloat = 30, fold: CGFloat = 6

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
            NSGradient(starting: .white, ending: NSColor(white: 0.93, alpha: 1))!.draw(in: sheet, angle: 90)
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
            NSColor(white: 0.84, alpha: 1).setFill()
            flap.fill()
            NSColor.black.withAlphaComponent(0.18).setStroke()
            flap.lineWidth = 0.5
            flap.stroke()

            // Dòng chữ mờ.
            NSColor(white: 0.80, alpha: 1).setFill()
            for (i, w) in [CGFloat(9), 12, 10].enumerated() {
                NSBezierPath(roundedRect: NSRect(x: left + 3, y: 7 + CGFloat(i) * 2.6, width: w, height: 1.1),
                             xRadius: 0.55, yRadius: 0.55).fill()
            }

            badge(NSRect(x: 3, y: 17, width: 26, height: 10))
            return true
        }
        return img
    }

    // MARK: - Nhãn

    private static func textBadge(_ text: String, color: NSColor, textColor: NSColor = .white,
                                  fontSize: CGFloat = 7.2, in rect: NSRect) {
        fillBadge(color, in: rect)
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

    private static func fillBadge(_ color: NSColor, in rect: NSRect) {
        let path = NSBezierPath(roundedRect: rect, xRadius: 2.2, yRadius: 2.2)
        NSGradient(starting: color.blended(withFraction: 0.12, of: .white) ?? color,
                   ending: color)!.draw(in: path, angle: 90)
    }
}
