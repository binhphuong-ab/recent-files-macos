import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var store: Store
    @StateObject private var draft = Draft()

    /// Bản nháp — không dùng @State vì máy chỉ có Command Line Tools (macro @State không biên dịch được).
    final class Draft: ObservableObject {
        @Published var rules = ""
        @Published var includeVolumes = true
    }

    var body: some View {
        Form {
            Section {
                TextEditor(text: $draft.rules)
                    .font(.system(.body, design: .monospaced))
                    .frame(height: 160)
            } header: {
                Text("Bỏ qua")
            } footer: {
                Text("Mỗi dòng một mục. Tên thư mục (vd. node_modules) → bỏ ở mọi cấp. Đường dẫn bắt đầu bằng / hoặc ~ → bỏ cả nhánh đó. File ẩn, ~/Library (trừ iCloud Drive và Google Drive/OneDrive/Dropbox) và nội dung bên trong .app luôn được bỏ qua.")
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
        .frame(width: 480)
        .onAppear {
            draft.rules = store.excludeRules
            draft.includeVolumes = store.includeVolumes
        }
    }
}
