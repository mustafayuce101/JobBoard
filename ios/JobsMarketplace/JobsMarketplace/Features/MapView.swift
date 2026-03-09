import SwiftUI
import MapKit

/// Map showing each job as a pin + its coverage radius as a translucent circle.
struct JobsMapView: View {
    @State private var model = FeedModel()
    @State private var camera: MapCameraPosition = .automatic
    @State private var selected: Job?

    @Environment(LocationService.self) private var location

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                Map(position: $camera, selection: $selected) {
                    UserAnnotation()

                    ForEach(model.jobs) { job in
                        // Radius circle. Transparent fill so overlapping radii
                        // blend naturally.
                        MapCircle(center: job.coordinate, radius: CLLocationDistance(job.radiusMeters))
                            .foregroundStyle(.teal.opacity(0.12))
                            .stroke(.teal.opacity(0.5), lineWidth: 1.5)

                        Marker(job.title, systemImage: "hammer.fill", coordinate: job.coordinate)
                            .tint(.indigo)
                            .tag(job)
                    }
                }
                .mapStyle(.standard(elevation: .realistic))
                .mapControls {
                    MapUserLocationButton()
                    MapCompass()
                }
                .ignoresSafeArea(edges: .bottom)

                // Floating detail card for the selected marker.
                if let job = selected {
                    NavigationLink(value: job) {
                        GlassCard {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(job.title).font(.headline)
                                    if let dist = job.formattedDistance {
                                        Text(dist).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Text(job.formattedPrice).font(.headline)
                                Image(systemName: "arrow.right").font(.caption)
                            }
                            .padding(14)
                        }
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .navigationTitle("Map")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
            .navigationDestination(for: Job.self) { JobDetailView(job: $0) }
            .animation(.spring(duration: 0.3), value: selected)
        }
        .task {
            await model.load(near: location.lastLocation)
            if let c = location.lastLocation {
                camera = .region(.init(center: c, latitudinalMeters: 8000, longitudinalMeters: 8000))
            }
        }
    }
}
