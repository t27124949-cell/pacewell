import Foundation
import ActivityKit
import WidgetKit

/// Data shown on the Lock Screen while a walk is running.
struct WalkActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var steps: Int
        var distanceKm: Double
        var kcal: Int
        var timerStart: Date      // now minus time already walked, so the timer counts up
        var isPaused: Bool
        var elapsed: Double       // seconds walked, shown while paused
    }
    var startDate: Date
}

/// A small shared box so the app and the widget can pass numbers to each other.
enum SharedStore {
    static let group = "group.com.avwenagha.stepcounter"
    static var defaults: UserDefaults { UserDefaults(suiteName: group) ?? .standard }

    static func publish(steps: Int, goal: Int) {
        defaults.set(steps, forKey: "widgetSteps")
        defaults.set(goal, forKey: "widgetGoal")
        WidgetCenter.shared.reloadAllTimelines()
    }
}
