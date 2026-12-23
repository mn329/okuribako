import SwiftUI
import WidgetKit

@main
struct OkuribakoWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NextBox", provider: Provider()) { entry in
            NextBoxView(entry: entry)
        }
        .configurationDisplayName("次に開く箱")
        .description("開ける日までの残り日数を表示します。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct Entry: TimelineEntry {
    let date: Date
    let item: WidgetSnapshot.Item?

    /// 0 なら、きょう開けられる
    var days: Int {
        guard let item else { return 0 }
        let calendar = Calendar.current
        return max(0, calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: item.openDate)).day ?? 0)
    }
}

struct Provider: TimelineProvider {
    private var sample: Entry {
        let today = Calendar.current.startOfDay(for: .now)
        let box = Box(
            title: "メリークリスマス", message: "", openDate: Calendar.current.date(byAdding: .day, value: 3, to: today)!,
            color: .green, origin: .received, createdAt: today
        )
        return Entry(date: .now, item: WidgetSnapshot(boxes: [box]).items.first)
    }

    func placeholder(in context: Context) -> Entry { sample }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(context.isPreview ? sample : Entry(date: .now, item: WidgetSnapshot.load().next(at: .now)))
    }

    /// 残り日数は日付が変わると減るので、2 週間分の 0:00 を先に用意しておく
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let snapshot = WidgetSnapshot.load()
        let today = Calendar.current.startOfDay(for: .now)
        let midnights = (1...14).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: today) }
        completion(Timeline(entries: ([.now] + midnights).map { Entry(date: $0, item: snapshot.next(at: $0)) }, policy: .atEnd))
    }
}

struct NextBoxView: View {
    let entry: Entry

    @Environment(\.widgetFamily) private var family

    var body: some View {
        content
            .containerBackground(for: .widget) { background }
            .widgetURL(entry.item.map { BoxLink.url(for: $0.id) })
    }

    @ViewBuilder
    private var content: some View {
        if let item = entry.item {
            switch family {
            case .accessoryInline:
                Label(entry.days == 0 ? "\(item.title)：きょう" : "\(item.title)まで\(entry.days)日", systemImage: "gift.fill")
            case .accessoryCircular:
                VStack(spacing: 0) {
                    Image(systemName: "gift.fill").font(.caption2)
                    Text(entry.days == 0 ? "きょう" : "\(entry.days)日").font(.headline).minimumScaleFactor(0.6)
                }
                .accessibilityElement()
                .accessibilityLabel(spoken(item))
            case .accessoryRectangular:
                VStack(alignment: .leading) {
                    Label("おくりばこ", systemImage: "gift.fill").font(.caption2)
                    Text(item.title).font(.headline).lineLimit(1)
                    Text(entry.days == 0 ? "きょう開きます" : "あと\(entry.days)日")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            default:
                home(item)
            }
        } else {
            VStack(spacing: 6) {
                Image(systemName: "gift").font(.title2)
                if family == .systemSmall || family == .systemMedium {
                    Text("待っている箱はありません").font(.caption).multilineTextAlignment(.center)
                }
            }
            .foregroundStyle(.white.opacity(0.8))
        }
    }

    private func home(_ item: WidgetSnapshot.Item) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(item.isReceived ? "とどいた箱" : "つくった箱").font(.caption2.bold()).opacity(0.8)
                Spacer()
                Image(systemName: "gift.fill").font(family == .systemMedium ? .title : .body)
            }
            Spacer(minLength: 4)
            Text(item.title)
                .font(.system(family == .systemMedium ? .title3 : .subheadline, design: .serif, weight: .bold))
                .lineLimit(2)
            if entry.days == 0 {
                Text("きょう").font(.system(size: 34, weight: .heavy))
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text("\(entry.days)").font(.system(size: 42, weight: .heavy, design: .rounded))
                    Text("日").font(.headline)
                }
            }
            Text(entry.days == 0 ? (item.isReceived ? "開けられます" : "相手が開ける日です") : "開ける日まで").font(.caption2).opacity(0.85)
        }
        .foregroundStyle(.white)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement()
        .accessibilityLabel(spoken(item))
    }

    private func spoken(_ item: WidgetSnapshot.Item) -> String {
        entry.days == 0 ? "\(item.title)、きょう" : "\(item.title)、開ける日まであと\(entry.days)日"
    }

    @ViewBuilder
    private var background: some View {
        if let color = entry.item?.color {
            LinearGradient(colors: [color.meshColors[2], color.base, color.meshColors[6]], startPoint: .topLeading, endPoint: .bottomTrailing)
        } else {
            Color(hex: 0x0D0D10)
        }
    }
}
