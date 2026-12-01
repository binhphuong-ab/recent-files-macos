import SwiftUI

@main
struct RecentFilesApp: App {
    @StateObject private var store = Store()

    var body: some Scene {
        Window("Recent Files", id: "main") {
            ContentView()
                .environmentObject(store)
                .frame(minWidth: 1000, minHeight: 560)
        }
        .commands {
            CommandGroup(replacing: .newItem) {}
            // Menu Xem (View) có sẵn của hệ thống — thêm mục ngay dưới các mục thanh bên.
            CommandGroup(after: .sidebar) {
                Button(store.showDetail ? "Ẩn cột xem trước" : "Hiện cột xem trước") {
                    withAnimation { store.showDetail.toggle() }
                }
                .keyboardShortcut("p", modifiers: [.command, .shift])
            }
            CommandMenu("File") {
                Button("Mở") { if let e = store.selectedEntry { store.open(e) } }
                    .keyboardShortcut("o")
                    .disabled(store.selection == nil)
                Button("Xem nhanh") { store.toggleQuickLook() }
                    .keyboardShortcut("y")
                    .disabled(store.selection == nil)
                Button("Hiện trong Finder") { if let e = store.selectedEntry { store.reveal(e) } }
                    .keyboardShortcut("r")
                    .disabled(store.selection == nil)
                Button("Sao chép đường dẫn") { if let e = store.selectedEntry { store.copyPath(e) } }
                    .keyboardShortcut("c", modifiers: [.command, .option])
                    .disabled(store.selection == nil)
                Divider()
                Button("Bỏ mọi bộ lọc") { store.clearFilters() }
                    .keyboardShortcut(.escape, modifiers: [.command])
            }
        }
        Settings {
            SettingsView().environmentObject(store)
        }
    }
}
