import Charts
import SwiftUI

/// Ngày đang rê chuột trên biểu đồ (không dùng @State — xem RowActions.swift).
final class ChartHover: ObservableObject {
    @Published var day: Date?
}

/// Biểu đồ số file theo ngày (30 ngày) của dòng thời gian đang chọn.
///
/// - Trục dọc theo căn bậc hai: một ngày đột biến (vài trăm file) không đè bẹp các ngày
///   chỉ có vài file, ngày nào có file cũng thấy cột.
/// - Rê chuột: dải sáng đánh dấu ngày, dòng tiêu đề phía trên đổi sang số file của ngày đó.
/// - Bấm một cột để lọc riêng ngày đó; bấm lại để bỏ. Ngày đang lọc có dải màu nhấn.
struct ActivityChart: View {
    @EnvironmentObject var store: Store
    @StateObject private var hover = ChartHover()

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            header
            chart.frame(height: 104)
        }
    }

    // MARK: Dòng tiêu đề

    private var header: some View {
        HStack(spacing: 6) {
            // Rê chuột thì số file và ngày hiện ngay tại cột; dòng này chỉ đổi khi đã
            // bấm chọn một ngày.
            if let d = store.day {
                Text(Self.dayTitle(d))
                    .fontWeight(.semibold)
                Text(Self.files(count(on: d)))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                // Bỏ chọn ngay tại đây — không cần thêm nhãn lọc bên dưới biểu đồ.
                Button {
                    store.day = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .help("Bỏ chọn ngày (⌘Esc)")
                .accessibilityLabel("Bỏ chọn ngày")
            } else {
                Text("\(store.activityDays) ngày qua")
                    .fontWeight(.semibold)
                Text("\(Self.files(total)) · \(activeDays) ngày có file · nhiều nhất \(Self.files(peak?.count ?? 0)) (\(peak.map { Self.short($0.day) } ?? "–"))")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Spacer(minLength: 8)
            Text("Theo ngày \(store.field.title.lowercased())")
                .foregroundStyle(.tertiary)
        }
        .font(.caption)
        .lineLimit(1)
    }

    // MARK: Biểu đồ

    private var chart: some View {
        Chart {
            // Dải nền: ngày đang lọc (màu nhấn) và ngày đang rê chuột (xám nhạt).
            if let sel = store.day {
                RectangleMark(x: .value("Ngày", sel, unit: .day))
                    .foregroundStyle(Color.accentColor.opacity(0.18))
                    .cornerRadius(3)
            }
            if let h = hover.day, h != store.day {
                RectangleMark(x: .value("Ngày", h, unit: .day))
                    .foregroundStyle(Color.primary.opacity(0.07))
                    .cornerRadius(3)
            }
            // Hôm nay: một vạch mảnh để định vị.
            if let today = store.activity.last?.day {
                RuleMark(x: .value("Hôm nay", today, unit: .day))
                    .foregroundStyle(Color.secondary.opacity(0.25))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 2]))
            }
            ForEach(store.activity) { d in
                BarMark(x: .value("Ngày", d.day, unit: .day),
                        y: .value("File", d.count),
                        width: .ratio(0.7))
                .foregroundStyle(barStyle(d.day))
                .cornerRadius(2)
            }
            // Rê chuột: số file ngay trên đỉnh cột, ngày ngay dưới chân cột (đè lên nhãn trục).
            // Hai điểm vô hình chỉ để gắn nhãn; Charts tự đẩy nhãn vào trong khi sát mép.
            if let h = hover.day {
                PointMark(x: .value("Ngày", h, unit: .day), y: .value("File", count(on: h)))
                    .symbolSize(0)
                    .annotation(position: .top, spacing: 3,
                                overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                        // Cùng cỡ chữ và màu với nhãn ngày trên trục cho hài hoà.
                        Text(count(on: h).formatted())
                            .font(.system(size: 9))
                            .foregroundStyle(Self.labelColor)
                            .monospacedDigit()
                    }
                PointMark(x: .value("Ngày", h, unit: .day), y: .value("File", 0))
                    .symbolSize(0)
                    .annotation(position: .bottom, spacing: 2,
                                overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        Text(Self.short(h))
                            .font(.system(size: 9))
                            .foregroundStyle(Self.labelColor)
                            .monospacedDigit()
                    }
            }
        }
        // Chừa khoảng trống phía trên cột cao nhất cho con số khi rê chuột.
        .chartYScale(domain: 0...Double(max(peak?.count ?? 1, 1)) * 1.45, type: .squareRoot)
        .chartYAxis(.hidden)
        .chartXAxis {
            // Đường chia tuần: đặt ở 0 giờ thứ Hai — tức ranh giới giữa cột Chủ nhật và thứ Hai.
            AxisMarks(values: axisDays.map { $0.addingTimeInterval(-12 * 3600) }) { _ in
                AxisGridLine().foregroundStyle(Color.secondary.opacity(0.12))
            }
            // Nhãn ngày đặt đúng giữa cột (mốc lúc 12 giờ trưa, căn giữa chữ), mỗi thứ Hai một nhãn.
            AxisMarks(values: axisDays) { v in
                AxisValueLabel(anchor: .top) {
                    // Ngày đang rê chuột đã có nhãn riêng ngay chỗ này — ẩn nhãn trục cho khỏi chồng.
                    if let d = v.as(Date.self), Calendar.current.startOfDay(for: d) != hover.day {
                        Text(Self.short(d))
                    }
                }
                .font(.system(size: 9))
                .foregroundStyle(Self.labelColor)
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geo in
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let p):
                            let d = day(at: p, proxy: proxy, geo: geo)
                            if d != hover.day { hover.day = d }
                        case .ended:
                            hover.day = nil
                        }
                    }
                    .onTapGesture { p in
                        guard let d = day(at: p, proxy: proxy, geo: geo) else { return }
                        // Không bọc withAnimation: sẽ kéo cả danh sách vào diễn hoạt từng dòng.
                        // Hiệu ứng nằm riêng ở biểu đồ (.animation bên dưới) và ở danh sách (mờ chéo).
                        store.day = store.day == d ? nil : d
                    }
            }
        }
        // Màu cột và dải chọn chuyển mượt khi chọn / bỏ chọn ngày.
        .animation(.easeOut(duration: 0.2), value: store.day)
        .help("Bấm một cột để xem riêng ngày đó, bấm lại để bỏ.")
    }

    private func barStyle(_ day: Date) -> Color {
        if day == store.day { return .accentColor }
        if day == hover.day { return .accentColor.opacity(0.95) }
        return store.day == nil ? .accentColor.opacity(0.8) : .secondary.opacity(0.3)
    }

    /// Ngày tương ứng với vị trí chuột; nil nếu nằm ngoài 30 ngày.
    private func day(at p: CGPoint, proxy: ChartProxy, geo: GeometryProxy) -> Date? {
        guard let plot = proxy.plotFrame else { return nil }
        let x = p.x - geo[plot].origin.x
        guard let date: Date = proxy.value(atX: x) else { return nil }
        let d = Calendar.current.startOfDay(for: date)
        guard let first = store.activity.first?.day, let last = store.activity.last?.day,
              d >= first, d <= last else { return nil }
        return d
    }

    /// Các thứ Hai trong kỳ, lấy mốc 12 giờ trưa để nhãn nằm giữa cột của ngày đó.
    private var axisDays: [Date] {
        store.activity.map(\.day)
            .filter { Calendar.current.component(.weekday, from: $0) == 2 }
            .map { $0.addingTimeInterval(12 * 3600) }
    }

    // MARK: Số liệu

    private func count(on day: Date) -> Int {
        store.activity.first { $0.day == day }?.count ?? 0
    }
    private var total: Int { store.activity.reduce(0) { $0 + $1.count } }
    private var activeDays: Int { store.activity.filter { $0.count > 0 }.count }
    private var peak: DayCount? { store.activity.filter { $0.count > 0 }.max { $0.count < $1.count } }

    private static func files(_ n: Int) -> String { "\(n.formatted()) file" }

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "vi_VN")
        f.dateFormat = "EEEE, dd/MM"
        return f
    }()
    static func dayTitle(_ d: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "Hôm nay" }
        if cal.isDateInYesterday(d) { return "Hôm qua" }
        let s = dayFormatter.string(from: d)
        return s.prefix(1).uppercased() + s.dropFirst()
    }
    /// Màu chung cho nhãn ngày trên trục và hai nhãn khi rê chuột: xanh nhấn, dịu.
    static let labelColor = Color.accentColor.opacity(0.6)

    private static func short(_ d: Date) -> String {
        d.formatted(.dateTime.day().month(.defaultDigits))
    }
}
