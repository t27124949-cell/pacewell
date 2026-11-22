import SwiftUI
import UIKit
import Observation

struct CelebrationItem: Identifiable {
    let id = UUID()
    let icon: String
    let title: String
    let message: String
}

/// Decides when to throw confetti: first time you hit today's goal, and every new badge.
@MainActor
@Observable
final class CelebrationManager {
    var current: CelebrationItem?
    private var queue: [CelebrationItem] = []

    private var todayStamp: String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: .now)
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }

    func check(health: HealthManager) {
        let defaults = UserDefaults.standard

        if health.todaySteps > 0,
           health.todaySteps >= health.todayTarget,
           defaults.string(forKey: "goalCelebratedDay") != todayStamp {
            defaults.set(todayStamp, forKey: "goalCelebratedDay")
            enqueue(CelebrationItem(icon: "party.popper.fill",
                                    title: "Goal reached!",
                                    message: "\(health.todaySteps.formatted()) steps today. Nice work."))
        }

        // Wait until the data has loaded so old badges don't all pop up at once.
        guard !health.yearDays.isEmpty, health.lifetime > 0 else { return }
        let insights = Insights(days: health.yearDays, goal: health.goal, lifetime: health.lifetime,
                                weekendGoal: health.useWeekendGoal ? health.weekendGoal : nil)
        let earned = insights.badges.filter { $0.earned }
        let earnedIDs = earned.map { $0.id }
        let known = defaults.stringArray(forKey: "earnedBadges")

        if let known {
            for badge in earned where !known.contains(badge.id) {
                enqueue(CelebrationItem(icon: badge.icon,
                                        title: "New badge: \(badge.title)",
                                        message: badge.detail))
            }
        }
        if known == nil || Set(known ?? []) != Set(earnedIDs) {
            defaults.set(earnedIDs, forKey: "earnedBadges")
        }
    }

    private func enqueue(_ item: CelebrationItem) {
        if current == nil {
            show(item)
        } else {
            queue.append(item)
        }
    }

    private func show(_ item: CelebrationItem) {
        current = item
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    func dismiss() {
        if queue.isEmpty {
            current = nil
        } else {
            show(queue.removeFirst())
        }
    }
}

struct CelebrationOverlay: View {
    @Environment(CelebrationManager.self) private var celebration

    var body: some View {
        if let item = celebration.current {
            ZStack {
                Color.black.opacity(0.35)
                    .ignoresSafeArea()
                    .onTapGesture { celebration.dismiss() }
                ConfettiView()
                    .id(item.id)
                    .ignoresSafeArea()
                VStack(spacing: 14) {
                    Image(systemName: item.icon)
                        .font(.system(size: 54))
                        .foregroundStyle(Color.accentColor)
                    Text(item.title)
                        .font(.title2.bold())
                        .multilineTextAlignment(.center)
                    Text(item.message)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    Button("Nice!") { celebration.dismiss() }
                        .buttonStyle(.borderedProminent)
                }
                .padding(28)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24))
                .padding(40)
            }
            .transition(.opacity)
        }
    }
}

struct ConfettiPiece: Identifiable {
    let id = UUID()
    let x = CGFloat.random(in: 0...1)
    let delay = Double.random(in: 0...0.7)
    let duration = Double.random(in: 1.8...3.2)
    let size = CGFloat.random(in: 6...11)
    let spin = Double.random(in: 180...720)
    let color: Color = [Color.red, .orange, .yellow, .green, .blue, .pink, .purple].randomElement() ?? .green
}

struct ConfettiView: View {
    @State private var fall = false
    @State private var pieces: [ConfettiPiece] = (0..<70).map { _ in ConfettiPiece() }

    var body: some View {
        GeometryReader { geo in
            ForEach(pieces) { piece in
                RoundedRectangle(cornerRadius: 2)
                    .fill(piece.color)
                    .frame(width: piece.size, height: piece.size * 1.6)
                    .rotationEffect(.degrees(fall ? piece.spin : 0))
                    .position(x: piece.x * geo.size.width,
                              y: fall ? geo.size.height + 40 : -40)
                    .animation(.easeIn(duration: piece.duration).delay(piece.delay), value: fall)
            }
        }
        .allowsHitTesting(false)
        .onAppear { fall = true }
    }
}
