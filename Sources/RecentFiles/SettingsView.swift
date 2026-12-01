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
    }

    var body: some View {
        Form {
            excludedFolders
            Section {
                TextEditor(text: $draft.rules)
                    .font(.system(.body, design: .monospaced))
                    .frame(height: 140)
            } header: {
                Text("Tên thư mục bỏ qua ở mọi cấp")
            } footer: {
                Text("Mỗi dòng một tên (vd. node_modules) — thư mục mang tên này ở bất kỳ đâu đều bị bỏ. File ẩn, ~/Library (trừ iCloud Drive và Google Drive/OneDrive/Dropbox) và nội dung bên trong .app luôn được bỏ qua.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Toggle("Gồm ổ ngoài và USB (/Volumes)", isOn: $draft.includeVolumes)
            HStack {
                Button("Mặc định") { draft.rules = PathFilter.defaultRules }
                Spacer()
                Button("Áp dụng") {
                    store.excludeRules = draft.rules
                    store.includeVolumes = draft.includeVolumes
                    store.restart()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .onAppear {
            draft.rules = store.excludeRules
            draft.includeVolumes = store.includeVolumes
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
            Text("Dán đường dẫn rồi Enter — có hiệu lực ngay. Lấy đường dẫn trong Finder: chọn thư mục, giữ ⌥ rồi chuột phải → Sao chép … dưới dạng tên đường dẫn (⌥⌘C). Mọi file bên trong, kể cả thư mục con, đều bị ẩn.")
                .font(.caption).foregroundStyle(.secondary)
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
