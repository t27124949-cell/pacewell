import SwiftUI
import Charts

struct HistoryView: View {
    @Environment(HealthManager.self) private var health
    @State private var period: Period = .week
    @State private var buckets: [StepBucket] = []

    private var total: Int { Int(buckets.reduce(0) { $0 + $1.value }) }

    private var daysElapsed: Int {
        let range = period.range()
        let days = Calendar.current.dateComponents([.day], from: range.start, to: range.end).day ?? 0
        return max(days + 1, 1)
    }

    private var averagePerDay: Int { total / daysElapsed }
    private var best: StepBucket? { buckets.max(by: { $0.value < $1.value }) }

    private var goalDaysHit: Int {
        buckets.filter { $0.value >= Double(health.target(on: $0.date)) }.count
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Picker("Period", selection: $period) {
                        ForEach(Period.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Total steps").font(.subheadline).foregroundStyle(.secondary)
                        Text(total.formatted())
                            .font(.system(size: 44, weight: .bold, design: .rounded))
                            .contentTransition(.numericText())
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    chart

                    HStack(spacing: 12) {
                        StatCard(title: "Daily average", value: averagePerDay.formatted(), icon: "divide.circle.fill")
                        StatCard(title: period.bestLabel,
                                 value: Int(best?.value ?? 0).formatted(),
                                 icon: "trophy.fill")
                    }
                    if period != .year {
                        StatCard(title: "Days goal reached",
                                 value: "\(goalDaysHit) of \(buckets.count)",
                                 icon: "target")
                    }
                }
                .padding()
            }
            .navigationTitle("History")
            .task(id: period) { buckets = await health.steps(for: period) }
            .onChange(of: health.todaySteps) {
                Task { buckets = await health.steps(for: period) }
            }
            .refreshable { buckets = await health.steps(for: period) }
        }
    }

    private var chart: some View {
        Chart {
            ForEach(buckets) { bucket in
                BarMark(x: .value("Date", bucket.date, unit: period.component),
                        y: .value("Steps", bucket.value))
                    .foregroundStyle(bucket.value >= Double(health.target(on: bucket.date)) && period != .year ? Color.accentColor : Color.accentColor.opacity(0.55))
            }
            if period != .year && !health.useWeekendGoal {
                RuleMark(y: .value("Goal", health.goal))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4]))
                    .foregroundStyle(.secondary)
            }
        }
        .chartXAxis {
            switch period {
            case .week:
                AxisMarks(values: .stride(by: .day)) {
                    AxisValueLabel(format: .dateTime.weekday(.abbreviated))
                }
            case .month:
                AxisMarks(values: .stride(by: .day, count: 7)) {
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.day())
                }
            case .year:
                AxisMarks(values: .stride(by: .month)) {
                    AxisValueLabel(format: .dateTime.month(.narrow))
                }
            }
        }
        .frame(height: 240)
        .padding()
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))
    }
}
