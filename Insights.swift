import Foundation

struct DayDetail {
    var hourly: [StepBucket]
    var steps: Int
    var km: Double
    var kcal: Double
}

struct Comparison {
    var weekNow = 0
    var weekPrev = 0
    var monthNow = 0
    var monthPrev = 0
}

struct Badge: Identifiable {
    let id: String
    let title: String
    let detail: String
    let icon: String
    let earned: Bool
}

struct WeekdayAverage: Identifiable {
    let id: Int          // Calendar weekday, 1 = Sunday
    let label: String
    let average: Double
}

/// Pure calculations over the last year of daily steps.
struct Insights {
    let days: [StepBucket]   // oldest first
    let goal: Int
    let lifetime: Int
    var weekendGoal: Int? = nil

    private var cal: Calendar { Calendar.current }

    /// The goal that applies on a given day.
    func target(on date: Date) -> Double {
        if let weekendGoal, cal.isDateInWeekend(date) { return Double(weekendGoal) }
        return Double(goal)
    }

    /// Every day except today, which is still in progress.
    var completedDays: [StepBucket] { days.filter { !cal.isDateInToday($0.date) } }

    var lastSevenDays: [StepBucket] { Array(days.suffix(7)) }

    var goalDays: Int { days.filter { $0.value >= target(on: $0.date) }.count }

    var longestStreak: Int {
        var best = 0
        var run = 0
        for day in days {
            if day.value >= target(on: day.date) {
                run += 1
                best = max(best, run)
            } else {
                run = 0
            }
        }
        return best
    }

    var bestDay: StepBucket? {
        guard let best = days.max(by: { $0.value < $1.value }), best.value > 0 else { return nil }
        return best
    }

    var bestWeek: Int {
        guard days.count > 7 else { return Int(days.reduce(0) { $0 + $1.value }) }
        var window = days.prefix(7).reduce(0) { $0 + $1.value }
        var best = window
        for i in 7..<days.count {
            window += days[i].value - days[i - 7].value
            best = max(best, window)
        }
        return Int(best)
    }

    var average30: Int {
        let recent = completedDays.suffix(30)
        guard !recent.isEmpty else { return 0 }
        return Int(recent.reduce(0) { $0 + $1.value } / Double(recent.count))
    }

    var smartGoal: Int {
        let recent = completedDays.suffix(14)
        guard !recent.isEmpty else { return 8000 }
        let average = recent.reduce(0) { $0 + $1.value } / Double(recent.count)
        let rounded = (average * 1.1 / 500).rounded() * 500
        return Int(min(max(rounded, 3000), 20000))
    }

    var weekdayAverages: [WeekdayAverage] {
        var sums: [Int: Double] = [:]
        var counts: [Int: Int] = [:]
        for day in completedDays {
            let weekday = cal.component(.weekday, from: day.date)
            sums[weekday, default: 0] += day.value
            counts[weekday, default: 0] += 1
        }
        let symbols = cal.shortWeekdaySymbols
        return (0..<7).map { offset -> WeekdayAverage in
            let weekday = (cal.firstWeekday - 1 + offset) % 7 + 1
            let count = counts[weekday] ?? 0
            let average = count > 0 ? (sums[weekday] ?? 0) / Double(count) : 0
            return WeekdayAverage(id: weekday, label: symbols[weekday - 1], average: average)
        }
    }

    var bestWeekday: WeekdayAverage? {
        guard let best = weekdayAverages.max(by: { $0.average < $1.average }), best.average > 0 else { return nil }
        return best
    }

    var monthlyTotals: [(month: Date, total: Int)] {
        var totals: [Date: Double] = [:]
        for day in days {
            if let month = cal.dateInterval(of: .month, for: day.date)?.start {
                totals[month, default: 0] += day.value
            }
        }
        return totals.keys.sorted().map { (month: $0, total: Int(totals[$0] ?? 0)) }
    }

