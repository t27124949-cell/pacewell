import Foundation
import HealthKit
import Observation

struct SleepNight: Identifiable {
    var id: Date { date }
    let date: Date      // the morning the night ended on
    let hours: Double
}

@MainActor
@Observable
final class HealthManager {
    private let store = HKHealthStore()
    private let stepType = HKQuantityType(.stepCount)
    private let distanceType = HKQuantityType(.distanceWalkingRunning)
    private let energyType = HKQuantityType(.activeEnergyBurned)
    private let flightsType = HKQuantityType(.flightsClimbed)
    private let speedType = HKQuantityType(.walkingSpeed)
    private let heartRateType = HKQuantityType(.heartRate)
    private let restingHRType = HKQuantityType(.restingHeartRate)
    private let sleepType = HKCategoryType(.sleepAnalysis)

    // Today
    var todaySteps = 0
    var todayDistanceKm = 0.0
    var todayCalories = 0.0
    var hourly: [StepBucket] = []
    var streak = 0
    var yearDays: [StepBucket] = []   // last 365 days, oldest first
    var lifetime = 0
    var lifetimeKm = 0.0

    // Extra health signals
    var flightsToday = 0
    var speedToday: Double?     // km/h
    var speed30: Double?        // km/h, 30-day average
    var heartRateToday: Double? // bpm
    var restingHR: Double?      // bpm, 30-day average
    var sleepNights: [SleepNight] = []

    var isHealthAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    var goal: Int {
        didSet { UserDefaults.standard.set(goal, forKey: "dailyGoal") }
    }
    var weekendGoal: Int {
        didSet { UserDefaults.standard.set(weekendGoal, forKey: "weekendGoal") }
    }
    var useWeekendGoal: Bool {
        didSet { UserDefaults.standard.set(useWeekendGoal, forKey: "useWeekendGoal") }
    }

    init() {
        let defaults = UserDefaults.standard
        let saved = defaults.integer(forKey: "dailyGoal")
        goal = saved > 0 ? saved : 10_000
        let savedWeekend = defaults.integer(forKey: "weekendGoal")
        weekendGoal = savedWeekend > 0 ? savedWeekend : 8_000
        useWeekendGoal = defaults.bool(forKey: "useWeekendGoal")
    }

    /// The goal that applies on a given day (weekend goal if switched on).
    func target(on date: Date) -> Int {
        if useWeekendGoal && Calendar.current.isDateInWeekend(date) { return weekendGoal }
        return goal
    }

    var todayTarget: Int { target(on: .now) }

    // MARK: Authorization & live updates

    private var readTypes: Set<HKObjectType> {
        [stepType, distanceType, energyType, flightsType, speedType, heartRateType, restingHRType, sleepType]
    }

    private var shareTypes: Set<HKSampleType> {
        [HKObjectType.workoutType(), HKSeriesType.workoutRoute(), distanceType, energyType]
    }

    func start() async {
        guard isHealthAvailable else { return }
        do {
            try await store.requestAuthorization(toShare: shareTypes, read: readTypes)
        } catch {
            print("HealthKit authorization failed: \(error)")
        }
        startObserving()
        await refreshAll()
    }

    private func startObserving() {
        let query = HKObserverQuery(sampleType: stepType, predicate: nil) { [weak self] _, completion, _ in
            Task { @MainActor in await self?.refreshAll() }
            completion()
        }
        store.execute(query)
        store.enableBackgroundDelivery(for: stepType, frequency: .hourly) { _, _ in }
    }

    // MARK: Refresh

    func refreshAll() async {
        await refreshToday()
        await refreshStreak()
        await refreshLifetime()
        await refreshMetrics()
        await refreshSleep()
    }

