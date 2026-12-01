import Charts
import SwiftUI

struct ContentView: View {
    @EnvironmentObject var store: Store

    var body: some View {
        NavigationSplitView {
            Sidebar()
                .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 300)
        } content: {
            Timeline()
                .navigationSplitViewColumnWidth(min: 380, ideal: 480)
        } detail: {
            DetailView()
        }
        .searchable(text: $store.searchText, placement: .toolbar,
                    prompt: store.searchContent ? "Tìm trong nội dung file" : "Tìm theo tên, thư mục")
        .toolbar {
            ToolbarItem {
                Toggle(isOn: $store.searchContent) {
                    Label("Tìm trong nội dung", systemImage: "text.magnifyingglass")
                }
                .help("Tìm cả chữ bên trong PDF, Word, Excel, Markdown… (dùng chỉ mục Spotlight)")
            }
            ToolbarItem {
                Picker("Xếp theo", selection: $store.field) {
                    ForEach(DateField.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.menu)
                .help("Mốc thời gian của dòng thời gian")
            }
        }
    }
}

// MARK: - Sidebar

struct Sidebar: View {
    @EnvironmentObject var store: Store

    var body: some View {
        List(selection: Binding(get: { store.kind }, set: { store.kind = $0 ?? .all })) {
            Section("Định dạng") {
                ForEach(FileKind.allCases) { k in
                    Label(k.title, systemImage: k.symbol)
                        .badge(store.counts[k] ?? 0)
                        .tag(k)
                }
            }
            if !store.folders.isEmpty {
                Section("Đang làm việc ở (30 ngày)") {
                    ForEach(store.folders) { f in
                        facetRow(f, symbol: "folder", isOn: store.folder == f.key) {
                            store.folder = store.folder == f.key ? nil : f.key
                        }
                        .help(f.key)
                    }
                }
            }
            if !store.tags.isEmpty {
                Section("Thẻ Finder") {
                    ForEach(store.tags) { t in
                        facetRow(t, symbol: "tag", isOn: store.tag == t.key) {
                            store.tag = store.tag == t.key ? nil : t.key
                        }
                    }
                }
            }
        }
        .listStyle(.sidebar)
    }

    private func facetRow(_ f: Facet, symbol: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Label {
                    Text(f.label).lineLimit(1).truncationMode(.middle)
                } icon: {
                    Image(systemName: isOn ? symbol + ".fill" : symbol)
                        .foregroundStyle(isOn ? Color.accentColor : .secondary)
                }
                Spacer()
                Text("\(f.count)").foregroundStyle(.secondary).monospacedDigit().font(.callout)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fontWeight(isOn ? .semibold : .regular)
    }
}

// MARK: - Dòng thời gian

struct Timeline: View {
    @EnvironmentObject var store: Store

    var body: some View {
        VStack(spacing: 0) {
            ActivityChart()
                .frame(height: 74)
                .padding(.horizontal, 12)
                .padding(.top, 8)
            FilterChips()
            Divider()
            if store.sections.isEmpty {
                emptyState
            } else {
                fileList
            }
        }
        .navigationTitle(store.kind.title)
        .navigationSubtitle(subtitle)
    }

    private var subtitle: String {
        if store.isGathering && store.visibleCount == 0 { return "Đang đọc chỉ mục Spotlight…" }
        var s = "\(store.visibleCount.formatted()) file"
        if store.isGathering { s += " · đang cập nhật…" }
        if store.isSearchingContent { s += " · đang tìm nội dung…" }
        return s
    }

    private var fileList: some View {
        List(selection: $store.selection) {
            ForEach(store.sections) { section in
                Section {
                    ForEach(section.items) { e in
                        FileRow(entry: e, field: store.field)
                            .tag(e.path)
                            .draggable(e.url)
                    }
                } header: {
                    HStack {
                        Text(section.id)
                        Spacer()
                        Text("\(section.items.count)").monospacedDigit()
                    }
                }
            }
            if store.truncated {
                Text("Đang hiện \(store.displayLimit.formatted()) / \(store.visibleCount.formatted()) file mới nhất — gõ tìm hoặc bấm một ngày trên biểu đồ để thu hẹp.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
        }
        .contextMenu(forSelectionType: String.self) { ids in
            if let id = ids.first, let e = store.entry(id) {
                FileMenu(entry: e)
            }
        } primaryAction: { ids in
            for id in ids { if let e = store.entry(id) { store.open(e) } }
        }
    }

    @ViewBuilder private var emptyState: some View {
        if store.isGathering && !store.hasFilters && store.searchText.isEmpty {
            ProgressView("Đang đọc chỉ mục Spotlight…").frame(maxHeight: .infinity)
        } else {
            ContentUnavailableView {
                Label("Không có file nào", systemImage: "doc.questionmark")
            } description: {
                Text(store.hasFilters || !store.searchText.isEmpty
                     ? "Thử bỏ bớt bộ lọc hoặc đổi từ khoá."
                     : "Spotlight chưa có file định dạng này trong thư mục người dùng.")
            } actions: {
                if store.hasFilters { Button("Bỏ bộ lọc") { store.clearFilters() } }
            }
        }
    }
}

struct FileRow: View {
    let entry: FileEntry
    let field: DateField

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: IconCache.icon(entry.ext))
                .resizable()
                .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(entry.name).lineLimit(1).truncationMode(.middle)
                    ForEach(entry.tags.prefix(3), id: \.self) { t in
                        Circle().fill(TagColor.color(t)).frame(width: 7, height: 7).help(t)
                    }
                }
                Text(entry.folderDisplay)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.head)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(Fmt.date(entry.date(field))).font(.caption).monospacedDigit()
                Text(Fmt.size(entry.size)).font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

