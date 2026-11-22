import SwiftUI

struct Journey: Identifiable {
    let id: String
    let name: String
    let km: Double
}

enum Journeys {
    /// Approximate distances, in kilometres.
    static let all: [Journey] = [
        Journey(id: "tema", name: "Accra to Tema", km: 25),
        Journey(id: "cape", name: "Accra to Cape Coast", km: 145),
        Journey(id: "kumasi", name: "Accra to Kumasi", km: 250),
        Journey(id: "lagos", name: "Accra to Lagos", km: 470),
        Journey(id: "tamale", name: "Accra to Tamale", km: 600),
        Journey(id: "dakar", name: "Accra to Dakar", km: 2_500),
        Journey(id: "london", name: "Accra to London", km: 5_100),
        Journey(id: "wall", name: "The Great Wall of China", km: 21_196),
        Journey(id: "earth", name: "Once around the Earth", km: 40_075)
    ]
}

struct MilestonesCard: View {
    @Environment(HealthManager.self) private var health

    /// Real walked distance from Health, or an estimate from steps if there isn't any.
    private var km: Double {
        health.lifetimeKm > 0 ? health.lifetimeKm : Double(health.lifetime) * 0.00075
    }

    var body: some View {
        let done = Journeys.all.filter { km >= $0.km }
        let next = Journeys.all.first { km < $0.km }

        Card(title: "Your journeys", icon: "map.fill") {
            Text("You've walked about \(Int(km).formatted()) km in total.")
                .font(.subheadline)

            if let next {
                let previous = done.last?.km ?? 0
                let progress = (km - previous) / max(next.km - previous, 1)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Next: \(next.name) (\(Int(next.km).formatted()) km)")
                        .font(.subheadline.weight(.semibold))
                    ProgressView(value: min(max(progress, 0), 1))
                        .tint(Color.accentColor)
                    Text("\(Int(max(next.km - km, 0)).formatted()) km to go")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else {
                Label("You've gone all the way around the Earth!", systemImage: "globe.europe.africa.fill")
                    .font(.subheadline.weight(.semibold))
            }

            if !done.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(done.reversed()) { journey in
                        Label(journey.name, systemImage: "checkmark.circle.fill")
                            .font(.subheadline)
                            .foregroundStyle(Color.accentColor)
                    }
                }
            }
            Text("Distances are approximate.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
