import SwiftUI

struct MeView: View {
    @Environment(HealthManager.self) private var health
    @Environment(ProfileStore.self) private var store

    private func color(for bmi: Double) -> Color {
        switch bmi {
        case ..<18.5: return .blue
        case ..<25: return .green
        case ..<30: return .orange
        default: return .red
        }
    }

    private func row(_ title: String, _ value: String, bold: Bool = false) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .foregroundStyle(bold ? Color.primary : Color.secondary)
                .fontWeight(bold ? .bold : .regular)
        }
    }

    var body: some View {
        @Bindable var store = store
        let p = store.data

        NavigationStack {
            Form {
                Section {
                    Stepper(value: $store.data.age, in: 10...100) {
                        row("Age", "\(p.age)")
                    }
                    Picker("Sex", selection: $store.data.sex) {
                        ForEach(Sex.allCases) { Text($0.rawValue).tag($0) }
                    }
                    Stepper(value: $store.data.heightCm, in: 100...230, step: 1) {
                        row("Height", "\(Int(p.heightCm)) cm")
                    }
                    Stepper(value: $store.data.weightKg, in: 30...250, step: 0.5) {
                        row("Weight", "\(p.weightKg.formatted(.number.precision(.fractionLength(0...1)))) kg")
                    }
                    Picker("Activity", selection: $store.data.activity) {
                        ForEach(ActivityLevel.allCases) { Text($0.rawValue).tag($0) }
                    }
                    Picker("Goal", selection: $store.data.goal) {
                        ForEach(BodyGoal.allCases) { Text($0.rawValue).tag($0) }
                    }
                } header: {
                    Text("About you")
                } footer: {
                    Text("Used only on this phone to work out your BMI and calorie advice.")
                }

                Section("Body mass index") {
                    HStack(alignment: .firstTextBaseline) {
                        Text(String(format: "%.1f", p.bmi))
                            .font(.system(size: 40, weight: .bold, design: .rounded))
                        Text(p.bmiCategory)
                            .font(.headline)
                            .foregroundStyle(color(for: p.bmi))
                    }
                    BMIBar(bmi: p.bmi)
                        .padding(.vertical, 4)
                    let range = p.healthyWeightRange
                    Text("Healthy weight for your height: \(range.lowerBound.formatted(.number.precision(.fractionLength(1)))) to \(range.upperBound.formatted(.number.precision(.fractionLength(1)))) kg")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Section {
                    row("Resting burn (BMR)", "\(p.bmr.formatted()) kcal")
                    row("To maintain weight", "\(p.maintenanceCalories.formatted()) kcal")
                    row("Your daily target", "\(p.targetCalories.formatted()) kcal", bold: true)
                    row("Protein", "about \(p.proteinGrams) g")
                    row("Water", "about \(p.waterLiters.formatted()) L")
                    row("Burned by activity today", "\(Int(health.todayCalories)) kcal")
                } header: {
                    Text("Daily calorie advice")
                } footer: {
                    Text("These are general estimates (Mifflin-St Jeor formula), not medical advice. BMI doesn't account for muscle, and calorie needs vary. If you're pregnant, under 18, or have a health condition, check with a doctor or dietitian.")
                }

                Section {
                    NavigationLink {
                        SettingsView()
                    } label: {
                        Label("Settings", systemImage: "gearshape.fill")
                    }
                }
            }
            .navigationTitle("Me")
        }
    }
}

struct BMIBar: View {
    let bmi: Double
    private let low = 15.0
    private let high = 40.0

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let span = high - low
            let position = (min(max(bmi, low), high) - low) / span * width
            ZStack(alignment: .leading) {
                HStack(spacing: 0) {
                    Color.blue.frame(width: width * (18.5 - low) / span)
                    Color.green.frame(width: width * (25 - 18.5) / span)
                    Color.orange.frame(width: width * (30 - 25) / span)
                    Color.red
                }
                .frame(height: 10)
                .clipShape(Capsule())

                Circle()
                    .fill(Color.white)
                    .overlay(Circle().stroke(Color.primary, lineWidth: 2))
                    .frame(width: 18, height: 18)
                    .offset(x: position - 9)
            }
        }
        .frame(height: 18)
    }
}
