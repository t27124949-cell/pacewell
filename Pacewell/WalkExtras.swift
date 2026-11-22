import Foundation
import ActivityKit
import AVFoundation
import CoreLocation

// MARK: - Lock Screen live activity

@MainActor
final class WalkLiveActivity {
    private var activity: Activity<WalkActivityAttributes>?
    private var lastUpdate: TimeInterval = 0

    private func state(steps: Int, km: Double, kcal: Int, elapsed: TimeInterval, paused: Bool)
        -> WalkActivityAttributes.ContentState {
        WalkActivityAttributes.ContentState(
            steps: steps, distanceKm: km, kcal: kcal,
            timerStart: Date.now.addingTimeInterval(-elapsed),
            isPaused: paused, elapsed: elapsed)
    }

    func startOrResume(startDate: Date, steps: Int, km: Double, kcal: Int,
                       elapsed: TimeInterval, paused: Bool) {
        if let existing = Activity<WalkActivityAttributes>.activities.first {
            activity = existing
            update(steps: steps, km: km, kcal: kcal, elapsed: elapsed, paused: paused, force: true)
            return
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        activity = try? Activity.request(
            attributes: WalkActivityAttributes(startDate: startDate),
            content: ActivityContent(state: state(steps: steps, km: km, kcal: kcal,
                                                  elapsed: elapsed, paused: paused),
                                     staleDate: nil))
    }

    func update(steps: Int, km: Double, kcal: Int, elapsed: TimeInterval,
                paused: Bool, force: Bool = false) {
        let now = Date.now.timeIntervalSinceReferenceDate
        if !force && now - lastUpdate < 4 { return }
        lastUpdate = now
        let s = state(steps: steps, km: km, kcal: kcal, elapsed: elapsed, paused: paused)
        let current = activity
        Task { await current?.update(ActivityContent(state: s, staleDate: nil)) }
    }

    func end() {
        let current = activity
        activity = nil
        Task {
            if let current {
                await current.end(nil, dismissalPolicy: .immediate)
            }
            for other in Activity<WalkActivityAttributes>.activities {
                await other.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}

// MARK: - Voice coach

@MainActor
final class WalkVoiceCoach: NSObject, AVSpeechSynthesizerDelegate {
    private let synth = AVSpeechSynthesizer()

    override init() {
        super.init()
        synth.delegate = self
    }

    /// Voices installed on this iPhone for the user's language, best quality first.
    static func availableVoices() -> [AVSpeechSynthesisVoice] {
        let lang = AVSpeechSynthesisVoice.currentLanguageCode()
        let prefix = String(lang.prefix(2))
        return AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix(prefix) }
            .sorted { a, b in
                let sa = (a.language == lang ? 10 : 0) + a.quality.rawValue * 5
                let sb = (b.language == lang ? 10 : 0) + b.quality.rawValue * 5
                if sa != sb { return sa > sb }
                return a.name < b.name
            }
    }

    static func qualityName(_ voice: AVSpeechSynthesisVoice) -> String {
        switch voice.quality {
        case .premium: return "Premium"
        case .enhanced: return "Enhanced"
        default: return "Standard"
        }
    }

    private func chosenVoice() -> AVSpeechSynthesisVoice? {
        if let id = UserDefaults.standard.string(forKey: "walkVoiceId"), !id.isEmpty,
           let voice = AVSpeechSynthesisVoice(identifier: id) {
            return voice
        }
        return Self.availableVoices().first
    }

    static func headphonesConnected() -> Bool {
        let wanted: [AVAudioSession.Port] = [.headphones, .bluetoothA2DP, .bluetoothHFP,
                                             .bluetoothLE, .usbAudio, .airPlay, .carAudio]
        return AVAudioSession.sharedInstance().currentRoute.outputs.contains { wanted.contains($0.portType) }
    }

    func speak(_ text: String) {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .voicePrompt,
                                 options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
        if UserDefaults.standard.bool(forKey: "walkHeadphonesOnly") && !Self.headphonesConnected() {
            return
        }
        try? session.setActive(true)
        // One sentence at a time with small pauses, so it sounds calmer.
        let sentences = text.components(separatedBy: ". ").filter { !$0.isEmpty }
        for sentence in sentences {
            let utterance = AVSpeechUtterance(string: sentence)
            utterance.voice = chosenVoice()
            utterance.rate = 0.45
            utterance.pitchMultiplier = 0.95
            utterance.postUtteranceDelay = 0.35
            synth.speak(utterance)
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                                       didFinish utterance: AVSpeechUtterance) {
        if !synthesizer.isSpeaking {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    static let cheers = [
        "You're doing great. Keep that rhythm going.",
        "Lovely and steady. Keep moving.",
        "Strong pace. Stay relaxed, and breathe.",
        "Every step counts. You've got this.",
        "Looking good. Head up, shoulders back.",
        "That's the spirit. Keep it up.",
        "Nice and easy. You're getting stronger with every step."
    ]
}

// MARK: - GPS distance (also keeps the walk alive in the background)

@MainActor
final class WalkKeepAlive: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var last: CLLocation?
    private var startedAt: TimeInterval = 0

    /// Metres walked since start() was called, measured by GPS.
    private(set) var meters = 0.0
    /// Good GPS points for the whole walk, used for the map and Apple Health.
    private(set) var route: [CLLocation] = []

    /// Call once at the very start of a walk.
    func beginWalk() {
        route = []
        start()
    }
    var onUpdate: (() -> Void)?

    var isAuthorized: Bool {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways: return true
        default: return false
        }
    }

    private var canRunInBackground: Bool {
        let modes = Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String] ?? []
        return modes.contains("location")
    }

    func start() {
        manager.delegate = self
        last = nil
        meters = 0
        startedAt = Date.now.timeIntervalSinceReferenceDate
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 5
        manager.activityType = .fitness
        manager.pausesLocationUpdatesAutomatically = false
        if canRunInBackground {
            manager.allowsBackgroundLocationUpdates = true
            manager.showsBackgroundLocationIndicator = true
        }
        manager.requestWhenInUseAuthorization()
        manager.startUpdatingLocation()
    }

    func stop() {
        manager.stopUpdatingLocation()
        last = nil
        if canRunInBackground {
            manager.allowsBackgroundLocationUpdates = false
        }
    }

    private struct Point {
        let lat: Double
        let lon: Double
        let altitude: Double
        let accuracy: Double
        let time: TimeInterval
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let points = locations.map {
            Point(lat: $0.coordinate.latitude, lon: $0.coordinate.longitude,
                  altitude: $0.altitude,
                  accuracy: $0.horizontalAccuracy,
                  time: $0.timestamp.timeIntervalSinceReferenceDate)
        }
        Task { @MainActor [weak self] in self?.handle(points) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}

    private func handle(_ points: [Point]) {
        for p in points {
            // Ignore poor fixes and old cached positions.
            guard p.accuracy >= 0, p.accuracy <= 30 else { continue }
            guard p.time >= startedAt - 5 else { continue }
            let here = CLLocation(
                coordinate: CLLocationCoordinate2D(latitude: p.lat, longitude: p.lon),
                altitude: p.altitude, horizontalAccuracy: p.accuracy, verticalAccuracy: -1,
                timestamp: Date(timeIntervalSinceReferenceDate: p.time))
            guard let previous = last else {
                last = here
                route.append(here)
                continue
            }
            let d = here.distance(from: previous)
            let dt = p.time - previous.timestamp.timeIntervalSinceReferenceDate
            // Ignore GPS wobble while standing still, and impossible jumps.
            guard d >= 3, dt > 0, d / dt < 6 else { continue }
            meters += d
            last = here
            route.append(here)
        }
        onUpdate?()
    }
}
