import Foundation
import HealthKit
import CoreLocation

/// Saves a finished walk to Apple Health as a Walking workout, with its GPS route.
/// Apple Fitness shows it, and apps like Strava can import it from Health.
enum WalkHealth {
    static func save(start: Date, end: Date, distanceKm: Double, kcal: Int,
                     route: [CLLocation], pauses: [DateInterval]) async -> Bool {
        guard HKHealthStore.isHealthDataAvailable() else { return false }
        let store = HKHealthStore()
        let config = HKWorkoutConfiguration()
        config.activityType = .walking
        config.locationType = route.isEmpty ? .unknown : .outdoor
        let builder = HKWorkoutBuilder(healthStore: store, configuration: config, device: .local())
        do {
            try await builder.beginCollection(at: start)

            var samples: [HKSample] = []
            if distanceKm > 0 {
                samples.append(HKQuantitySample(
                    type: HKQuantityType(.distanceWalkingRunning),
                    quantity: HKQuantity(unit: .meter(), doubleValue: distanceKm * 1000),
                    start: start, end: end))
            }
            if kcal > 0 {
                samples.append(HKQuantitySample(
                    type: HKQuantityType(.activeEnergyBurned),
                    quantity: HKQuantity(unit: .kilocalorie(), doubleValue: Double(kcal)),
                    start: start, end: end))
            }
            if !samples.isEmpty { try await builder.addSamples(samples) }

            var events: [HKWorkoutEvent] = []
            for pause in pauses {
                events.append(HKWorkoutEvent(type: .pause,
                                             dateInterval: DateInterval(start: pause.start, duration: 0),
                                             metadata: nil))
                events.append(HKWorkoutEvent(type: .resume,
                                             dateInterval: DateInterval(start: pause.end, duration: 0),
                                             metadata: nil))
            }
            if !events.isEmpty { try await builder.addWorkoutEvents(events) }

            try await builder.endCollection(at: end)
            guard let workout = try await builder.finishWorkout() else { return false }

            if route.count >= 2 {
                let routeBuilder = HKWorkoutRouteBuilder(healthStore: store, device: .local())
                try await routeBuilder.insertRouteData(route)
                _ = try await routeBuilder.finishRoute(with: workout, metadata: nil)
            }
            return true
        } catch {
            print("Saving walk to Health failed: \(error)")
            return false
        }
    }
}
