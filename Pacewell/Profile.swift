import Foundation
import Observation

enum Sex: String, Codable, CaseIterable, Identifiable {
    case male = "Male"
    case female = "Female"
    var id: String { rawValue }
}

enum ActivityLevel: String, Codable, CaseIterable, Identifiable {
    case sedentary = "Mostly sitting"
    case light = "Light (1-3 workouts a week)"
    case moderate = "Moderate (3-5 workouts a week)"
    case very = "Very active (6-7 workouts a week)"
    var id: String { rawValue }

    var factor: Double {
        switch self {
        case .sedentary: return 1.2
        case .light: return 1.375
        case .moderate: return 1.55
        case .very: return 1.725
        }
    }
}

enum BodyGoal: String, Codable, CaseIterable, Identifiable {
    case lose = "Lose weight"
    case maintain = "Maintain weight"
    case gain = "Gain weight"
    var id: String { rawValue }

    var calorieAdjustment: Int {
        switch self {
        case .lose: return -500
        case .maintain: return 0
        case .gain: return 300
        }
    }
}

struct ProfileData: Codable {
    var age = 30
    var sex: Sex = .male
    var heightCm = 170.0
    var weightKg = 70.0
    var activity: ActivityLevel = .light
    var goal: BodyGoal = .maintain
    var isSet = false

    var heightM: Double { heightCm / 100 }

    var bmi: Double { weightKg / (heightM * heightM) }

    var bmiCategory: String {
        switch bmi {
        case ..<18.5: return "Underweight"
        case ..<25: return "Healthy weight"
        case ..<30: return "Overweight"
        default: return "Obesity range"
        }
    }

    /// Weight range that gives a BMI of 18.5 to 24.9 at this height.
    var healthyWeightRange: ClosedRange<Double> {
        (18.5 * heightM * heightM)...(24.9 * heightM * heightM)
    }

    /// Mifflin-St Jeor resting energy estimate.
    var bmr: Int {
        let base = 10 * weightKg + 6.25 * heightCm - 5 * Double(age)
        return Int((base + (sex == .male ? 5 : -161)).rounded())
    }

    var maintenanceCalories: Int { Int((Double(bmr) * activity.factor).rounded()) }

    var targetCalories: Int {
        let floor = sex == .male ? 1500 : 1200
        return max(maintenanceCalories + goal.calorieAdjustment, floor)
    }

    var proteinGrams: Int {
        let perKg = goal == .maintain ? 1.2 : 1.6
        return Int((weightKg * perKg).rounded())
    }

    var waterLiters: Double { (weightKg * 0.035 * 10).rounded() / 10 }
}

@Observable
final class ProfileStore {
    private static let key = "profileData"

    var data: ProfileData {
        didSet {
            if !data.isSet { data.isSet = true }
            if let encoded = try? JSONEncoder().encode(data) {
                UserDefaults.standard.set(encoded, forKey: Self.key)
            }
        }
    }

    init() {
        if let stored = UserDefaults.standard.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode(ProfileData.self, from: stored) {
            data = decoded
        } else {
            data = ProfileData()
        }
    }
}