/// Menu chuột phải dùng chung cho danh sách và ô chi tiết.
struct FileMenu: View {
    @EnvironmentObject var store: Store
    let entry: FileEntry

    var body: some View {
        Button("Mở") { store.open(entry) }
        Menu("Mở bằng") {
            ForEach(store.apps(for: entry), id: \.self) { app in
                Button {
                    store.open(entry, with: app)
                } label: {
                    Label {
                        Text(FileManager.default.displayName(atPath: app.path))
                    } icon: {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: app.path))
                    }
                }
            }
        }
        Divider()
        Button("Hiện trong Finder") { store.reveal(entry) }
        Button("Sao chép đường dẫn") { store.copyPath(entry) }
        Divider()
        Button("Chỉ xem thư mục này") {
            store.folder = (entry.path as NSString).deletingLastPathComponent
        }
    }
}

// MARK: - Biểu đồ hoạt động

struct ActivityChart: View {
    @EnvironmentObject var store: Store

    var body: some View {
        Chart(store.activity) { d in
            BarMark(x: .value("Ngày", d.day, unit: .day),
                    y: .value("File", d.count))
            .foregroundStyle(barColor(d.day))
            .cornerRadius(1.5)
        }
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: .stride(by: .day, count: 7)) { _ in
                AxisValueLabel(format: .dateTime.day().month(.defaultDigits), centered: false)
                    .font(.system(size: 9))
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geo in
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .onTapGesture { location in
                        guard let plot = proxy.plotFrame else { return }
                        let x = location.x - geo[plot].origin.x
                        guard let date: Date = proxy.value(atX: x) else { return }
                        let d = Calendar.current.startOfDay(for: date)
                        store.day = store.day == d ? nil : d
                    }
            }
        }
        .help("Số file theo ngày (60 ngày). Bấm vào một cột để xem riêng ngày đó, bấm lại để bỏ.")
    }

    private func barColor(_ day: Date) -> Color {
        guard let sel = store.day else { return .accentColor.opacity(0.75) }
        return sel == day ? .accentColor : .secondary.opacity(0.3)
    }
}

struct FilterChips: View {
    @EnvironmentObject var store: Store

    var body: some View {
        if store.hasFilters {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    if let d = store.day {
                        chip("calendar", d.formatted(.dateTime.weekday(.wide).day().month().year())) { store.day = nil }
                    }
                    if let f = store.folder {
                        chip("folder", PathFilter(rules: "", includeVolumes: true).folderDisplay(f + "/x")) { store.folder = nil }
                    }
                    if let t = store.tag {
                        chip("tag", t) { store.tag = nil }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            }
        }
    }

    private func chip(_ symbol: String, _ text: String, clear: @escaping () -> Void) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
            Text(text).lineLimit(1)
            Button(action: clear) { Image(systemName: "xmark.circle.fill") }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
        }
        .font(.caption)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(Color.accentColor.opacity(0.15)))
    }
}

enum TagColor {
    /// Thẻ màu mặc định của Finder (tên tiếng Việt và tiếng Anh). Thẻ tự đặt: xám.
    static func color(_ name: String) -> Color {
        switch name.lowercased() {
        case "đỏ", "red":            return .red
        case "cam", "orange":        return .orange
        case "vàng", "yellow":       return .yellow
        case "lục", "xanh lá", "green": return .green
        case "lam", "xanh dương", "blue": return .blue
        case "tía", "tím", "purple": return .purple
        case "xám", "gray", "grey":  return .gray
        default:                     return .secondary
        }
    }
}
