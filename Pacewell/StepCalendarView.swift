import SwiftUI
import Charts

struct PickedDay: Identifiable {
    let id: Date
}

/// Dates of a month laid out for a 7-column grid, with leading blanks.
func monthCells(_ monthStart: Date) -> [Date?] {
    let cal = Calendar.current
    guard let range = cal.range(of: .day, in: .month, for: monthStart) else { return [] }
    let firstWeekday = cal.component(.weekday, from: monthStart)
    let lead = (firstWeekday - cal.firstWeekday + 7) % 7
    var cells: [Date?] = Array(repeating: nil, count: lead)
    for day in range {
        cells.append(cal.date(byAdding: .day, value: day - 1, to: monthStart))
    }
    return cells
}

func shortSteps(_ value: Double) -> String {
    let n = Int(value)
    if n < 1000 { return "\(n)" }
    let k = (value / 100).rounded() / 10
    return k == k.rounded() ? "\(Int(k))k" : String(format: "%.1fk", k)
}

struct StepCalendarView: View {
    @Environment(HealthManager.self) private var health
    @State private var mode = 0
    @State private var month = StepCalendarView.startOfMonth(.now)
    @State private var year = Calendar.current.component(.year, from: .now)
    @State private var days: [Date: Double] = [:]
    @State private var picked: PickedDay?

    private var cal: Calendar { Calendar.current }

    static func startOfMonth(_ date: Date) -> Date {
        Calendar.current.dateInterval(of: .month, for: date)?.start ?? date
    }

    private var loadKey: String {
        mode == 0 ? "m\(month.timeIntervalSince1970)" : "y\(year)"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Picker("View", selection: $mode) {
                        Text("Month").tag(0)
                        Text("Year").tag(1)
                    }
                    .pickerStyle(.segmented)

                    if mode == 0 { monthContent } else { yearContent }
                }
                .padding()
            }
            .navigationTitle("Calendar")
            .task(id: loadKey) { await load() }
            .onChange(of: health.todaySteps) { Task { await load() } }
            .sheet(item: $picked) { day in
                DayDetailView(day: day.id)
                    .presentationDetents([.medium, .large])
            }
        }
    }

    // MARK: Loading

    private func load() async {
        let start: Date
        let end: Date
        if mode == 0 {
            start = month
            end = cal.date(byAdding: .month, value: 1, to: month) ?? month
        } else {
            start = cal.date(from: DateComponents(year: year, month: 1, day: 1)) ?? .now
            end = cal.date(from: DateComponents(year: year + 1, month: 1, day: 1)) ?? .now
        }
        let buckets = await health.dailySteps(from: start, to: min(end, Date.now))
        days = Dictionary(buckets.map { (cal.startOfDay(for: $0.date), $0.value) },
                          uniquingKeysWith: { _, latest in latest })
    }

    // MARK: Month

    private var canGoForward: Bool { month < StepCalendarView.startOfMonth(.now) }

    private func shiftMonth(_ delta: Int) {
        guard let next = cal.date(byAdding: .month, value: delta, to: month) else { return }
        if delta > 0 && next > StepCalendarView.startOfMonth(.now) { return }
        month = next
    }

    private var weekdaySymbols: [String] {
        let symbols = cal.veryShortStandaloneWeekdaySymbols
        let shift = cal.firstWeekday - 1
        return Array(symbols[shift...] + symbols[..<shift])
    }

    private var monthTotal: Int { Int(days.values.reduce(0, +)) }

    private var daysElapsedInMonth: Int {
        if month == StepCalendarView.startOfMonth(.now) {
            return cal.component(.day, from: .now)
        }
        return cal.range(of: .day, in: .month, for: month)?.count ?? 30
    }

    private var monthContent: some View {
        VStack(spacing: 16) {
            HStack {
                Button { shiftMonth(-1) } label: { Image(systemName: "chevron.left").font(.title3) }
                Spacer()
                VStack(spacing: 2) {
                    Text(month.formatted(.dateTime.month(.wide).year())).font(.headline)
                    Text("\(monthTotal.formatted()) steps").font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Button { shiftMonth(1) } label: { Image(systemName: "chevron.right").font(.title3) }
                    .disabled(!canGoForward)
            }

            HStack {
                ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { item in
                    Text(item.element)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 8) {
                ForEach(Array(monthCells(month).enumerated()), id: \.offset) { item in
                    if let date = item.element {
                        cell(for: date)
                    } else {
                        Color.clear.frame(height: 62)
                    }
                }
            }
            .gesture(
                DragGesture(minimumDistance: 30).onEnded { value in
                    if value.translation.width < -50 { shiftMonth(1) }
                    else if value.translation.width > 50 { shiftMonth(-1) }
                }
            )

            HStack(spacing: 12) {
                StatCard(title: "Daily average",
                         value: (monthTotal / max(daysElapsedInMonth, 1)).formatted(),
                         icon: "divide.circle.fill")
                StatCard(title: "Goal reached",
                         value: "\(days.filter { $0.value >= Double(health.target(on: $0.key)) }.count) days",
                         icon: "target")
            }
        }
    }

    private func cell(for date: Date) -> some View {
        let start = cal.startOfDay(for: date)
        let isFuture = date.timeIntervalSinceReferenceDate > Date.now.timeIntervalSinceReferenceDate
        return Button {
            picked = PickedDay(id: start)
        } label: {
            DayCell(date: date, steps: days[start], goal: health.target(on: date),
                    isToday: cal.isDateInToday(date), isFuture: isFuture)
        }
        .buttonStyle(.plain)
        .disabled(isFuture)
    }

    // MARK: Year

    private var yearContent: some View {
        VStack(spacing: 16) {
            HStack {
                Button { year -= 1 } label: { Image(systemName: "chevron.left").font(.title3) }
                Spacer()
                VStack(spacing: 2) {
                    Text(String(year)).font(.headline)
                    Text("\(Int(days.values.reduce(0, +)).formatted()) steps").font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Button { year += 1 } label: { Image(systemName: "chevron.right").font(.title3) }
                    .disabled(year >= cal.component(.year, from: .now))
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 18) {
                ForEach(1...12, id: \.self) { m in
                    if let start = cal.date(from: DateComponents(year: year, month: m, day: 1)) {
                        MiniMonth(monthStart: start, days: days, goalFor: { health.target(on: $0) }) {
                            month = start
                            mode = 0
                        }
                    }
                }
            }

            HStack(spacing: 6) {
                Text("Less").font(.caption).foregroundStyle(.secondary)
                ForEach([0.0, 0.25, 0.5, 0.75, 1.0], id: \.self) { level in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(level == 0 ? Color.gray.opacity(0.15) : Color.accentColor.opacity(0.2 + 0.8 * level))
                        .frame(width: 11, height: 11)
                }
                Text("More").font(.caption).foregroundStyle(.secondary)
            }
            Text("Tap a month to open it").font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct DayCell: View {
    let date: Date
    let steps: Double?
    let goal: Int
    let isToday: Bool
    let isFuture: Bool

    private var progress: Double {
        min((steps ?? 0) / Double(max(goal, 1)), 1)
    }
    private var hit: Bool { (steps ?? 0) >= Double(goal) }

    var body: some View {
        VStack(spacing: 2) {
            Text("\(Calendar.current.component(.day, from: date))")
                .font(.caption2)
                .fontWeight(isToday ? .bold : .regular)
                .foregroundStyle(isToday ? Color.accentColor : Color.secondary)
            ZStack {
                Circle().stroke(Color.accentColor.opacity(0.15), lineWidth: 3)
                if let steps, !isFuture {
                    if hit {
                        Circle().fill(Color.accentColor)
                    } else {
                        Circle()
                            .trim(from: 0, to: progress)
                            .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                    Text(shortSteps(steps))
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .minimumScaleFactor(0.6)
                        .foregroundStyle(hit ? Color.white : Color.primary)
                }
            }
            .frame(width: 40, height: 40)
        }
        .frame(maxWidth: .infinity)
        .opacity(isFuture ? 0.3 : 1)
    }
}

struct MiniMonth: View {
    let monthStart: Date
    let days: [Date: Double]
    let goalFor: (Date) -> Int
    let onTap: () -> Void

    private func color(for date: Date) -> Color {
        let start = Calendar.current.startOfDay(for: date)
        guard date.timeIntervalSinceReferenceDate <= Date.now.timeIntervalSinceReferenceDate,
              let value = days[start], value > 0 else {
            return Color.gray.opacity(0.15)
        }
        return Color.accentColor.opacity(0.2 + 0.8 * min(value / Double(max(goalFor(date), 1)), 1))
    }

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 6) {
                Text(monthStart.formatted(.dateTime.month(.abbreviated)))
                    .font(.caption.weight(.semibold))
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(11), spacing: 2), count: 7), spacing: 2) {
                    ForEach(Array(monthCells(monthStart).enumerated()), id: \.offset) { item in
                        if let date = item.element {
                            RoundedRectangle(cornerRadius: 2)
                                .fill(color(for: date))
                                .frame(width: 11, height: 11)
                        } else {
                            Color.clear.frame(width: 11, height: 11)
                        }
                    }
                }
            }
        }
        .buttonStyle(.plain)
    }
}

