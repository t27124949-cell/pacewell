import Foundation
import CoreMotion
import CoreLocation
import Observation

struct RoutePoint: Codable, Hashable {
    var lat: Double
    var lon: Double
}

struct WalkRecord: Codable, Identifiable {
    var id = UUID()
    var start: Date
    var duration: TimeInterval
    var steps: Int
    var distanceKm: Double
    var route: [RoutePoint]?
    var kcal: Int?
    var savedToHealth: Bool?
}

func formatDuration(_ seconds: TimeInterval) -> String {
    let total = Int(seconds)
    let h = total / 3600
    let m = (total % 3600) / 60
    let s = total % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
}

func paceText(km: Double, seconds: TimeInterval) -> String {
    guard km > 0.02 else { return "--" }
    let perKm = Int(seconds / km)
    return String(format: "%d:%02d /km", perKm / 60, perKm % 60)
}

/// Times a walk and counts steps live. Supports pause and resume, and
/// survives the app being closed.
@MainActor
@Observable
final class WalkTracker {
    private let pedometer = CMPedometer()
    private var timer: Timer?
    private let storageKey = "walkHistory"
    private let live = WalkLiveActivity()
    private let coach = WalkVoiceCoach()
    private let keepAlive = WalkKeepAlive()
    private var splitsDone = 0
    private var lastSplitElapsed: TimeInterval = 0
    private var synced = false

    private enum K {
        static let start = "walkStartTime"
        static let segment = "walkSegmentStart"
        static let pausedAt = "walkPausedAt"
        static let pausedTotal = "walkPausedTotal"
        static let baseSteps = "walkBaseSteps"
        static let baseKm = "walkBaseKm"
        static let lastKm = "walkLastKm"
        static let lastSteps = "walkLastSteps"
        static let lastAt = "walkLastAt"
    }

    private(set) var startDate: Date?
    private(set) var isPaused = false
    private var segmentStart: Date?
    private var pausedAt: Date?
    private var pausedTotal: TimeInterval = 0
    private var baseSteps = 0
    private var baseKm = 0.0
    private var segPedKm = 0.0
    private var pauseIntervals: [DateInterval] = []
    /// Shown after a walk: whether it was saved to Apple Health.
    var healthStatus = ""
    private var lastSave: TimeInterval = 0

    var elapsed: TimeInterval = 0
    var steps = 0
    var distanceKm = 0.0
    var history: [WalkRecord] = []

    var isWalking: Bool { startDate != nil }
    var isAvailable: Bool { CMPedometer.isStepCountingAvailable() }

