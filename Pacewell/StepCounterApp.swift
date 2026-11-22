import SwiftUI

@main
struct StepCounterApp: App {
    @State private var health = HealthManager()
    @State private var profile = ProfileStore()
    @State private var coach = AICoach()
    @State private var walk = WalkTracker()
    @State private var celebration = CelebrationManager()
    @State private var nudge = NudgeManager()
    @AppStorage("theme") private var themeRaw = ThemeColor.green.rawValue
    @AppStorage("appearance") private var appearance = 0
    @Environment(\.scenePhase) private var scenePhase

    private var scheme: ColorScheme? {
        switch appearance {
        case 1: return .light
        case 2: return .dark
        default: return nil
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(health)
                .environment(profile)
                .environment(coach)
                .environment(walk)
                .environment(celebration)
                .environment(nudge)
                .tint(ThemeColor(rawValue: themeRaw)?.color ?? .green)
                .preferredColorScheme(scheme)
                .task {
                    nudge.load()
                    await health.start()
                    celebration.check(health: health)
                    await nudge.refresh(health: health, coach: coach)
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        walk.refresh()
                        SharedStore.publish(steps: health.todaySteps, goal: health.todayTarget)
                        Task {
                            await health.refreshAll()
                            celebration.check(health: health)
                            await nudge.refresh(health: health, coach: coach)
                        }
                    }
                }
                .onChange(of: health.todaySteps) {
                    SharedStore.publish(steps: health.todaySteps, goal: health.todayTarget)
                    ReminderManager.shared.refresh(steps: health.todaySteps, goal: health.todayTarget)
                    celebration.check(health: health)
                }
                .onChange(of: health.lifetime) {
                    celebration.check(health: health)
                }
        }
    }
}

struct RootView: View {
    var body: some View {
        TabView {
            TodayView()
                .tabItem { Label("Today", systemImage: "figure.walk") }
            StepCalendarView()
                .tabItem { Label("Calendar", systemImage: "calendar") }
            HistoryView()
                .tabItem { Label("History", systemImage: "chart.bar.fill") }
            InsightsView()
                .tabItem { Label("Insights", systemImage: "sparkles") }
            MeView()
                .tabItem { Label("Me", systemImage: "person.crop.circle") }
        }
        .overlay { CelebrationOverlay() }
    }
}
