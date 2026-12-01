import Foundation

/// Nhóm định dạng hiện ở sidebar. Nhận diện theo đuôi file (ổn định hơn UTI với Markdown).
enum FileKind: String, CaseIterable, Identifiable, Codable {
    case all, markdown, pdf, word, excel, powerpoint, text, html, ebook, archive

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all:        return "Tất cả tài liệu"
        case .markdown:   return "Markdown"
        case .pdf:        return "PDF"
        case .word:       return "Word"
        case .excel:      return "Excel / CSV"
        case .powerpoint: return "PowerPoint"
        case .text:       return "Văn bản"
        case .html:       return "HTML"
        case .ebook:      return "EPUB"
        case .archive:    return "Nén (ZIP…)"
        }
    }

    var symbol: String {
        switch self {
        case .all:        return "tray.full"
        case .markdown:   return "text.document"
        case .pdf:        return "doc.richtext"
        case .word:       return "doc.text"
        case .excel:      return "tablecells"
        case .powerpoint: return "rectangle.on.rectangle.angled"
        case .text:       return "doc.plaintext"
        case .html:       return "chevron.left.forwardslash.chevron.right"
        case .ebook:      return "book"
        case .archive:    return "archivebox"
        }
    }

    var extensions: [String] {
        switch self {
        case .all:        return []
        case .markdown:   return ["md", "markdown", "mdown", "mkd", "mkdn"]
        case .pdf:        return ["pdf"]
        case .word:       return ["doc", "docx", "dotx", "rtf", "odt", "pages"]
        case .excel:      return ["xls", "xlsx", "xlsm", "csv", "tsv", "numbers", "ods"]
        case .powerpoint: return ["ppt", "pptx", "key", "odp"]
        case .text:       return ["txt"]
        case .html:       return ["html", "htm"]
        case .ebook:      return ["epub"]
        case .archive:    return ["zip", "rar", "7z", "dmg"]
        }
    }

    /// File nén không tính vào "Tất cả tài liệu".
    /// (Ảnh cố ý không có: trong thư mục code có hàng trăm nghìn icon, làm chậm truy vấn ~7 lần.)
    var countsInAll: Bool { self != .archive && self != .all }

    static let concrete: [FileKind] = allCases.filter { $0 != .all }

    private static let byExtension: [String: FileKind] = {
        var map: [String: FileKind] = [:]
        for kind in concrete { for ext in kind.extensions { map[ext] = kind } }
        return map
    }()

    static func of(extension ext: String) -> FileKind? { byExtension[ext.lowercased()] }

    static var allExtensions: [String] { concrete.flatMap(\.extensions) }
}

/// Các dòng thời gian — ba mốc Spotlight có cho 100% file (đo trên 23k tài liệu).
/// Không dùng "lần cuối mở": macOS chỉ ghi cho ~6% file. Không dùng ngày tạo ghi bên trong
/// tài liệu (kMDItemContentCreationDate): luôn trùng ngày tạo file.
enum DateField: String, CaseIterable, Identifiable {
    case modified, added, created
    var id: String { rawValue }
    var title: String {
        switch self {
        case .modified: return "Sửa"
        case .added:    return "Đến máy"
        case .created:  return "Tạo"
        }
    }
    var help: String {
        switch self {
        case .modified: return "Lần cuối nội dung file thay đổi"
        case .added:    return "Lúc file đến thư mục hiện tại: tải về, nhận qua Zalo, chép vào…"
        case .created:  return "Lúc file được tạo trên ổ đĩa"
        }
    }
}