    func refreshToday() async {
        let cal = Calendar.current
        let start = cal.startOfDay(for: .now)
        let now = Date.now

        hourly = await buckets(type: stepType, unit: .count(), start: start, end: now,
                               interval: DateComponents(hour: 1))
        todaySteps = Int(hourly.reduce(0) { $0 + $1.value })

        let distance = await buckets(type: distanceType, unit: .meterUnit(with: .kilo), start: start, end: now,
                                     interval: DateComponents(day: 1))
        todayDistanceKm = distance.reduce(0) { $0 + $1.value }

        let energy = await buckets(type: energyType, unit: .kilocalorie(), start: start, end: now,
                                   interval: DateComponents(day: 1))
        todayCalories = energy.reduce(0) { $0 + $1.value }
    }

    /// Consecutive days (ending today or yesterday) where the goal was met.
    func refreshStreak() async {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        guard let start = cal.date(byAdding: .day, value: -365, to: today) else { return }
        let days = await buckets(type: stepType, unit: .count(), start: start, end: .now,
                                 interval: DateComponents(day: 1))
        yearDays = days
        var count = 0
        for (index, day) in days.reversed().enumerated() {
            if day.value >= Double(target(on: day.date)) {
                count += 1
            } else if index == 0 {
                continue // today isn't over yet, don't break the streak
            } else {
                break
            }
        }
        streak = count
    }

    func steps(for period: Period) async -> [StepBucket] {
        let range = period.range()
        return await buckets(type: stepType, unit: .count(), start: range.start, end: range.end,
                             interval: period.interval)
    }

    // MARK: Calendar, comparisons, lifetime

    func dailySteps(from start: Date, to end: Date) async -> [StepBucket] {
        guard end.timeIntervalSinceReferenceDate > start.timeIntervalSinceReferenceDate else { return [] }
        return await buckets(type: stepType, unit: .count(), start: start, end: end,
                             interval: DateComponents(day: 1))
    }

    func total(from start: Date, to end: Date) async -> Int {
        let parts = await dailySteps(from: start, to: end)
        return Int(parts.reduce(0) { $0 + $1.value })
    }

    func refreshLifetime() async {
        guard let start = Calendar.current.date(byAdding: .year, value: -12, to: .now) else { return }
        let parts = await buckets(type: stepType, unit: .count(), start: start, end: .now,
                                  interval: DateComponents(month: 1))
        lifetime = Int(parts.reduce(0) { $0 + $1.value })
        let km = await buckets(type: distanceType, unit: .meterUnit(with: .kilo), start: start, end: .now,
                               interval: DateComponents(month: 1))
        lifetimeKm = km.reduce(0) { $0 + $1.value }
    }

    func detail(for day: Date) async -> DayDetail {
        let cal = Calendar.current
        let start = cal.startOfDay(for: day)
        let nextDay = cal.date(byAdding: .day, value: 1, to: start) ?? start
        let end = Date(timeIntervalSinceReferenceDate: Swift.min(nextDay.timeIntervalSinceReferenceDate, Date.now.timeIntervalSinceReferenceDate))
        guard end.timeIntervalSinceReferenceDate > start.timeIntervalSinceReferenceDate else { return DayDetail(hourly: [], steps: 0, km: 0, kcal: 0) }

        let hourly = await buckets(type: stepType, unit: .count(), start: start, end: end,
                                   interval: DateComponents(hour: 1))
        let distance = await buckets(type: distanceType, unit: .meterUnit(with: .kilo), start: start, end: end,
                                     interval: DateComponents(day: 1))
        let energy = await buckets(type: energyType, unit: .kilocalorie(), start: start, end: end,
                                   interval: DateComponents(day: 1))
        return DayDetail(hourly: hourly,
                         steps: Int(hourly.reduce(0) { $0 + $1.value }),
                         km: distance.reduce(0) { $0 + $1.value },
                         kcal: energy.reduce(0) { $0 + $1.value })
    }

