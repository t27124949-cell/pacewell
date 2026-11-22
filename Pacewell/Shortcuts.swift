import AppIntents
import Foundation

struct StepsTodayIntent: AppIntent {
    static let title: LocalizedStringResource = "Steps today"
    static let description = IntentDescription("Tells you how many steps you've taken today.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let steps = await HealthManager.stepsToday()
        return .result(dialog: "You've taken \(steps.formatted()) steps today.")
    }
}

struct GoalProgressIntent: AppIntent {
    static let title: LocalizedStringResource = "Goal progress"
    static let description = IntentDescription("Tells you how close you are to today's step goal.")

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let steps = await HealthManager.stepsToday()
        let saved = UserDefaults.standard.integer(forKey: "dailyGoal")
        let goal = saved > 0 ? saved : 10_000
        if steps >= goal {
            return .result(dialog: "You've reached your goal of \(goal.formatted()) steps with \(steps.formatted()) steps. Well done.")
        }
        let percent = Int(Double(steps) / Double(goal) * 100)
        let left = goal - steps
        return .result(dialog: "You're \(percent) percent of the way there, with \(left.formatted()) steps to go.")
    }
}

struct PacewellShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StepsTodayIntent(),
            phrases: [
                "How many steps today in \(.applicationName)",
                "Steps today in \(.applicationName)"
            ],
            shortTitle: "Steps today",
            systemImageName: "figure.walk"
        )
        AppShortcut(
            intent: GoalProgressIntent(),
            phrases: [
                "Goal progress in \(.applicationName)",
                "Am I on track in \(.applicationName)"
            ],
            shortTitle: "Goal progress",
            systemImageName: "target"
        )
    }
}
