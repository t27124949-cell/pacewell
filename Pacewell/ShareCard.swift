import SwiftUI

/// The picture that gets shared from the Today screen.
struct ShareCard: View {
    let steps: Int
    let goal: Int
    let streak: Int
    let color: Color

    private var progress: Double {
        min(Double(steps) / Double(max(goal, 1)), 1)
    }

    var body: some View {
        VStack(spacing: 18) {
            Text(Date.now.formatted(.dateTime.weekday(.wide).month().day()))
                .font(.title3.weight(.semibold))

            ZStack {
                Circle().stroke(Color.white.opacity(0.25), lineWidth: 18)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(Color.white, style: StrokeStyle(lineWidth: 18, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 2) {
                    Text(steps.formatted())
                        .font(.system(size: 54, weight: .bold, design: .rounded))
                    Text("steps").font(.title3)
                }
            }
            .frame(width: 240, height: 240)

            Text("\(Int(progress * 100))% of my \(goal.formatted()) step goal")
                .font(.headline)

            if streak > 0 {
                Label("\(streak)-day streak", systemImage: "flame.fill")
                    .font(.headline)
            }
        }
        .foregroundStyle(Color.white)
        .padding(32)
        .frame(width: 360, height: 480)
        .background(
            LinearGradient(colors: [color, color.opacity(0.6)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        )
    }
}
