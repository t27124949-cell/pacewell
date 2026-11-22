import SwiftUI
import MapKit

struct RouteMapView: View {
    let route: [RoutePoint]

    private var coords: [CLLocationCoordinate2D] {
        route.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) }
    }

    private func visibleRect() -> MKMapRect {
        var rect = MKMapRect.null
        for c in coords {
            let p = MKMapPoint(c)
            rect = rect.union(MKMapRect(x: p.x, y: p.y, width: 1, height: 1))
        }
        let padX = rect.width * 0.25 + 1500
        let padY = rect.height * 0.25 + 1500
        return rect.insetBy(dx: -padX, dy: -padY)
    }

    var body: some View {
        let points = coords
        Map(initialPosition: .rect(visibleRect()), interactionModes: [.zoom, .pan]) {
            MapPolyline(coordinates: points)
                .stroke(Color.green, lineWidth: 5)
            if let first = points.first {
                Marker("Start", systemImage: "flag.fill", coordinate: first).tint(.green)
            }
            if let last = points.last {
                Marker("Finish", systemImage: "checkmark", coordinate: last).tint(.red)
            }
        }
        .frame(height: 240)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

/// Details of one saved walk, with its route.
struct WalkDetailView: View {
    let record: WalkRecord

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if let route = record.route, route.count >= 2 {
                    RouteMapView(route: route)
                } else {
                    Text("No route was recorded for this walk.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))
                }
                HStack(spacing: 12) {
                    StatCard(title: "Time", value: formatDuration(record.duration), icon: "clock")
                    StatCard(title: "Distance", value: String(format: "%.2f km", record.distanceKm), icon: "location.fill")
                }
                HStack(spacing: 12) {
                    StatCard(title: "Steps", value: record.steps.formatted(), icon: "figure.walk")
                    StatCard(title: "Pace", value: paceText(km: record.distanceKm, seconds: record.duration), icon: "speedometer")
                }
                if let kcal = record.kcal {
                    StatCard(title: "Calories", value: "\(kcal) kcal", icon: "flame.fill")
                }
                if record.savedToHealth == true {
                    Label("Saved to Apple Health", systemImage: "heart.fill")
                        .font(.subheadline)
                        .foregroundStyle(.pink)
                }
            }
            .padding()
        }
        .navigationTitle(record.start.formatted(.dateTime.weekday(.abbreviated).month().day()))
        .navigationBarTitleDisplayMode(.inline)
    }
}
