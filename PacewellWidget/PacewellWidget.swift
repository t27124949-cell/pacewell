import WidgetKit
import SwiftUI

private let paceGreen = Color(red: 0.25, green: 0.80, blue: 0.60)

struct StepsEntry: TimelineEntry {
    let date: Date
    let steps: Int
    let goal: Int
    var progress: Double { goal > 0 ? min(Double(steps) / Double(goal), 1) : 0 }
}

struct StepsProvider: TimelineProvider {
    func placeholder(in context: Context) -> StepsEntry {
        StepsEntry(date: .now, steps: 6500, goal: 10000)
    }

    func getSnapshot(in context: Context, completion: @escaping (StepsEntry) -> Void) {
        completion(load())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<StepsEntry>) -> Void) {
        let next = Date.now.addingTimeInterval(1800)
        completion(Timeline(entries: [load()], policy: .after(next)))
    }

    private func load() -> StepsEntry {
        let d = SharedStore.defaults
        let goal = d.integer(forKey: "widgetGoal")
        return StepsEntry(date: .now, steps: d.integer(forKey: "widgetSteps"), goal: goal > 0 ? goal : 10000)
    }
}

struct RingView: View {
    let progress: Double
    var lineWidth: CGFloat = 10

    var body: some View {
        ZStack {
            Circle().stroke(Color.gray.opacity(0.3), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(paceGreen, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}

struct StepsWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: StepsEntry

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                RingView(progress: entry.progress, lineWidth: 6)
                Image(systemName: "figure.walk").font(.caption)
            }
        case .accessoryRectangular:
            HStack {
                Image(systemName: "figure.walk")
                VStack(alignment: .leading) {
                    Text("\(entry.steps.formatted()) steps").font(.headline)
                    Text("Goal \(entry.goal.formatted())").font(.caption)
                }
            }
        case .systemMedium:
            HStack(spacing: 20) {
                ZStack {
                    RingView(progress: entry.progress, lineWidth: 12)
                    Text("\(Int(entry.progress * 100))%").font(.headline)
                }
                .frame(width: 100, height: 100)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Today").font(.caption).foregroundStyle(.secondary)
                    Text(entry.steps.formatted())
                        .font(.system(size: 38, weight: .bold, design: .rounded))
                    Text("of \(entry.goal.formatted()) steps").font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
            }
        default:
            VStack(spacing: 6) {
                ZStack {
                    RingView(progress: entry.progress, lineWidth: 10)
                    VStack(spacing: 0) {
                        Text(entry.steps.formatted()).font(.system(.title3, design: .rounded).weight(.bold))
                        Text("steps").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                Text("Goal \(entry.goal.formatted())").font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}

struct PacewellWidget: Widget {
    let kind = "PacewellSteps"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: StepsProvider()) { entry in
            StepsWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Today's steps")
        .description("Your steps and goal progress.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}
