import Foundation
import SwiftUI

enum ThemeColor: String, CaseIterable, Identifiable {
    case green, blue, orange, pink, purple
    var id: String { rawValue }

    var color: Color {
        switch self {
        case .green: return .green
        case .blue: return .blue
        case .orange: return .orange
        case .pink: return .pink
        case .purple: return .purple
        }
    }
}

struct StepBucket: Identifiable {
    let id = UUID()
    let date: Date
    let value: Double
}

enum Period: String, CaseIterable, Identifiable {
    case week = "Week"
    case month = "Month"
    case year = "Year"

    var id: String { rawValue }

    /// Bars are days for week/month, months for year.
    var component: Calendar.Component { self == .year ? .month : .day }

    var interval: DateComponents {
        self == .year ? DateComponents(month: 1) : DateComponents(day: 1)
    }

    /// Start of the current week / month / year, through now.
    func range(now: Date = .now, calendar: Calendar = .current) -> (start: Date, end: Date) {
        let unit: Calendar.Component = {
            switch self {
            case .week: return .weekOfYear
            case .month: return .month
            case .year: return .year
            }
        }()
        let start = calendar.dateInterval(of: unit, for: now)?.start ?? calendar.startOfDay(for: now)
        return (start, now)
    }

    var bestLabel: String { self == .year ? "Best month" : "Best day" }
}
