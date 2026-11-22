import SwiftUI
import Charts

struct TodayView: View {
    @Environment(HealthManager.self) private var health
    @Environment(NudgeManager.self) private var nudge
    @Environment(WalkTracker.self) private var walk
    @AppStorage("theme") private var themeRaw = ThemeColor.green.rawValue
    @State private var shareImage: Image?
    @State private var showWalk = false

    @MainActor
    private func renderShareImage() -> Image? {
        let card = ShareCard(steps: health.todaySteps, goal: health.todayTarget, streak: health.streak,
                             color: ThemeColor(rawValue: themeRaw)?.color ?? .green)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        guard let image = renderer.uiImage else { return nil }
        return Image(uiImage: image)
    }

    private var progress: Double {
        min(Double(health.todaySteps) / Double(max(health.todayTarget, 1)), 1)
    }

    private var sleepText: String {
        guard let hours = health.sleepNights.last?.hours, hours > 0 else { return "--" }
        return String(format: "%.1f h", hours)
    }

    private var speedText: String {
        guard let speed = health.speedToday, speed > 0 else { return "--" }
        return String(format: "%.1f km/h", speed)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    ring

                    if !nudge.tip.isEmpty {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "sparkles")
                                .foregroundStyle(Color.accentColor)
                            Text(nudge.tip)
                                .font(.subheadline)
                            Spacer(minLength: 0)
                        }
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))
                    }

                    Button {
                        showWalk = true
                    } label: {
                        Label(walk.isWalking ? "Walk in progress \(formatDuration(walk.elapsed))" : "Start a walk",
                              systemImage: "figure.walk.motion")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                    }
                    .buttonStyle(.borderedProminent)

                    HStack(spacing: 12) {
                        StatCard(title: "Distance", value: String(format: "%.2f km", health.todayDistanceKm), icon: "location.fill")
                        StatCard(title: "Active energy", value: "\(Int(health.todayCalories)) kcal", icon: "flame.fill")
                    }
                    HStack(spacing: 12) {
                        StatCard(title: "Flights climbed", value: "\(health.flightsToday)", icon: "figure.stairs")
                        StatCard(title: "Walking speed", value: speedText, icon: "speedometer")
                    }
                    HStack(spacing: 12) {
                        StatCard(title: "Last night's sleep", value: sleepText, icon: "bed.double.fill")
                        StatCard(title: "Goal streak",
                                 value: health.streak == 1 ? "1 day" : "\(health.streak) days",
                                 icon: "bolt.fill")
                    }
                    hourlyChart
                }
                .padding()
            }
            .navigationTitle("Today")
            .refreshable { await health.refreshAll() }
            .task(id: health.todaySteps) { shareImage = renderShareImage() }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if let shareImage {
                        ShareLink(item: shareImage,
                                  preview: SharePreview("My steps today", image: shareImage)) {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                }
            }
            .sheet(isPresented: $showWalk) {
                WalkView()
            }
        }
    }

    private var ring: some View {
        ZStack {
            Circle().stroke(Color.accentColor.opacity(0.18), lineWidth: 22)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 22, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.8), value: progress)
            VStack(spacing: 4) {
                Text(health.todaySteps.formatted())
                    .font(.system(size: 48, weight: .bold, design: .rounded))
                    .contentTransition(.numericText())
                Text("of \(health.todayTarget.formatted()) steps")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 250, height: 250)
        .padding(.top, 8)
    }

    private var hourlyChart: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Steps by hour").font(.headline)
            Chart(health.hourly) { bucket in
                BarMark(x: .value("Hour", bucket.date, unit: .hour),
                        y: .value("Steps", bucket.value))
                    .foregroundStyle(Color.accentColor)
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .hour, count: 6)) {
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.hour())
                }
            }
            .frame(height: 180)
        }
        .padding()
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))
    }
}

struct StatCard: View {
    let title: String
    let value: String
    let icon: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.caption).foregroundStyle(.secondary)
                Text(value).font(.headline)
            }
            Spacer(minLength: 0)
        }
        .padding()
        .frame(maxWidth: .infinity)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))
    }
}
