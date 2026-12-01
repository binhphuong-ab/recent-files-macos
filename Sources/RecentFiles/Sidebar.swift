import AppKit
import SwiftUI

// Thanh bên: các nhóm định dạng (chỉ icon + số + thanh tỉ lệ), ô chọn trượt giữa các nhóm,
// rê chuột có hiệu ứng, kéo thả để đổi thứ tự (nhớ lại), và danh sách thẻ Finder bên dưới.
// Dùng: `Sidebar()` với `Store` trong environment.

/// Trạng thái kéo thả trên thanh bên (không dùng @State — xem RowActions.swift).
final class SidebarDrag: ObservableObject {
    var item: FileKind?
    /// Ô đang được rê chuột — giữ ở một chỗ để luôn chỉ có MỘT ô sáng, không bị kẹt nhiều ô
    /// khi chuột lướt nhanh, khi kéo thả hay khi ô chọn đang trượt.
    @Published var hovered: FileKind?
}

/// Thanh bên tự vẽ (không dùng List) để ô chọn màu xanh *lướt* từ nhóm này sang nhóm kia,
/// giống dải chọn trên biểu đồ. Kéo thả để đổi thứ tự, các ô khác dạt ra nhường chỗ.
struct Sidebar: View {
    @EnvironmentObject var store: Store
    @Namespace private var selectionSpace
    @StateObject private var drag = SidebarDrag()

    // Không bọc ScrollView: trong cột thanh bên (nằm dưới thanh tiêu đề trong suốt), ScrollView
    // làm vùng bắt chuột lệch đi một đoạn bằng chiều cao thanh tiêu đề — rê ô trên mà ô dưới
    // sáng. Chín ô vừa khít cột nên không cần cuộn.
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            let total = store.counts[.all] ?? 0
            VStack(alignment: .leading, spacing: 2) {
                ForEach(store.kindOrder) { k in
                    let n = store.counts[k] ?? 0
                    let selected = store.kind == k
                    KindRow(kind: k, count: n, total: total, selected: selected,
                            hovering: drag.hovered == k && drag.item == nil)
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.accentColor)
                                    .matchedGeometryEffect(id: "selection", in: selectionSpace)
                            }
                        }
                        .contentShape(Rectangle())
                        .onHover { h in
                            // Kéo rồi thả ra ngoài (huỷ) thì không có sự kiện thả nào báo về:
                            // chuột đã nhả mà còn cờ "đang kéo" thì xoá, kẻo hover tắt luôn.
                            if h, drag.item != nil, NSEvent.pressedMouseButtons == 0 { drag.item = nil }
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                                if h { drag.hovered = k } else if drag.hovered == k { drag.hovered = nil }
                            }
                        }
                        .onTapGesture { store.kind = k }
                        .onDrag {
                            drag.item = k
                            drag.hovered = nil
                            return NSItemProvider(object: k.rawValue as NSString)
                        }
                        .onDrop(of: [.text], delegate: KindDropDelegate(target: k, store: store, drag: drag))
                        .help(k.title)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(k.title), \(n) file")
                        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                        .accessibilityAction { store.kind = k }      // VoiceOver / bấm qua trợ năng
                }

                if !store.tags.isEmpty {
                    Text("Thẻ Finder")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.top, 14)
                        .padding(.leading, 8)
                    ForEach(store.tags) { t in
                        facetRow(t, symbol: "tag", isOn: store.tag == t.key) {
                            store.tag = store.tag == t.key ? nil : t.key
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            // Chỉ ô chọn lướt (lò xo); danh sách file vẫn đổi bằng hiệu ứng riêng của nó.
            .animation(.spring(response: 0.34, dampingFraction: 0.82), value: store.kind)
            .animation(.spring(response: 0.3, dampingFraction: 0.85), value: store.kindOrder)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // Chuột rời hẳn thanh bên: tắt hover (phòng trường hợp sự kiện "rời ô" bị lỡ).
        .onHover { inside in
            if !inside { withAnimation(.easeOut(duration: 0.2)) { drag.hovered = nil } }
        }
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

/// Một dòng nhóm ở thanh bên: icon, số file đậm sát bên, dưới là thanh tỉ lệ so với tổng.
/// Rê chuột: nền dịu hiện lên, icon nhích lớn có bóng, thanh tỉ lệ nhường chỗ cho tên nhóm.
private struct KindRow: View {
    let kind: FileKind
    let count: Int
    let total: Int
    let selected: Bool
    let hovering: Bool

    private var share: Double { total > 0 ? min(1, Double(count) / Double(total)) : 0 }

    var body: some View {
        HStack(spacing: 9) {
            Image(nsImage: DocIcons.kindIcon(kind))
                .resizable()
                .interpolation(.high)
                .frame(width: 30, height: 30)
                .scaleEffect(hovering ? 1.08 : 1, anchor: .center)
                .shadow(color: .black.opacity(hovering ? 0.28 : 0), radius: 3, y: 1.5)
            VStack(alignment: .leading, spacing: 3) {
                Text(count.formatted())
                    .font(.system(size: 12, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(selected ? Color.white : (hovering ? Color.primary : Color.secondary))
                ZStack(alignment: .leading) {
                    // Thanh tỉ lệ: nhóm này chiếm bao nhiêu phần trong tất cả.
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.08))
                        Capsule().fill(selected ? Color.white.opacity(0.8) : Color.accentColor.opacity(0.7))
                            .frame(width: max(3, 44 * share))
                    }
                    .frame(width: 44, height: 3)
                    .opacity(hovering ? 0 : 1)
                    Text(kind.title)
                        .font(.system(size: 10))
                        .foregroundStyle(selected ? Color.white.opacity(0.85) : Color.secondary)
                        .lineLimit(1)
                        .fixedSize()
                        .opacity(hovering ? 1 : 0)
                        .offset(y: hovering ? 0 : 3)
                }
                .frame(height: 11, alignment: .leading)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 5)
        .padding(.horizontal, 8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(hovering && !selected ? 0.07 : 0))
        )
    }
}

/// Kéo một ô qua ô khác: đổi chỗ ngay lúc lướt qua (các ô dạt ra), thả là xong.
private struct KindDropDelegate: DropDelegate {
    let target: FileKind
    let store: Store
    let drag: SidebarDrag

    func dropEntered(info: DropInfo) {
        guard let item = drag.item, item != target,
              let from = store.kindOrder.firstIndex(of: item),
              let to = store.kindOrder.firstIndex(of: target) else { return }
        store.moveKinds(from: IndexSet(integer: from), to: to > from ? to + 1 : to)
    }

    /// Chỉ nhận ô kéo từ chính thanh bên — chữ kéo từ app khác thì bỏ qua.
    func validateDrop(info: DropInfo) -> Bool { drag.item != nil }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        drag.item != nil ? DropProposal(operation: .move) : DropProposal(operation: .forbidden)
    }

    func performDrop(info: DropInfo) -> Bool {
        defer { drag.item = nil }
        return drag.item != nil
    }
}
