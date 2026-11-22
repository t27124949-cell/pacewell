import Foundation
import Observation

/// One short tip a day. Uses the on-device AI when available, otherwise a simple rule.
@MainActor
@Observable
final class NudgeManager {
    var tip = ""
    private let tipKey = "nudgeTip"
    private let dayKey = "nudgeDay"

    private var todayStamp: String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: .now)
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }

    func load() {
        let defaults = UserDefaults.standard
        if defaults.string(forKey: dayKey) == todayStamp {
            tip = defaults.string(forKey: tipKey) ?? ""
        }
    }

    func refresh(health: HealthManager, coach: AICoach) async {
        let defaults = UserDefaults.standard
        ReminderManager.shared.refreshMorning()

        if defaults.string(forKey: dayKey) == todayStamp,
           let saved = defaults.string(forKey: tipKey), !saved.isEmpty {
            tip = saved
            return
        }
        guard !health.yearDays.isEmpty else { return }

        let insights = Insights(days: health.yearDays, goal: health.goal, lifetime: health.lifetime,
                                weekendGoal: health.useWeekendGoal ? health.weekendGoal : nil)
        let generated = await coach.generate(
            prompt: "Give me one short, friendly, specific tip for today (maximum 30 words) based on yesterday and my recent pattern.",
            context: insights.briefText())
        let text = generated ?? fallbackTip(insights)

        tip = text
        defaults.set(text, forKey: tipKey)
        defaults.set(todayStamp, forKey: dayKey)
    }

    private func fallbackTip(_ insights: Insights) -> String {
        guard let yesterday = insights.completedDays.last else {
            return "Take a short walk today. Every step counts."
        }
        let goal = Int(insights.target(on: yesterday.date))
        let steps = Int(yesterday.value)
        if steps >= goal {
            return "You hit your goal yesterday with \(steps.formatted()) steps. Can you beat it today?"
        }
        let missing = goal - steps
        return "Yesterday you were \(missing.formatted()) steps short. A 15-minute walk after lunch would close the gap."
    }
}
