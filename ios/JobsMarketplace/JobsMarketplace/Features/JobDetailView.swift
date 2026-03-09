import SwiftUI
import MapKit

/// Full job view: photo gallery, description, price, mini-map with radius,
/// and a "Respond" button (sheet) for authenticated users.
struct JobDetailView: View {
    let job: Job

    @Environment(SessionStore.self) private var session
    @State private var showRespond = false
    @State private var showLogin = false
    @State private var showRatePoster = false

    private var photoURLs: [URL] {
        job.imageUrls.compactMap { URL(string: $0) }
    }

    var body: some View {
        GlassScreen {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    PhotoGallery(urls: photoURLs)

                    // Title + chips
                    VStack(alignment: .leading, spacing: 10) {
                        Text(job.title)
                            .font(.title2).bold()

                        HStack(spacing: 8) {
                            StarBadge(rating: job.ownerRating)
                            Text("Posted by the job owner")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }

                        HStack(spacing: 6) {
                            if let cat = job.category, !cat.isEmpty {
                                Chip(text: cat.capitalized, systemImage: "tag")
                            }
                            if let dist = job.formattedDistance {
                                Chip(text: dist, systemImage: "location")
                            }
                            Chip(
                                text: "\(job.radiusMeters / 1000) km radius",
                                systemImage: "circle.dashed")
                        }
                    }

                    // Price card
                    GlassCard {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Budget")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(job.formattedPrice)
                                    .font(.title3).bold()
                                    .monospacedDigit()
                            }
                            Spacer()
                            Image(systemName: "dollarsign.circle.fill")
                                .font(.title)
                                .foregroundStyle(.secondary)
                        }
                        .padding(16)
                    }

                    // Description
                    if let desc = job.description, !desc.isEmpty {
                        GlassCard {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Description")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(desc)
                                    .font(.body)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                        }
                    }

                    // Mini map with radius
                    GlassCard(cornerRadius: 24) {
                        Map {
                            MapCircle(center: job.coordinate, radius: CLLocationDistance(job.radiusMeters))
                                .foregroundStyle(.teal.opacity(0.15))
                                .stroke(.teal.opacity(0.6), lineWidth: 2)
                            Marker(job.title, coordinate: job.coordinate)
                                .tint(.indigo)
                        }
                        .mapStyle(.standard)
                        .frame(height: 200)
                        .allowsHitTesting(false)
                    }

                    // Respond CTA
                    Button {
                        if session.isAuthenticated { showRespond = true }
                        else { showLogin = true }
                    } label: {
                        Label("Respond to this job", systemImage: "paperplane.fill")
                    }
                    .buttonStyle(GlassButtonStyle())
                    .padding(.top, 4)

                    // Responders rate the poster after working together.
                    if session.isAuthenticated, let ownerId = job.ownerId {
                        Button {
                            showRatePoster = true
                        } label: {
                            Label("Rate the job poster", systemImage: "star")
                        }
                        .buttonStyle(.borderless)
                        .font(.subheadline)
                        .frame(maxWidth: .infinity)
                        .sheet(isPresented: $showRatePoster) {
                            RateSheet(jobId: job.id, rateeUserId: ownerId, rateeLabel: "the job poster")
                                .presentationDetents([.medium])
                                .presentationBackground(.thinMaterial)
                        }
                    }

                    if let date = job.createdUtc {
                        Text("Posted \(date.formatted(.relative(presentation: .named)))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
                .padding(16)
                .padding(.bottom, 24)
            }
        }
        .navigationTitle("Job")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
        .sheet(isPresented: $showRespond) {
            RespondView(job: job)
                .presentationDetents([.medium, .large])
                .presentationBackground(.thinMaterial)
        }
        .sheet(isPresented: $showLogin) {
            LoginView()
                .presentationBackground(.thinMaterial)
        }
    }
}
