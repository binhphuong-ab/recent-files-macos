import AppKit
import SwiftUI

// Không dùng @State: máy chỉ có Command Line Tools, macro @State không biên dịch được.
// Trạng thái hover nằm trong các ObservableObject nhỏ, gắn bằng @StateObject.

final class HoverModel: ObservableObject {
    @Published var on = false
}

enum AppLabel {
    /// Tên hiển thị của app. App Windows mà Parallels tạo lối tắt (Edge, Chrome… chạy trong máy
    /// ảo) trùng tên với bản Mac, nên ghi thêm "(Windows)".
    static func name(_ app: URL) -> String {
        let name = FileManager.default.displayName(atPath: app.path)
        let base = (name as NSString).pathExtension == "app" ? (name as NSString).deletingPathExtension : name
        return app.path.contains("/Applications (Parallels)/") ? base + " (Windows)" : base
    }
}

/// Các nút hiện ngay trên dòng đang chọn — khỏi phải chuột phải.
struct RowActions: View {
    @EnvironmentObject var store: Store
    let entry: FileEntry

    var body: some View {
        HStack(spacing: 4) {
            HoverIconButton(symbol: "arrow.up.forward.app", help: "Mở (⌘O hoặc nhấp đúp)") {
                store.open(entry)
            }
            OpenWithButton(entry: entry)
            HoverIconButton(symbol: "folder", help: "Hiện trong Finder (⌘R)") {
                store.reveal(entry)
            }
            let copied = store.copiedPath == entry.path
            HoverIconButton(symbol: copied ? "checkmark" : "doc.on.doc",
                            help: copied ? "Đã sao chép" : "Sao chép đường dẫn (⌥⌘C)") {
                store.copyPath(entry)
            }
        }
    }
}

// MARK: - Nút icon có hiệu ứng hover

/// Hình dạng chung của icon: rê chuột vào thì nền bo góc mờ hiện dần, icon đậm và nhích lớn;
/// bấm thì thu nhỏ lại một chút.
struct HoverIconLabel: View {
    let symbol: String
    let hovering: Bool
    var pressed = false

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 13, weight: hovering ? .semibold : .regular))
            .contentTransition(.symbolEffect(.replace))
            .frame(width: 28, height: 26)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(.primary.opacity(hovering ? 0.14 : 0))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(.primary.opacity(hovering ? 0.22 : 0), lineWidth: 0.5)
            )
            .scaleEffect(pressed ? 0.9 : (hovering ? 1.06 : 1))
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}

private struct HoverIconStyle: ButtonStyle {
    let symbol: String
    let hovering: Bool
    func makeBody(configuration: Configuration) -> some View {
        HoverIconLabel(symbol: symbol, hovering: hovering, pressed: configuration.isPressed)
            .animation(.spring(response: 0.18, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct HoverIconButton: View {
    let symbol: String
    let help: String
    let action: () -> Void
    @StateObject private var hover = HoverModel()

    var body: some View {
        Button(action: action) { EmptyView() }
            .buttonStyle(HoverIconStyle(symbol: symbol, hovering: hover.on))
            .onHover { h in withAnimation(.easeOut(duration: 0.16)) { hover.on = h } }
            .help(help)
            .accessibilityLabel(help)
    }
}

// MARK: - "Mở bằng": rê chuột vào là bung danh sách app

/// Mở khi chuột nằm trên nút (sau 0.12 s, để lướt qua không bung nhầm), giữ mở khi chuột đi
/// sang bảng danh sách, đóng khi chuột rời cả hai (sau 0.3 s, để kịp đi từ nút sang bảng).
final class OpenWithModel: ObservableObject {
    @Published var shown = false
    @Published var hoveringButton = false
    var hoveringList = false { didSet { update() } }
    private var work: DispatchWorkItem?

    func setButtonHover(_ h: Bool) { hoveringButton = h; update() }

    func close() { work?.cancel(); shown = false }

    private func update() {
        work?.cancel()
        let inside = hoveringButton || hoveringList
        guard inside != shown else { return }
        let w = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.shown = self.hoveringButton || self.hoveringList
        }
        work = w
        DispatchQueue.main.asyncAfter(deadline: .now() + (inside ? 0.12 : 0.3), execute: w)
    }
}

struct OpenWithButton: View {
    @EnvironmentObject var store: Store
    let entry: FileEntry
    @StateObject private var model = OpenWithModel()

    var body: some View {
        Button { model.shown.toggle() } label: { EmptyView() }
            .buttonStyle(HoverIconStyle(symbol: "square.grid.2x2", hovering: model.hoveringButton || model.shown))
            .onHover { h in withAnimation(.easeOut(duration: 0.16)) { model.setButtonHover(h) } }
            .accessibilityLabel("Mở bằng…")
            .popover(isPresented: $model.shown, arrowEdge: .bottom) {
                OpenWithList(entry: entry) { model.close() }
                    .environmentObject(store)
                    .onHover { model.hoveringList = $0 }
            }
    }
}

/// Bảng danh sách app trong popover: app mặc định đứng đầu.
private struct OpenWithList: View {
    @EnvironmentObject var store: Store
    let entry: FileEntry
    let done: () -> Void

    var body: some View {
        let apps = store.apps(for: entry)
        let defaultApp = NSWorkspace.shared.urlForApplication(toOpen: entry.url)
        let ordered = apps.filter { $0 == defaultApp } + apps.filter { $0 != defaultApp }
        VStack(alignment: .leading, spacing: 1) {
            Text("Mở bằng")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.top, 2)
                .padding(.bottom, 3)
            if ordered.isEmpty {
                Text("Không có app nào mở được file này")
                    .font(.callout).foregroundStyle(.secondary)
                    .padding(10)
            }
            ForEach(ordered, id: \.self) { app in
                AppRow(app: app, isDefault: app == defaultApp) {
                    store.open(entry, with: app)
                    done()
                }
            }
        }
        .padding(6)
        .frame(minWidth: 220, alignment: .leading)
    }
}

private struct AppRow: View {
    let app: URL
    let isDefault: Bool
    let action: () -> Void
    @StateObject private var hover = HoverModel()

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: app.path))
                    .resizable()
                    .frame(width: 20, height: 20)
                Text(AppLabel.name(app))
                    .lineLimit(1)
                Spacer(minLength: 12)
                if isDefault {
                    Text("mặc định")
                        .font(.caption2)
                        .foregroundStyle(hover.on ? Color.white.opacity(0.85) : Color.secondary)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .foregroundStyle(hover.on ? Color.white : Color.primary)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(hover.on ? Color.accentColor : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hover.on = h } }
    }
}
