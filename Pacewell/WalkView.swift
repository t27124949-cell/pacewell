import SwiftUI
import AVFoundation

struct WalkView: View {
    @Environment(WalkTracker.self) private var walk
    @Environment(\.dismiss) private var dismiss
    @State private var summary: WalkRecord?
    @AppStorage("walkVoice") private var walkVoice = true
    @AppStorage("walkVoiceId") private var walkVoiceId = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    if !walk.isAvailable {
                        Text("Step counting isn't available on this device.")
                            .foregroundStyle(.secondary)
                    }

                    Text(formatDuration(walk.elapsed))
                        .font(.system(size: 64, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .padding(.top, 8)

                    HStack(spacing: 12) {
                        StatCard(title: "Steps", value: walk.steps.formatted(), icon: "figure.walk")
                        StatCard(title: "Distance", value: String(format: "%.2f km", walk.distanceKm), icon: "location.fill")
                    }
                    StatCard(title: "Pace", value: paceText(km: walk.distanceKm, seconds: walk.elapsed), icon: "speedometer")

                    VStack(spacing: 10) {
                        Toggle(isOn: $walkVoice) {
                            Label("Voice coach every kilometre", systemImage: "speaker.wave.2.fill")
                        }
                        if walkVoice {
                            Picker("Voice", selection: $walkVoiceId) {
                                Text("Best available").tag("")
                                ForEach(WalkVoiceCoach.availableVoices(), id: \.identifier) { voice in
                                    Text("\(voice.name) (\(WalkVoiceCoach.qualityName(voice)))")
                                        .tag(voice.identifier)
                                }
                            }
                            Button("Hear this voice") { walk.previewVoice() }
                                .font(.subheadline)
                            Text("For a calmer, more natural voice: iPhone Settings, Accessibility, Spoken Content, Voices. Download one marked Premium or Enhanced, then pick it here.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding()
                    .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))

                    if walk.isWalking {
                        HStack(spacing: 12) {
                            Button {
                                if walk.isPaused { walk.resume() } else { walk.pause() }
                            } label: {
                                Label(walk.isPaused ? "Resume" : "Pause",
                                      systemImage: walk.isPaused ? "play.fill" : "pause.fill")
                                    .font(.title3.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.orange)

                            Button {
                                summary = walk.stop()
                            } label: {
                                Text("Finish")
                                    .font(.title3.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.red)
                        }
                        if walk.isPaused {
                            Text("Paused")
                                .font(.headline)
                                .foregroundStyle(.orange)
                        }
                    } else {
                        Button {
                            summary = nil
                            walk.start()
                        } label: {
                            Text("Start walk")
                                .font(.title3.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(!walk.isAvailable)
                    }

                    if let summary {
                        VStack(spacing: 4) {
                            Label("Walk saved", systemImage: "checkmark.circle.fill")
                                .font(.headline)
                                .foregroundStyle(Color.accentColor)
                            Text("\(formatDuration(summary.duration)) · \(summary.steps.formatted()) steps · \(String(format: "%.2f", summary.distanceKm)) km")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            if let route = summary.route, route.count >= 2 {
                                RouteMapView(route: route)
                                    .padding(.top, 8)
                            }
                            if !walk.healthStatus.isEmpty {
                                Label(walk.healthStatus, systemImage: "heart.fill")
                                    .font(.caption)
                                    .foregroundStyle(.pink)
                                    .padding(.top, 4)
                            }
                        }
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))
                    }

                    if !walk.history.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("Recent walks").font(.headline)
                            ForEach(walk.history.prefix(10)) { record in
                                NavigationLink {
                                    WalkDetailView(record: record)
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(record.start.formatted(.dateTime.weekday(.abbreviated).month().day().hour().minute()))
                                                .font(.subheadline.weight(.semibold))
                                            Text("\(formatDuration(record.duration)) · \(paceText(km: record.distanceKm, seconds: record.duration))")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        VStack(alignment: .trailing, spacing: 2) {
                                            Text("\(record.steps.formatted()) steps").font(.subheadline)
                                            Text(String(format: "%.2f km", record.distanceKm))
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                                Divider()
                            }
                        }
                        .padding()
                        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))
                    }

                    Text("You can lock your phone or leave Pacewell. Your walk keeps counting and catches up when you come back.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding()
            }
            .navigationTitle("Walk")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
