import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @StateObject private var draft = Draft()

    /// Bản nháp — không dùng @State vì máy chỉ có Command Line Tools (macro @State không biên dịch được).
    final class Draft: ObservableObject {
        @Published var rules = ""
        @Published var includeVolumes = true
        @Published var newFolder = ""
        @Published var folderError: String?

        /// Tự lưu danh sách tên: đợi ngừng gõ 0,8 s rồi mới lưu và hỏi lại Spotlight.
        private var pending: DispatchWorkItem?
        func scheduleSave(_ save: @escaping () -> Void) {
            pending?.cancel()
            let w = DispatchWorkItem(block: save)
            pending = w
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: w)
        }
        /// Đóng cửa sổ khi chưa hết 0,8 s thì lưu luôn.
        func flush() {
            guard let w = pending, !w.isCancelled else { return }
            w.cancel(); pending = nil
            w.perform()
        }
    }

    var body: some View {
        Form {
            excludedFolders
            folderNames
            scope
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .onAppear {
            draft.rules = store.excludeRules
            draft.includeVolumes = store.includeVolumes
        }
        .onDisappear { draft.flush() }
        // Mọi thay đổi có hiệu lực ngay — không còn nút "Áp dụng".
        .onChange(of: draft.rules) { _, rules in
            guard rules != store.excludeRules else { return }
            draft.scheduleSave { [store] in
                store.excludeRules = rules
                store.restart()
            }
        }
        .onChange(of: draft.includeVolumes) { _, on in
            guard on != store.includeVolumes else { return }
            store.includeVolumes = on
            store.restart()
        }
    }

    // MARK: - Tên thư mục bỏ qua

    private var folderNames: some View {
        Section {
            TextEditor(text: $draft.rules)
                .font(.system(.body, design: .monospaced))
                .frame(height: 140)
        } header: {
            HStack {
                Text("Tên thư mục bỏ qua ở mọi cấp")
                Spacer()
                Button("Khôi phục mặc định") { draft.rules = PathFilter.defaultRules }
                    .buttonStyle(.link)
                    .font(.caption)
                    .disabled(draft.rules == PathFilter.defaultRules)
            }
        } footer: {
            Text("Mỗi dòng một tên (vd. node_modules) — thư mục mang tên này ở bất kỳ đâu đều bị bỏ. Tự lưu khi bạn ngừng gõ. File ẩn, ~/Library (trừ iCloud Drive và Google Drive/OneDrive/Dropbox) và nội dung bên trong .app luôn được bỏ qua.")
                .font(.caption).foregroundStyle(.secondary)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Phạm vi

    /// Hai lựa chọn nói rõ bằng chữ thay cho công tắc bật/tắt — nhìn là biết đang tìm ở đâu.
    private var scope: some View {
        Section {
            HStack {
                Text("Phạm vi")
                Spacer()
                ScopeSegment(includeVolumes: $draft.includeVolumes)
            }
        } footer: {
            Label(draft.includeVolumes
                  ? "Đang tìm: thư mục người dùng (~) và mọi ổ ngoài, USB đang cắm (/Volumes)."
                  : "Đang tìm: chỉ thư mục người dùng (~). Ổ ngoài và USB không được tìm.",
                  systemImage: draft.includeVolumes ? "externaldrive.fill.badge.checkmark" : "internaldrive")
                .font(.caption).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Thư mục loại trừ

    private var excludedFolders: some View {
        Section {
            HStack(spacing: 8) {
                TextField("Thư mục", text: $draft.newFolder, prompt: Text("Dán đường dẫn thư mục, vd. ~/esp"))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity)
                    .font(.system(.body, design: .monospaced))
                    .onSubmit(addFolder)
                    .onChange(of: draft.newFolder) { _, _ in draft.folderError = nil }
                Button("Thêm", action: addFolder)
                    .disabled(draft.newFolder.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if let err = draft.folderError {
                Label(err, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
            if store.excludedFolders.isEmpty {
                Text("Chưa có thư mục nào.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            ForEach(store.excludedFolders, id: \.self) { path in
                HStack(spacing: 8) {
                    Image(systemName: "folder.badge.minus")
                        .foregroundStyle(.secondary)
                    Text(Self.display(path))
                        .font(.system(.body, design: .monospaced))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(path)
                    Spacer(minLength: 8)
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
                    } label: {
                        Image(systemName: "magnifyingglass")
                    }
                    .buttonStyle(.borderless)
                    .help("Hiện trong Finder")
                    Button {
                        store.removeExcludedFolder(path)
                    } label: {
                        Image(systemName: "minus.circle.fill")
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .help("Bỏ khỏi danh sách — file trong thư mục này hiện lại")
                }
            }
        } header: {
            Text("Thư mục loại trừ")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Text("Dán đường dẫn rồi Enter — có hiệu lực ngay. Lấy đường dẫn trong Finder: chọn thư mục, giữ ⌥ rồi chuột phải → Sao chép … dưới dạng tên đường dẫn (⌥⌘C). Mọi file bên trong, kể cả thư mục con, đều bị ẩn.")
                // Mẫu định dạng: mỗi lần một thư mục, bắt đầu bằng ~ hoặc /.
                (Text("Định dạng:  ")
                 + Text("~/Code/Metalio").font(.system(.caption, design: .monospaced))
                 + Text("   hoặc   ")
                 + Text("/Users/\(NSUserName())/Local Sites").font(.system(.caption, design: .monospaced)))
                Text("Mỗi lần một thư mục · bắt đầu bằng ~ hoặc / · tên có dấu cách giữ nguyên, không cần ngoặc · có hay không dấu / ở cuối đều được.")
            }
            .font(.caption).foregroundStyle(.secondary)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func addFolder() {
        guard !draft.newFolder.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        if let err = store.addExcludedFolder(draft.newFolder) {
            draft.folderError = err
        } else {
            draft.newFolder = ""
            draft.folderError = nil
        }
    }

    private static func display(_ path: String) -> String {
        let home = NSHomeDirectory()
        return path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }
}

/// Nút chọn hai lựa chọn kiểu segmented, mục đang chọn tô màu nhấn (segmented gốc của macOS
/// chỉ tô xám, khó thấy đang chọn bên nào).
private struct ScopeSegment: View {
    @Binding var includeVolumes: Bool

    var body: some View {
        HStack(spacing: 2) {
            segment("Chỉ máy này", value: false)
            segment("Gồm ổ ngoài, USB", value: true)
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.primary.opacity(0.06)))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
        .fixedSize()
    }

    private func segment(_ title: String, value: Bool) -> some View {
        let selected = includeVolumes == value
        return Button {
            withAnimation(.easeOut(duration: 0.15)) { includeVolumes = value }
        } label: {
            Text(title)
                .font(.system(size: 12, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? Color.white : Color.primary.opacity(0.75))
                .padding(.horizontal, 10)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(selected ? Color.accentColor : Color.clear)
                        .shadow(color: .black.opacity(selected ? 0.25 : 0), radius: 1, y: 0.5)
                )
                .contentShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
