import SwiftUI
import CoreLocation

@MainActor
@Observable
final class FeedModel {
    var jobs: [Job] = []
    var page = 1
    var hasMore = false
    var loading = false
    var error: String?

    func load(near coord: CLLocationCoordinate2D?, reset: Bool = true) async {
        if reset { page = 1; jobs = [] }
        loading = true; error = nil
        defer { loading = false }
        do {
            let result = try await APIClient.shared.listJobs(near: coord, page: page)
            if reset { jobs = result.items } else { jobs.append(contentsOf: result.items) }
            hasMore = result.hasMore
        } catch {
            self.error = error.localizedDescription
        }
    }

    func loadMore(near coord: CLLocationCoordinate2D?) async {
        guard hasMore, !loading else { return }
        page += 1
        await load(near: coord, reset: false)
    }
}

struct FeedView: View {
    @State private var model = FeedModel()
    @Environment(LocationService.self) private var location

    var body: some View {
        NavigationStack {
            GlassScreen {
                ScrollView {
                    LazyVStack(spacing: 16) {
                        if let err = model.error {
                            GlassCard {
                                Label(err, systemImage: "exclamationmark.triangle")
                                    .padding()
                            }
                        }

                        ForEach(model.jobs) { job in
                            NavigationLink(value: job) {
                                JobRow(job: job)
                            }
                            .buttonStyle(.plain)
                        }

                        if model.hasMore {
                            ProgressView()
                                .padding()
                                .task { await model.loadMore(near: location.lastLocation) }
                        }

                        if !model.loading && model.jobs.isEmpty && model.error == nil {
                            ContentUnavailableView(
                                "No jobs nearby",
                                systemImage: "mappin.slash",
                                description: Text("Move closer or widen your search."))
                                .padding(.top, 60)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
                .refreshable { await model.load(near: location.lastLocation) }
            }
            .navigationTitle("Nearby Jobs")
            .navigationBarTitleDisplayMode(.large)
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
            .navigationDestination(for: Job.self) { JobDetailView(job: $0) }
        }
        .task { await model.load(near: location.lastLocation) }
        .onChange(of: location.lastLocation?.latitude) { _, _ in
            Task { await model.load(near: location.lastLocation) }
        }
    }
}

private struct JobRow: View {
    let job: Job

    var body: some View {
        GlassCard {
            HStack(spacing: 14) {
                thumbnail
                VStack(alignment: .leading, spacing: 6) {
                    Text(job.title)
                        .font(.headline)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    if let desc = job.description, !desc.isEmpty {
                        Text(desc)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }

                    HStack(spacing: 6) {
                        StarBadge(rating: job.ownerRating)
                        if let cat = job.category, !cat.isEmpty {
                            Chip(text: cat.capitalized, systemImage: "tag")
                        }
                        if let dist = job.formattedDistance {
                            Chip(text: dist, systemImage: "location")
                        }
                    }
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing) {
                    Text(job.formattedPrice)
                        .font(.headline)
                        .monospacedDigit()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.top, 4)
                }
            }
            .padding(14)
        }
    }

    @ViewBuilder private var thumbnail: some View {
        if let first = job.imageUrls.first, let url = URL(string: first) {
            AsyncImage(url: url) { phase in
                if let img = phase.image { img.resizable().scaledToFill() }
                else { Color.gray.opacity(0.2) }
            }
            .frame(width: 70, height: 70)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        } else {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.thinMaterial)
                .frame(width: 70, height: 70)
                .overlay { Image(systemName: "hammer").foregroundStyle(.secondary) }
        }
    }
}
