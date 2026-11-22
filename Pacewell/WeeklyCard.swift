import SwiftUI

/// The picture that gets shared from the Insights screen.
struct WeeklyCard: View {
    let days: [StepBucket]
    let goal: Int
    let color: Color

    private var total: Int { Int(days.reduce(0) { $0 + $1.value }) }
    private var average: Int { days.isEmpty ? 0 : total / days.count }
    private var best: Int { Int(days.map { $0.value }.max() ?? 0) }
    private var goalDays: Int { days.filter { $0.value >= Double(goal) }.count }
    private var tallest: Double { max(days.map { $0.value }.max() ?? 1, 1) }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.title3.weight(.bold))
            Text(title).font(.caption).opacity(0.85)
        }
        .frame(maxWidth: .infinity)
    }

    var body: some View {
        VStack(spacing: 14) {
            Text("My week").font(.title2.bold())
            Text(total.formatted())
                .font(.system(size: 56, weight: .bold, design: .rounded))
            Text("steps in the last 7 days").font(.subheadline).opacity(0.9)

            HStack(alignment: .bottom, spacing: 10) {
                ForEach(days) { day in
                    VStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color.white.opacity(day.value >= Double(goal) ? 1 : 0.55))
                            .frame(width: 30, height: max(8, CGFloat(day.value / tallest) * 130))
                        Text(day.date.formatted(.dateTime.weekday(.narrow)))
                            .font(.caption2)
                    }
                }
            }
            .frame(height: 160, alignment: .bottom)

            HStack {
                stat("Average", average.formatted())
                stat("Best day", best.formatted())
                stat("Goal days", "\(goalDays) of \(days.count)")
            }
            .padding(.top, 6)
        }
        .foregroundStyle(Color.white)
        .padding(28)
        .frame(width: 360, height: 520)
        .background(
            LinearGradient(colors: [color, color.opacity(0.6)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        )
    }
}
