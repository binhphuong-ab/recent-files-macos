import AppKit
import UniformTypeIdentifiers

struct FileEntry: Identifiable, Hashable, Codable {
    let path: String
    let name: String
    let ext: String
    let kind: FileKind
    let folderDisplay: String
    let size: Int64
    let modified: Date?
    let added: Date?
    let created: Date?
    let tags: [String]

    var id: String { path }
    var url: URL { URL(fileURLWithPath: path) }

    func date(_ field: DateField) -> Date? {
        switch field {
        case .modified: return modified
        case .added:    return added ?? created
        case .created:  return created
        }
    }
}

struct FileSection: Identifiable {
    let id: String        // tiêu đề nhóm, cũng là khoá
    let items: [FileEntry]
}

/// Quy tắc bỏ qua đường dẫn (node_modules, ~/Library, bên trong .app, file ẩn…).
struct PathFilter {
    let home: String
    let names: Set<String>          // tên thư mục bỏ qua ở bất kỳ cấp nào
    let prefixes: [String]          // đường dẫn tuyệt đối bỏ qua
    let includeVolumes: Bool

    // Thư mục sinh ra khi build code — gần như không bao giờ chứa tài liệu của người dùng.
    static let defaultRules = """
    node_modules
    build
    dist
    out
    target
    venv
    DerivedData
    Pods
    site-packages
    __pycache__
    Backups.backupdb
    Application Support
    Caches
    Logs
    """

    init(rules: String, includeVolumes: Bool) {
        home = NSHomeDirectory()
        var names = Set<String>(), prefixes = [String]()
        for raw in rules.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            if line.hasPrefix("/") || line.hasPrefix("~") {
                var p = (line as NSString).expandingTildeInPath
                if !p.hasSuffix("/") { p += "/" }
                prefixes.append(p)
            } else {
                names.insert(line)
            }
        }
        self.names = names
        self.prefixes = prefixes
        self.includeVolumes = includeVolumes
    }

    func accepts(_ path: String) -> Bool {
        let inHome = path.hasPrefix(home + "/")
        guard inHome || (includeVolumes && path.hasPrefix("/Volumes/")) else { return false }
        if inHome && path.hasPrefix(home + "/Library/") {
            // iCloud Drive và Google Drive/OneDrive/Dropbox nằm trong ~/Library — giữ lại.
            guard path.hasPrefix(home + "/Library/Mobile Documents/")
                    || path.hasPrefix(home + "/Library/CloudStorage/") else { return false }
        }
        for p in prefixes where path.hasPrefix(p) { return false }
        let comps = path.split(separator: "/")
        for (i, c) in comps.enumerated() {
            if c.hasPrefix(".") { return false }
            if c.hasPrefix("~$") { return false }                 // file khoá tạm của Office
            if names.contains(String(c)) { return false }
            if i < comps.count - 1 {
                // không lục bên trong gói (.app, .bundle, thư viện Ảnh…)
                if c.hasSuffix(".app") || c.hasSuffix(".bundle") || c.hasSuffix(".framework")
                    || c.hasSuffix(".photoslibrary") || c.hasSuffix(".xcodeproj") { return false }
            }
        }
        return true
    }

    func folderDisplay(_ path: String) -> String {
        var dir = (path as NSString).deletingLastPathComponent
        let icloud = home + "/Library/Mobile Documents/com~apple~CloudDocs"
        let cloud = home + "/Library/CloudStorage/"
        if dir.hasPrefix(icloud) {
            dir = "iCloud Drive" + dir.dropFirst(icloud.count)
        } else if dir.hasPrefix(cloud) {
            dir = String(dir.dropFirst(cloud.count))
        } else if dir == home || dir.hasPrefix(home + "/") {
            dir = "~" + dir.dropFirst(home.count)
        }
        return dir
    }
}

enum IconCache {
    private static var cache: [String: NSImage] = [:]
    static func icon(_ ext: String) -> NSImage {
        if let img = cache[ext] { return img }
        let type = UTType(filenameExtension: ext) ?? .data
        let img = DocIcons.icon(for: ext) ?? NSWorkspace.shared.icon(for: type)
        cache[ext] = img
        return img
    }
}

enum Fmt {
    private static let time: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "vi_VN"); f.dateFormat = "HH:mm"; return f
    }()
    private static let dayTime: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "vi_VN"); f.dateFormat = "dd/MM HH:mm"; return f
    }()
    private static let full: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "vi_VN"); f.dateFormat = "dd/MM/yyyy"; return f
    }()
    private static let long: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "vi_VN"); f.dateFormat = "HH:mm, dd/MM/yyyy"; return f
    }()
    private static let bytes: ByteCountFormatter = {
        let f = ByteCountFormatter(); f.countStyle = .file; return f
    }()

    static func date(_ d: Date?) -> String {
        guard let d else { return "—" }
        let cal = Calendar.current
        if cal.isDateInToday(d) { return time.string(from: d) }
        if cal.isDate(d, equalTo: Date(), toGranularity: .year) { return dayTime.string(from: d) }
        return full.string(from: d)
    }
    static func longDate(_ d: Date?) -> String { d.map { long.string(from: $0) } ?? "—" }
    static func size(_ n: Int64) -> String { bytes.string(fromByteCount: n) }

    private static let weekday: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "vi_VN"); f.dateFormat = "EEEE, dd/MM"; return f
    }()

    /// Nhóm theo dòng thời gian: Hôm nay, Hôm qua, từng ngày trong tuần qua, rồi từng tháng.
    /// Tiêu đề nhóm của một ngày: Hôm nay, Hôm qua, thứ trong tuần, rồi "Tháng M, yyyy".
    static func sectionKey(_ d: Date?) -> String {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        let yesterday = cal.date(byAdding: .day, value: -1, to: today)!
        let week = cal.date(byAdding: .day, value: -6, to: today)!
        guard let d else { return "Không rõ ngày" }
        if d >= today { return "Hôm nay" }
        if d >= yesterday { return "Hôm qua" }
        if d >= week { return weekday.string(from: d).capitalized(with: Locale(identifier: "vi_VN")) }
        let c = cal.dateComponents([.month, .year], from: d)
        return "Tháng \(c.month!), \(c.year!)"
    }

    static func sections(_ items: [FileEntry], field: DateField) -> [FileSection] {
        let key = sectionKey
        var out: [FileSection] = []
        var current: [FileEntry] = []
        var currentKey: String?
        for e in items {
            let k = key(e.date(field))
            if k != currentKey {
                if let ck = currentKey { out.append(FileSection(id: ck, items: current)) }
                currentKey = k; current = []
            }
            current.append(e)
        }
        if let ck = currentKey { out.append(FileSection(id: ck, items: current)) }
        return out
    }
}