    var badges: [Badge] {
        let best = Int(bestDay?.value ?? 0)
        return [
            Badge(id: "10k", title: "First 10k day", detail: "Walk 10,000 steps in a day", icon: "figure.walk", earned: best >= 10_000),
            Badge(id: "20k", title: "20k day", detail: "Walk 20,000 steps in a day", icon: "bolt.fill", earned: best >= 20_000),
            Badge(id: "s3", title: "3-day streak", detail: "Hit your goal 3 days in a row", icon: "flame.fill", earned: longestStreak >= 3),
            Badge(id: "s7", title: "7-day streak", detail: "Hit your goal 7 days in a row", icon: "star.fill", earned: longestStreak >= 7),
            Badge(id: "s30", title: "30-day streak", detail: "Hit your goal 30 days in a row", icon: "crown.fill", earned: longestStreak >= 30),
            Badge(id: "g100", title: "Goal getter", detail: "Hit your goal on 100 days", icon: "target", earned: goalDays >= 100),
            Badge(id: "l100k", title: "100k club", detail: "100,000 lifetime steps", icon: "medal.fill", earned: lifetime >= 100_000),
            Badge(id: "l500k", title: "500k club", detail: "500,000 lifetime steps", icon: "trophy.fill", earned: lifetime >= 500_000),
            Badge(id: "l1m", title: "Million steps", detail: "1,000,000 lifetime steps", icon: "globe.europe.africa.fill", earned: lifetime >= 1_000_000)
        ]
    }

    /// Short summary used for the daily tip.
    func briefText() -> String {
        var lines = ["Daily step goal: \(goal)"]
        if let yesterday = completedDays.last {
            lines.append("Yesterday: \(Int(yesterday.value)) steps (goal \(Int(target(on: yesterday.date))))")
        }
        lines.append("Last 7 days: " + days.suffix(7).map { String(Int($0.value)) }.joined(separator: ", "))
        lines.append("30-day average: \(average30) steps")
        lines.append("Longest goal streak this year: \(longestStreak) days")
        if let best = bestWeekday {
            lines.append("Strongest weekday: \(cal.weekdaySymbols[best.id - 1])")
        }
        return lines.joined(separator: "\n")
    }

    /// Compares steps on days after good sleep with days after short sleep.
    func sleepInsight(nights: [SleepNight]) -> String? {
        let stepsByDay = Dictionary(days.map { (cal.startOfDay(for: $0.date), $0.value) },
                                    uniquingKeysWith: { _, latest in latest })
        var rested: [Double] = []
        var short: [Double] = []
        for night in nights where !cal.isDateInToday(night.date) && night.hours > 0 {
            guard let steps = stepsByDay[cal.startOfDay(for: night.date)] else { continue }
            if night.hours >= 7 { rested.append(steps) }
            else if night.hours < 6 { short.append(steps) }
        }
        guard !rested.isEmpty, !short.isEmpty else { return nil }
        let restedAverage = Int(rested.reduce(0, +) / Double(rested.count))
        let shortAverage = Int(short.reduce(0, +) / Double(short.count))
        return "After 7+ hours of sleep you averaged \(restedAverage.formatted()) steps. After under 6 hours: \(shortAverage.formatted())."
    }

    /// Plain-text summary handed to the on-device AI model.
    func contextText(profile: ProfileData?, comparison: Comparison) -> String {
        var lines: [String] = []
        lines.append("Daily step goal: \(goal)")
        lines.append("Lifetime steps: \(lifetime)")
        lines.append("Past year: goal reached on \(goalDays) days, longest streak \(longestStreak) days, best day \(Int(bestDay?.value ?? 0)) steps")
        lines.append("This week so far: \(comparison.weekNow) steps. Same point last week: \(comparison.weekPrev)")
        lines.append("This month so far: \(comparison.monthNow) steps. Same point last month: \(comparison.monthPrev)")
        lines.append("Average steps by weekday: " + weekdayAverages.map { "\($0.label) \(Int($0.average))" }.joined(separator: ", "))
        lines.append("Monthly totals: " + monthlyTotals.suffix(12).map { "\($0.month.formatted(.dateTime.month(.abbreviated).year())) \($0.total)" }.joined(separator: ", "))
        lines.append("Last 30 full days (oldest to newest): " + completedDays.suffix(30).map { String(Int($0.value)) }.joined(separator: ","))
        if let profile, profile.isSet {
            lines.append("Profile: BMI \(String(format: "%.1f", profile.bmi)) (\(profile.bmiCategory)), daily calorie target \(profile.targetCalories)")
        }
        return lines.joined(separator: "\n")
    }
}
