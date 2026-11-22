import SwiftUI

struct SettingsView: View {
    @Environment(HealthManager.self) private var health
    @AppStorage("theme") private var themeRaw = ThemeColor.green.rawValue
    @AppStorage("appearance") private var appearance = 0
    @AppStorage("reminderEnabled") private var reminderEnabled = false
    @AppStorage("reminderMinutes") private var reminderMinutes = 18 * 60
    @AppStorage("nudgeEnabled") private var nudgeEnabled = false
    @AppStorage("nudgeMinutes") private var nudgeMinutes = 8 * 60
    @AppStorage("walkSaveHealth") private var walkSaveHealth = true
    @AppStorage("walkVoice") private var walkVoice = true
    @AppStorage("walkIntervalKm") private var walkIntervalKm = 1.0
    @AppStorage("walkSayPace") private var walkSayPace = true
    @AppStorage("walkSayTime") private var walkSayTime = true
    @AppStorage("walkSayCalories") private var walkSayCalories = true
    @AppStorage("walkSayCheer") private var walkSayCheer = true
    @AppStorage("walkHeadphonesOnly") private var walkHeadphonesOnly = false
    @State private var exportURL: URL?

    private func timeBinding(_ minutes: Binding<Int>) -> Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(bySettingHour: minutes.wrappedValue / 60,
                                      minute: minutes.wrappedValue % 60,
                                      second: 0, of: .now) ?? .now
            },
            set: { newValue in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: newValue)
                minutes.wrappedValue = (parts.hour ?? 8) * 60 + (parts.minute ?? 0)
            }
        )
    }

    var body: some View {
        @Bindable var health = health

        Form {
            Section {
                Stepper(value: $health.goal, in: 1_000...50_000, step: 500) {
                    HStack {
                        Text(health.useWeekendGoal ? "Weekday goal" : "Steps per day")
                        Spacer()
                        Text(health.goal.formatted()).foregroundStyle(.secondary)
                    }
                }
                Toggle("Different goal on weekends", isOn: $health.useWeekendGoal)
                if health.useWeekendGoal {
                    Stepper(value: $health.weekendGoal, in: 1_000...50_000, step: 500) {
                        HStack {
                            Text("Weekend goal")
                            Spacer()
                            Text(health.weekendGoal.formatted()).foregroundStyle(.secondary)
                        }
                    }
                }
            } header: {
                Text("Daily goal")
            }

            Section {
                Toggle("Save walks to Apple Health", isOn: $walkSaveHealth)
                Toggle("Voice coach", isOn: $walkVoice)
                if walkVoice {
                    Picker("Announce every", selection: $walkIntervalKm) {
                        Text("500 m").tag(0.5)
                        Text("1 km").tag(1.0)
                        Text("2 km").tag(2.0)
                        Text("5 km").tag(5.0)
                    }
                    Toggle("Say my pace", isOn: $walkSayPace)
                    Toggle("Say my total time", isOn: $walkSayTime)
                    Toggle("Say calories burned", isOn: $walkSayCalories)
                    Toggle("Add an encouraging line", isOn: $walkSayCheer)
                    Toggle("Only with headphones connected", isOn: $walkHeadphonesOnly)
                }
            } header: {
                Text("Walks")
            } footer: {
                Text("Finished walks are saved to Apple Health as a Walking workout with a route map, so Apple Fitness and apps like Strava can pick them up.")
            }

            Section {
                Toggle("Evening reminder", isOn: $reminderEnabled)
                if reminderEnabled {
                    DatePicker("Remind me at", selection: timeBinding($reminderMinutes),
                               displayedComponents: .hourAndMinute)
                }
                Toggle("Morning tip", isOn: $nudgeEnabled)
                if nudgeEnabled {
                    DatePicker("Send at", selection: timeBinding($nudgeMinutes),
                               displayedComponents: .hourAndMinute)
                }
            } header: {
                Text("Notifications")
            } footer: {
                Text("The evening reminder shows how many steps are left, and skips the day if you've hit your goal. The morning tip nudges you to open the app, where today's tip is waiting.")
            }

            Section("Appearance") {
                HStack {
                    Text("Colour")
                    Spacer()
                    ForEach(ThemeColor.allCases) { theme in
                        Button {
                            themeRaw = theme.rawValue
                        } label: {
                            Circle()
                                .fill(theme.color)
                                .frame(width: 28, height: 28)
                                .overlay(
                                    Circle().stroke(Color.primary, lineWidth: themeRaw == theme.rawValue ? 3 : 0)
                                        .padding(-3)
                                )
                        }
                        .buttonStyle(.plain)
                        .padding(.leading, 6)
                    }
                }
                Picker("Mode", selection: $appearance) {
                    Text("System").tag(0)
                    Text("Light").tag(1)
                    Text("Dark").tag(2)
                }
                .pickerStyle(.segmented)
            }

            Section {
                if let exportURL {
                    ShareLink(item: exportURL) {
                        Label("Export history (CSV)", systemImage: "tablecells")
                    }
                } else {
                    Label("Preparing your export...", systemImage: "tablecells")
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Your data")
            } footer: {
                Text("Three years of daily steps and distance as a spreadsheet file you can open in Numbers or Excel.")
            }

            Section {
                Button("Open Health permissions") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
            } footer: {
                Text("Steps are read from Apple Health, so iPhone and Apple Watch steps are combined without double counting. If numbers look empty, allow all the Health categories listed for this app.")
            }

            if !health.isHealthAvailable {
                Section {
                    Text("Health data isn't available on this device.")
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("Settings")
        .task { exportURL = await health.exportCSV() }
        .onChange(of: health.goal) {
            Task { await health.refreshStreak() }
            ReminderManager.shared.refresh(steps: health.todaySteps, goal: health.todayTarget)
        }
        .onChange(of: health.weekendGoal) {
            Task { await health.refreshStreak() }
            ReminderManager.shared.refresh(steps: health.todaySteps, goal: health.todayTarget)
        }
        .onChange(of: health.useWeekendGoal) {
            Task { await health.refreshStreak() }
            ReminderManager.shared.refresh(steps: health.todaySteps, goal: health.todayTarget)
        }
        .onChange(of: reminderEnabled) {
            Task {
                if reminderEnabled { _ = await ReminderManager.shared.requestPermission() }
                ReminderManager.shared.refresh(steps: health.todaySteps, goal: health.todayTarget)
            }
        }
        .onChange(of: reminderMinutes) {
            ReminderManager.shared.refresh(steps: health.todaySteps, goal: health.todayTarget)
        }
        .onChange(of: nudgeEnabled) {
            Task {
                if nudgeEnabled { _ = await ReminderManager.shared.requestPermission() }
                ReminderManager.shared.refreshMorning()
            }
        }
        .onChange(of: nudgeMinutes) {
            ReminderManager.shared.refreshMorning()
        }
    }
}