    /// This week / month so far versus the same point in the previous week / month.
    func comparison() async -> Comparison {
        let cal = Calendar.current
        let now = Date.now
        var result = Comparison()

        if let week = cal.dateInterval(of: .weekOfYear, for: now),
           let prev = cal.date(byAdding: .weekOfYear, value: -1, to: week.start) {
            let elapsed = now.timeIntervalSince(week.start)
            result.weekNow = await total(from: week.start, to: now)
            result.weekPrev = await total(from: prev, to: prev.addingTimeInterval(elapsed))
        }
        if let month = cal.dateInterval(of: .month, for: now),
           let prev = cal.date(byAdding: .month, value: -1, to: month.start) {
            let elapsed = now.timeIntervalSince(month.start)
            result.monthNow = await total(from: month.start, to: now)
            result.monthPrev = await total(from: prev, to: prev.addingTimeInterval(elapsed))
        }
        return result
    }

    // MARK: Flights, walking speed, heart rate

    func refreshMetrics() async {
        let cal = Calendar.current
        let start = cal.startOfDay(for: .now)
        let now = Date.now
        let monthAgo = cal.date(byAdding: .day, value: -30, to: start) ?? start
        let metersPerSecond = HKUnit.meter().unitDivided(by: .second())
        let beatsPerMinute = HKUnit.count().unitDivided(by: .minute())

        let flights = await statistic(flightsType, unit: .count(), options: .cumulativeSum, start: start, end: now)
        flightsToday = Int(flights ?? 0)

        let speedNow = await statistic(speedType, unit: metersPerSecond, options: .discreteAverage, start: start, end: now)
        speedToday = speedNow.map { $0 * 3.6 }

        let speedMonth = await statistic(speedType, unit: metersPerSecond, options: .discreteAverage, start: monthAgo, end: now)
        speed30 = speedMonth.map { $0 * 3.6 }

        heartRateToday = await statistic(heartRateType, unit: beatsPerMinute, options: .discreteAverage, start: start, end: now)
        restingHR = await statistic(restingHRType, unit: beatsPerMinute, options: .discreteAverage, start: monthAgo, end: now)
    }

    private func statistic(_ type: HKQuantityType, unit: HKUnit, options: HKStatisticsOptions,
                           start: Date, end: Date) async -> Double? {
        guard end.timeIntervalSinceReferenceDate > start.timeIntervalSinceReferenceDate else { return nil }
        return await withCheckedContinuation { continuation in
            let predicate = HKQuery.predicateForSamples(withStart: start, end: end)
            let query = HKStatisticsQuery(quantityType: type, quantitySamplePredicate: predicate,
                                          options: options) { _, stats, _ in
                let value: Double?
                if options.contains(.cumulativeSum) {
                    value = stats?.sumQuantity()?.doubleValue(for: unit)
                } else {
                    value = stats?.averageQuantity()?.doubleValue(for: unit)
                }
                continuation.resume(returning: value)
            }
            store.execute(query)
        }
    }

    // MARK: Sleep

    func refreshSleep() async {
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        var nights: [SleepNight] = []
        for offset in stride(from: 13, through: 0, by: -1) {
            guard let day = cal.date(byAdding: .day, value: -offset, to: today) else { continue }
            let hours = await sleepHours(nightEndingOn: day)
            nights.append(SleepNight(date: day, hours: hours))
        }
        sleepNights = nights
    }

    /// Hours asleep between 6 pm the evening before and noon on `day`.
    func sleepHours(nightEndingOn day: Date) async -> Double {
        let cal = Calendar.current
        guard let noon = cal.date(bySettingHour: 12, minute: 0, second: 0, of: day),
              let start = cal.date(byAdding: .hour, value: -18, to: noon) else { return 0 }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: noon)
        let asleepValues = Set(HKCategoryValueSleepAnalysis.allAsleepValues.map { $0.rawValue })

