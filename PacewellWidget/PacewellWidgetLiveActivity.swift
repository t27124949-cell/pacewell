import ActivityKit
import WidgetKit
import SwiftUI
import AVFoundation

private let paceGreen = Color(red: 0.25, green: 0.80, blue: 0.60)

private func clock(_ seconds: Double) -> String {
    let t = Int(seconds)
    let h = t / 3600, m = (t % 3600) / 60, s = t % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
}

/// Counts up while walking, shows a fixed time while paused.
private struct WalkTimer: View {
    let state: WalkActivityAttributes.ContentState
    var body: some View {
        if state.isPaused {
            Text(clock(state.elapsed)).monospacedDigit()
        } else {
            Text(state.timerStart, style: .timer).monospacedDigit()
        }
    }
}

struct PacewellWidgetLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WalkActivityAttributes.self) { context in
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Label(context.state.isPaused ? "Walk paused" : "Pacewell walk",
                          systemImage: context.state.isPaused ? "pause.fill" : "figure.walk")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(paceGreen)
                    WalkTimer(state: context.state)
                        .font(.system(size: 36, weight: .bold, design: .rounded))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text("\(context.state.steps.formatted()) steps").font(.headline)
                    Text(String(format: "%.2f km · %d kcal", context.state.distanceKm, context.state.kcal))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .padding()
            .activityBackgroundTint(Color.black.opacity(0.35))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label("\(context.state.steps.formatted())", systemImage: "figure.walk")
                        .foregroundStyle(paceGreen)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    WalkTimer(state: context.state)
                        .frame(width: 70, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(String(format: "%.2f km · %d kcal", context.state.distanceKm, context.state.kcal))
                        .font(.subheadline)
                }
            } compactLeading: {
                Image(systemName: "figure.walk").foregroundStyle(paceGreen)
            } compactTrailing: {
                WalkTimer(state: context.state)
                    .frame(width: 48)
            } minimal: {
                Image(systemName: "figure.walk").foregroundStyle(paceGreen)
            }
        }
    }
}
