import SwiftUI
import Charts

/// Flights climbed, walking speed and heart rate from Apple Health.
struct HealthSignalsCard: View {
    @Environment(HealthManager.self) private var health

    private func text(_ value: Double?, _ unit: String, digits: Int = 0) -> String {
        guard let value, value > 0 else { return "--" }
        return String(format: "%.\(digits)f %@", value, unit)
    }

    var body: some View {
        Card(title: "Body signals", icon: "heart.text.square.fill") {
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    StatCard(title: "Flights today", value: "\(health.flightsToday)", icon: "figure.stairs")
                    StatCard(title: "Walking speed (30 days)", value: text(health.speed30, "km/h", digits: 1), icon: "speedometer")
                }
                HStack(spacing: 12) {
                    StatCard(title: "Resting heart rate", value: text(health.restingHR, "bpm"), icon: "heart.fill")
                    StatCard(title: "Heart rate today", value: text(health.heartRateToday, "bpm"), icon: "waveform.path.ecg")
                }
            }
            Text("Walking speed is often seen as a good general sign of fitness. These numbers come from your iPhone and Apple Watch, and are not medical advice.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

/// Last two weeks of sleep, and how it lines up with your steps.
struct SleepCard: View {
    @Environment(HealthManager.self) private var health

    private var insights: Insights {
        Insights(days: health.yearDays, goal: health.goal, lifetime: health.lifetime,
                 weekendGoal: health.useWeekendGoal ? health.weekendGoal : nil)
    }

    private var lastNight: Double { health.sleepNights.last?.hours ?? 0 }
    private var hasData: Bool { health.sleepNights.contains { $0.hours > 0 } }

    var body: some View {
        Card(title: "Sleep and steps", icon: "bed.double.fill") {
            if hasData {
                Text(lastNight > 0
                     ? "Last night: \(String(format: "%.1f", lastNight)) hours of sleep."
                     : "No sleep recorded for last night yet.")
                    .font(.subheadline)

                Chart {
                    ForEach(health.sleepNights) { night in
                        BarMark(x: .value("Night", night.date, unit: .day),
                                y: .value("Hours", night.hours))
                            .foregroundStyle(night.hours >= 7 ? Color.accentColor : Color.accentColor.opacity(0.45))
                    }
                    RuleMark(y: .value("Target", 7))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4]))
                        .foregroundStyle(.secondary)
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day, count: 2)) {
                        AxisValueLabel(format: .dateTime.day())
                    }
                }
                .frame(height: 140)

                if let insight = insights.sleepInsight(nights: health.sleepNights) {
                    Text(insight).font(.subheadline).foregroundStyle(.secondary)
                } else {
                    Text("Once there's enough data, you'll see how sleep changes your walking.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                Text("No sleep data yet. Sleep tracking comes from your iPhone's Sleep schedule or an Apple Watch, and needs Sleep access allowed in Health.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// Makes a shareable picture of your last 7 days.
struct WeeklyReportCard: View {
    @Environment(HealthManager.self) private var health
    @AppStorage("theme") private var themeRaw = ThemeColor.green.rawValue
    @State private var image: Image?

    @MainActor
    private func render() -> Image? {
        let week = Array(health.yearDays.suffix(7))
        guard !week.isEmpty else { return nil }
        let card = WeeklyCard(days: week, goal: health.goal,
                              color: ThemeColor(rawValue: themeRaw)?.color ?? .green)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        guard let ui = renderer.uiImage else { return nil }
        return Image(uiImage: ui)
    }

    var body: some View {
        Card(title: "Weekly report card", icon: "square.and.arrow.up") {
            Text("Share a picture of your last 7 days.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if let image {
                ShareLink(item: image, preview: SharePreview("My week of steps", image: image)) {
                    Label("Share my week", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .task(id: health.todaySteps) { image = render() }
    }
}