struct DayDetailView: View {
    let day: Date
    @Environment(HealthManager.self) private var health
    @Environment(\.dismiss) private var dismiss
    @State private var detail = DayDetail(hourly: [], steps: 0, km: 0, kcal: 0)
    @AppStorage private var note: String

    init(day: Date) {
        self.day = day
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: day)
        let key = "note-\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)"
        _note = AppStorage(wrappedValue: "", key)
    }

    private var progress: Double {
        min(Double(detail.steps) / Double(max(health.target(on: day), 1)), 1)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    VStack(spacing: 4) {
                        Text(detail.steps.formatted())
                            .font(.system(size: 48, weight: .bold, design: .rounded))
                        Text("\(Int(progress * 100))% of \(health.target(on: day).formatted()) goal")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        ProgressView(value: progress)
                            .tint(Color.accentColor)
                            .padding(.top, 6)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Steps by hour").font(.headline)
                        Chart(detail.hourly) { bucket in
                            BarMark(x: .value("Hour", bucket.date, unit: .hour),
                                    y: .value("Steps", bucket.value))
                                .foregroundStyle(Color.accentColor)
                        }
                        .chartXAxis {
                            AxisMarks(values: .stride(by: .hour, count: 6)) {
                                AxisGridLine()
                                AxisValueLabel(format: .dateTime.hour())
                            }
                        }
                        .frame(height: 150)
                    }
                    .padding()
                    .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))

                    HStack(spacing: 12) {
                        StatCard(title: "Distance", value: String(format: "%.2f km", detail.km), icon: "location.fill")
                        StatCard(title: "Active energy", value: "\(Int(detail.kcal)) kcal", icon: "flame.fill")
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Note").font(.headline)
                        TextField("Add a note about this day...", text: $note, axis: .vertical)
                            .lineLimit(3...6)
                            .textFieldStyle(.roundedBorder)
                    }
                }
                .padding()
            }
            .navigationTitle(day.formatted(.dateTime.weekday(.wide).month().day()))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .task { detail = await health.detail(for: day) }
        }
    }
}
