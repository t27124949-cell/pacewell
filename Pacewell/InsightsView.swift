import SwiftUI
import Charts

struct Card<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: icon)
                .font(.headline)
            content
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))
    }
}

struct InsightsView: View {
    @Environment(HealthManager.self) private var health
    @Environment(ProfileStore.self) private var profile
    @Environment(AICoach.self) private var coach
    @State private var comparison = Comparison()
    @State private var question = ""

    private var insights: Insights {
        Insights(days: health.yearDays, goal: health.goal, lifetime: health.lifetime,
                 weekendGoal: health.useWeekendGoal ? health.weekendGoal : nil)
    }

    private var context: String {
        insights.contextText(profile: profile.data, comparison: comparison)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    coachCard
                    MilestonesCard()
                    compareCard
                    HealthSignalsCard()
                    SleepCard()
                    WeeklyReportCard()
                    smartGoalCard
                    recordsCard
                    weekdayCard
                    badgesCard
                }
                .padding()
            }
            .navigationTitle("Insights")
            .task { comparison = await health.comparison() }
            .onChange(of: health.todaySteps) {
                Task { comparison = await health.comparison() }
            }
            .refreshable {
                await health.refreshAll()
                comparison = await health.comparison()
            }
        }
    }

    // MARK: AI coach

    private var coachCard: some View {
        Card(title: "AI coach", icon: "sparkles") {
            if let message = coach.availabilityMessage {
                Text(message).font(.subheadline).foregroundStyle(.secondary)
            } else {
                Button {
                    let text = context
                    Task { await coach.summarize(context: text) }
                } label: {
                    Label("Weekly summary", systemImage: "text.badge.star")
                }
                .buttonStyle(.borderedProminent)
                .disabled(coach.isBusy)

                HStack {
                    TextField("Ask about your steps...", text: $question)
                        .textFieldStyle(.roundedBorder)
                        .submitLabel(.send)
                        .onSubmit(send)
                    Button(action: send) {
                        Image(systemName: "arrow.up.circle.fill").font(.title2)
                    }
                    .disabled(question.trimmingCharacters(in: .whitespaces).isEmpty || coach.isBusy)
                }

                if coach.isBusy { ProgressView() }
                if !coach.reply.isEmpty {
                    Text(coach.reply)
                        .font(.subheadline)
                        .textSelection(.enabled)
                }
                Text("Runs on your iPhone. Your data stays on the device.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func send() {
        let text = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        question = ""
        let data = context
        Task { await coach.ask(text, context: data) }
    }

    // MARK: Compare

    private var compareCard: some View {
        Card(title: "Compared with before", icon: "arrow.left.arrow.right") {
            ComparisonRow(title: "This week vs same point last week",
                          now: comparison.weekNow, previous: comparison.weekPrev)
            Divider()
            ComparisonRow(title: "This month vs same point last month",
                          now: comparison.monthNow, previous: comparison.monthPrev)
        }
    }

    // MARK: Smart goal

    private var smartGoalCard: some View {
        let suggested = insights.smartGoal
        return Card(title: "Smart goal", icon: "wand.and.stars") {
            Text("Based on your last 14 days, a realistic goal is \(suggested.formatted()) steps a day.")
                .font(.subheadline)
            if suggested != health.goal {
                Button("Use \(suggested.formatted()) steps") { health.goal = suggested }
                    .buttonStyle(.bordered)
            } else {
                Label("This is your current goal", systemImage: "checkmark.circle.fill")
                    .font(.subheadline)
                    .foregroundStyle(Color.accentColor)
            }
        }
    }

    // MARK: Records

    private var recordsCard: some View {
        let info = insights
        return Card(title: "Personal records", icon: "trophy.fill") {
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    StatCard(title: "Best day", value: Int(info.bestDay?.value ?? 0).formatted(), icon: "star.fill")
                    StatCard(title: "Best week", value: info.bestWeek.formatted(), icon: "calendar")
                }
                HStack(spacing: 12) {
                    StatCard(title: "Longest streak", value: "\(info.longestStreak) days", icon: "flame.fill")
                    StatCard(title: "Lifetime", value: info.lifetime.formatted(), icon: "infinity")
                }
                HStack(spacing: 12) {
                    StatCard(title: "30-day average", value: info.average30.formatted(), icon: "divide.circle.fill")
                    StatCard(title: "Goal days (year)", value: info.goalDays.formatted(), icon: "target")
                }
            }
        }
    }

    // MARK: Weekday pattern

    private var weekdayCard: some View {
        let info = insights
        let best = info.bestWeekday
        return Card(title: "Your weekly pattern", icon: "chart.bar.xaxis") {
            Chart(info.weekdayAverages) { item in
                BarMark(x: .value("Day", item.label), y: .value("Average", item.average))
                    .foregroundStyle(item.id == best?.id ? Color.accentColor : Color.accentColor.opacity(0.45))
            }
            .frame(height: 160)
            if let best {
                Text("You walk the most on \(Calendar.current.weekdaySymbols[best.id - 1])s, averaging \(Int(best.average).formatted()) steps.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Badges

    private var badgesCard: some View {
        let badges = insights.badges
        return Card(title: "Badges (\(badges.filter(\.earned).count) of \(badges.count))", icon: "medal.fill") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 16) {
                ForEach(badges) { badge in
                    VStack(spacing: 6) {
                        ZStack {
                            Circle()
                                .fill(badge.earned ? Color.accentColor : Color.gray.opacity(0.2))
                                .frame(width: 54, height: 54)
                            Image(systemName: badge.earned ? badge.icon : "lock.fill")
                                .font(.title3)
                                .foregroundStyle(badge.earned ? Color.white : Color.secondary)
                        }
                        Text(badge.title)
                            .font(.caption.weight(.semibold))
                            .multilineTextAlignment(.center)
                        Text(badge.detail)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .opacity(badge.earned ? 1 : 0.7)
                }
            }
        }
    }
}

struct ComparisonRow: View {
    let title: String
    let now: Int
    let previous: Int

    private var change: Double? {
        previous > 0 ? (Double(now - previous) / Double(previous)) * 100 : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline) {
                Text(now.formatted()).font(.title3.weight(.bold))
                Text("vs \(previous.formatted())").font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                if let change {
                    Label("\(abs(Int(change.rounded())))%",
                          systemImage: change >= 0 ? "arrow.up.right" : "arrow.down.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(change >= 0 ? Color.green : Color.orange)
                }
            }
        }
    }
}