        let samples: [HKCategorySample] = await withCheckedContinuation { continuation in
            let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)
            let query = HKSampleQuery(sampleType: sleepType, predicate: predicate,
                                      limit: HKObjectQueryNoLimit, sortDescriptors: [sort]) { _, results, _ in
                continuation.resume(returning: (results as? [HKCategorySample]) ?? [])
            }
            store.execute(query)
        }

        // Merge overlapping samples from different sources so nothing is counted twice.
        var total: TimeInterval = 0
        var coveredUntil: Date?
        for sample in samples where asleepValues.contains(sample.value) {
            var from = sample.startDate
            if let covered = coveredUntil {
                if sample.endDate.timeIntervalSinceReferenceDate <= covered.timeIntervalSinceReferenceDate { continue }
                if from.timeIntervalSinceReferenceDate < covered.timeIntervalSinceReferenceDate { from = covered }
            }
            total += sample.endDate.timeIntervalSince(from)
            coveredUntil = sample.endDate
        }
        return total / 3600
    }

    // MARK: Export

    /// Writes three years of daily steps and distance to a CSV file and returns its location.
    func exportCSV() async -> URL? {
        let cal = Calendar.current
        guard let start = cal.date(byAdding: .year, value: -3, to: cal.startOfDay(for: .now)) else { return nil }
        let steps = await buckets(type: stepType, unit: .count(), start: start, end: .now,
                                  interval: DateComponents(day: 1))
        let distance = await buckets(type: distanceType, unit: .meterUnit(with: .kilo), start: start, end: .now,
                                     interval: DateComponents(day: 1))
        var kmByDay: [Date: Double] = [:]
        for item in distance { kmByDay[cal.startOfDay(for: item.date)] = item.value }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"

        var lines = ["date,steps,distance_km,goal,goal_met"]
        for day in steps {
            let dayGoal = target(on: day.date)
            let km = kmByDay[cal.startOfDay(for: day.date)] ?? 0
            let met = day.value >= Double(dayGoal) ? "yes" : "no"
            let kmText = String(format: "%.2f", km)
            lines.append("\(formatter.string(from: day.date)),\(Int(day.value)),\(kmText),\(dayGoal),\(met)")
        }

        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Pacewell-steps.csv")
        do {
            try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }

    // MARK: Siri / Shortcuts

    /// Used by App Intents, which run without the app's UI.
    nonisolated static func stepsToday() async -> Int {
        let store = HKHealthStore()
        let type = HKQuantityType(.stepCount)
        let start = Calendar.current.startOfDay(for: .now)
        return await withCheckedContinuation { continuation in
            let predicate = HKQuery.predicateForSamples(withStart: start, end: .now)
            let query = HKStatisticsQuery(quantityType: type, quantitySamplePredicate: predicate,
                                          options: .cumulativeSum) { _, stats, _ in
                let value = stats?.sumQuantity()?.doubleValue(for: .count()) ?? 0
                continuation.resume(returning: Int(value))
            }
            store.execute(query)
        }
    }

    // MARK: Query helper

    func buckets(type: HKQuantityType, unit: HKUnit, start: Date, end: Date,
                 interval: DateComponents) async -> [StepBucket] {
        await withCheckedContinuation { continuation in
            let anchor = Calendar.current.startOfDay(for: start)
            let predicate = HKQuery.predicateForSamples(withStart: start, end: end)
            let query = HKStatisticsCollectionQuery(quantityType: type,
                                                    quantitySamplePredicate: predicate,
                                                    options: .cumulativeSum,
                                                    anchorDate: anchor,
                                                    intervalComponents: interval)
            query.initialResultsHandler = { _, results, _ in
                var output: [StepBucket] = []
                results?.enumerateStatistics(from: start, to: end) { stats, _ in
                    let value = stats.sumQuantity()?.doubleValue(for: unit) ?? 0
                    output.append(StepBucket(date: stats.startDate, value: value))
                }
                continuation.resume(returning: output)
            }
            store.execute(query)
        }
    }
}