    private func flag(_ key: String, _ fallback: Bool) -> Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? fallback
    }

    private var intervalKm: Double {
        let v = UserDefaults.standard.double(forKey: "walkIntervalKm")
        return v > 0 ? v : 1
    }

    private var voiceOn: Bool {
        UserDefaults.standard.object(forKey: "walkVoice") as? Bool ?? true
    }

    private var weightKg: Double {
        if let data = UserDefaults.standard.data(forKey: "profileData"),
           let p = try? JSONDecoder().decode(ProfileData.self, from: data) {
            return p.weightKg
        }
        return 70
    }

    private var kcal: Int { Int((weightKg * distanceKm * 0.57).rounded()) }

    init() {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let saved = try? JSONDecoder().decode([WalkRecord].self, from: data) {
            history = saved
        }
        keepAlive.onUpdate = { [weak self] in
            guard let self, self.isWalking, !self.isPaused else { return }
            self.recomputeDistance()
            self.didUpdate()
        }
        restoreWalkIfAny()
    }

    // MARK: Time

    private func activeElapsed() -> TimeInterval {
        guard let startDate else { return 0 }
        let reference = pausedAt ?? Date.now
        return Swift.max(0, reference.timeIntervalSince(startDate) - pausedTotal)
    }

    private func pushLive(force: Bool = false) {
        live.update(steps: steps, km: distanceKm, kcal: kcal,
                    elapsed: activeElapsed(), paused: isPaused, force: force)
    }

    private func beginLive(_ start: Date) {
        live.startOrResume(startDate: start, steps: steps, km: distanceKm, kcal: kcal,
                           elapsed: activeElapsed(), paused: isPaused)
    }

    // MARK: Saved state

    private func persist() {
        let d = UserDefaults.standard
        guard let startDate else { return }
        d.set(startDate.timeIntervalSince1970, forKey: K.start)
        d.set((segmentStart ?? startDate).timeIntervalSince1970, forKey: K.segment)
        d.set(pausedAt?.timeIntervalSince1970 ?? 0, forKey: K.pausedAt)
        d.set(pausedTotal, forKey: K.pausedTotal)
        d.set(baseSteps, forKey: K.baseSteps)
        d.set(baseKm, forKey: K.baseKm)
    }

    private func clearSaved() {
        let d = UserDefaults.standard
        for key in [K.start, K.segment, K.pausedAt, K.pausedTotal, K.baseSteps, K.baseKm,
                    K.lastKm, K.lastSteps, K.lastAt] {
            d.removeObject(forKey: key)
        }
    }

    private func restoreWalkIfAny() {
        let d = UserDefaults.standard
        let saved = d.double(forKey: K.start)
        guard saved > 0 else { return }
        startDate = Date(timeIntervalSince1970: saved)
        pausedTotal = d.double(forKey: K.pausedTotal)
        baseSteps = d.integer(forKey: K.baseSteps)
        baseKm = d.double(forKey: K.baseKm)
        let pa = d.double(forKey: K.pausedAt)
        var seg = d.double(forKey: K.segment)
        let lastKm = d.double(forKey: K.lastKm)
        let lastSteps = d.integer(forKey: K.lastSteps)
        let lastAt = d.double(forKey: K.lastAt)
        if pa == 0, lastAt > 0 {
            // Running when the app closed: carry on from the last saved totals.
            baseKm = lastKm
            baseSteps = lastSteps
            seg = lastAt
        }
        steps = baseSteps
        distanceKm = baseKm
        segmentStart = seg > 0 ? Date(timeIntervalSince1970: seg) : startDate
        if pa > 0 {
            isPaused = true
            pausedAt = Date(timeIntervalSince1970: pa)
            elapsed = activeElapsed()
        } else {
            elapsed = activeElapsed()
            startTimer()
            startPedometer(from: segmentStart ?? Date.now)
        }
        synced = false
        keepAlive.start()
        if let startDate { beginLive(startDate) }
    }

    // MARK: Controls

    func start() {
        guard !isWalking else { return }
        let now = Date.now
        startDate = now
        segmentStart = now
        pausedAt = nil
        pausedTotal = 0
        isPaused = false
        baseSteps = 0
        baseKm = 0
        segPedKm = 0
        pauseIntervals = []
        healthStatus = ""
        steps = 0
        distanceKm = 0
        elapsed = 0
        splitsDone = 0
        lastSplitElapsed = 0
        synced = false
        persist()
        beginLive(now)
        keepAlive.beginWalk()
        startTimer()
        startPedometer(from: now)
        if voiceOn { coach.speak("Walk started. Let's go.") }
    }

    func pause() {
        guard isWalking, !isPaused else { return }
        pedometer.stopUpdates()
        timer?.invalidate()
        timer = nil
        baseSteps = steps
        baseKm = distanceKm
        segPedKm = 0
        keepAlive.stop()
        pausedAt = Date.now
        isPaused = true
        elapsed = activeElapsed()
        persist()
        pushLive(force: true)
        if voiceOn { coach.speak("Walk paused.") }
    }

    func resume() {
        guard isWalking, isPaused, let pausedAt else { return }
        pausedTotal += Date.now.timeIntervalSince(pausedAt)
        pauseIntervals.append(DateInterval(start: pausedAt, end: Date.now))
        self.pausedAt = nil
        isPaused = false
        let now = Date.now
        segmentStart = now
        segPedKm = 0
        persist()
        keepAlive.start()
        startTimer()
        startPedometer(from: now)
        pushLive(force: true)
        if voiceOn { coach.speak("Walk resumed.") }
    }

    @discardableResult
    func stop() -> WalkRecord? {
        guard let startDate else { return nil }
        pedometer.stopUpdates()
        timer?.invalidate()
        timer = nil
        let end = Date.now
        if let pausedAt { pauseIntervals.append(DateInterval(start: pausedAt, end: end)) }
        let finalSteps = steps, finalKm = distanceKm, finalKcal = kcal
        let locations = keepAlive.route
        let pauses = pauseIntervals
        let record = WalkRecord(start: startDate,
                                duration: activeElapsed(),
                                steps: finalSteps,
                                distanceKm: finalKm,
                                route: simplified(locations),
                                kcal: finalKcal,
                                savedToHealth: nil)
        self.startDate = nil
        isPaused = false
        pausedAt = nil
        clearSaved()
        live.end()
        keepAlive.stop()
        if voiceOn {
            coach.speak("Walk finished. \(finalSteps) steps, \(String(format: "%.2f", finalKm)) kilometers, \(finalKcal) calories. Well done.")
        }
        let worthKeeping = record.steps > 0 || record.duration > 30
        if worthKeeping {
            history.insert(record, at: 0)
            history = Array(history.prefix(50))
            persistHistory()
        }
        if worthKeeping, flag("walkSaveHealth", true), record.duration > 60 || record.distanceKm > 0.05 {
            healthStatus = "Saving to Apple Health..."
            let id = record.id
            Task {
                let ok = await WalkHealth.save(start: startDate, end: end, distanceKm: finalKm,
                                               kcal: finalKcal, route: locations, pauses: pauses)
                self.finishHealthSave(id: id, ok: ok)
            }
        }
        return record
    }

    private func persistHistory() {
        if let data = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }

    private func finishHealthSave(id: UUID, ok: Bool) {
        healthStatus = ok ? "Saved to Apple Health"
                          : "Couldn't save to Apple Health. Check Health permissions in Settings."
        if let index = history.firstIndex(where: { $0.id == id }) {
            history[index].savedToHealth = ok
            persistHistory()
        }
    }

    /// Keeps the route small enough to store: about 300 points.
    private func simplified(_ locations: [CLLocation]) -> [RoutePoint] {
        guard !locations.isEmpty else { return [] }
        let step = Swift.max(1, locations.count / 300)
        var points: [RoutePoint] = []
        var index = 0
        while index < locations.count {
            let c = locations[index].coordinate
            points.append(RoutePoint(lat: c.latitude, lon: c.longitude))
            index += step
        }
        if let last = locations.last {
            let c = last.coordinate
            if points.last?.lat != c.latitude || points.last?.lon != c.longitude {
                points.append(RoutePoint(lat: c.latitude, lon: c.longitude))
            }
        }
        return points
    }

    /// Call when the app comes back to the front so numbers catch up.
    func refresh() {
        guard startDate != nil else { return }
        elapsed = activeElapsed()
        guard !isPaused, let segmentStart else { return }
        pedometer.queryPedometerData(from: segmentStart, to: Date.now) { [weak self] data, _ in
            guard let data else { return }
            let s = data.numberOfSteps.intValue
            let m = data.distance?.doubleValue ?? 0
            Task { @MainActor [weak self] in
                guard let self, !self.isPaused else { return }
                self.steps = self.baseSteps + s
                self.segPedKm = m / 1000
                self.recomputeDistance()
            }
        }
    }

    /// Lets the person hear the chosen voice before a walk.
    func previewVoice() {
        coach.speak("Kilometer 1 done. Your pace for that kilometer was 6 minutes 10 seconds. You are doing great. Keep that rhythm going.")
    }

    // MARK: Internals

    private func startTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.tick() }
        }
    }

    private func tick() {
        elapsed = activeElapsed()
    }

    private func startPedometer(from date: Date) {
        pedometer.startUpdates(from: date) { [weak self] data, _ in
            guard let data else { return }
            let s = data.numberOfSteps.intValue
            let m = data.distance?.doubleValue ?? 0
            Task { @MainActor [weak self] in
                guard let self, !self.isPaused else { return }
                self.steps = self.baseSteps + s
                self.segPedKm = m / 1000
                self.recomputeDistance()
                self.didUpdate()
            }
        }
    }

    /// GPS distance when location is allowed (like Apple Fitness), otherwise step-based.
    private func recomputeDistance() {
        let segment = keepAlive.isAuthorized ? keepAlive.meters / 1000 : segPedKm
        distanceKm = baseKm + segment
    }

    private func didUpdate() {
        let nowStamp = Date.now.timeIntervalSince1970
        if nowStamp - lastSave > 5 {
            lastSave = nowStamp
            let d = UserDefaults.standard
            d.set(distanceKm, forKey: K.lastKm)
            d.set(steps, forKey: K.lastSteps)
            d.set(nowStamp, forKey: K.lastAt)
        }
        let nowElapsed = activeElapsed()
        let whole = Int(distanceKm / intervalKm)
        if !synced {
            // After reopening the app, don't read out kilometres already done.
            synced = true
            splitsDone = whole
            lastSplitElapsed = nowElapsed
        }
        pushLive()
        while splitsDone < whole {
            splitsDone += 1
            let splitSeconds = nowElapsed - lastSplitElapsed
            lastSplitElapsed = nowElapsed
            if voiceOn {
                let covered = Double(splitsDone) * intervalKm
                let label = covered == covered.rounded()
                    ? "\(Int(covered)) kilometer" + (covered == 1 ? "" : "s")
                    : String(format: "%.1f kilometers", covered)
                let pace = splitSeconds / intervalKm
                var parts = ["\(label) done."]
                if flag("walkSayPace", true) { parts.append("Your pace was \(spoken(pace)) per kilometer.") }
                if flag("walkSayTime", true) { parts.append("Total time, \(spoken(nowElapsed)).") }
                if flag("walkSayCalories", true) { parts.append("You have burned \(kcal) calories.") }
                if flag("walkSayCheer", true) {
                    let cheer = WalkVoiceCoach.cheers.randomElement() ?? "Keep going"
                    parts.append(cheer.hasSuffix(".") ? cheer : cheer + ".")
                }
                coach.speak(parts.joined(separator: " "))
            }
        }
    }

    private func spoken(_ seconds: TimeInterval) -> String {
        let total = Int(seconds)
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        var parts: [String] = []
        if h > 0 { parts.append("\(h) hour" + (h == 1 ? "" : "s")) }
        if m > 0 { parts.append("\(m) minute" + (m == 1 ? "" : "s")) }
        if s > 0 || parts.isEmpty { parts.append("\(s) second" + (s == 1 ? "" : "s")) }
        return parts.joined(separator: " ")
    }
}
