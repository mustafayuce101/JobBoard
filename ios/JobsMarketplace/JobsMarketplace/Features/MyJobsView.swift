import SwiftUI

/// Jobs owned by the signed-in user, with a peek at incoming responses.
struct MyJobsView: View {
    @State private var jobs: [Job] = []
    @State private var loading = false
    @State private var error: String?

    @Environment(SessionStore.self) private var session

    var body: some View {
        NavigationStack {
            GlassScreen {
                content
            }
            .navigationTitle("My Jobs")
            .navigationBarTitleDisplayMode(.large)
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
            .navigationDestination(for: Job.self) { job in
                MyJobDetail(job: job)
            }
        }
        .task(id: session.isAuthenticated) { await load() }
    }

    @ViewBuilder private var content: some View {
        if !session.isAuthenticated {
            ContentUnavailableView(
                "Sign in to see your jobs",
                systemImage: "person.crop.circle.badge.questionmark")
        } else if loading && jobs.isEmpty {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if jobs.isEmpty && error == nil {
            ContentUnavailableView(
                "No jobs yet",
                systemImage: "tray",
                description: Text("Jobs you post will appear here."))
        } else {
            ScrollView {
                LazyVStack(spacing: 16) {
                    if let err = error {
                        GlassCard {
                            Label(err, systemImage: "exclamationmark.triangle").padding()
                        }
                    }
                    ForEach(jobs) { job in
                        NavigationLink(value: job) {
                            GlassCard {
                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(job.title).font(.headline)
                                        if let date = job.createdUtc {
                                            Text(date.formatted(date: .abbreviated, time: .omitted))
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer()
                                    Text(job.formattedPrice)
                                        .font(.subheadline).bold()
                                    Image(systemName: "chevron.right")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                .padding(14)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
            }
            .refreshable { await load() }
        }
    }

    private func load() async {
        guard session.isAuthenticated else { return }
        loading = true; error = nil
        defer { loading = false }
        do {
            let page = try await APIClient.shared.myJobs()
            jobs = page.items
        } catch {
            self.error = error.localizedDescription
        }
    }
}

// ----------------------------------------------------------------------------
// Owner-side detail: gallery + list of responses received.
// ----------------------------------------------------------------------------

private struct MyJobDetail: View {
    let job: Job
    @State private var responses: [JobResponse] = []
    @State private var loading = false
    @State private var ratingTarget: JobResponse?
    @State private var showChat = false

    var body: some View {
        GlassScreen {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    PhotoGallery(urls: job.imageUrls.compactMap { URL(string: $0) })

                    Text(job.title).font(.title2).bold()

                    GlassCard {
                        HStack {
                            Label("\(responses.count) responses", systemImage: "bubble.left.and.bubble.right")
                                .font(.subheadline)
                            Spacer()
                            if loading { ProgressView().scaleEffect(0.7) }
                        }
                        .padding(14)
                    }

                    ForEach(responses) { r in
                        GlassCard {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Image(systemName: "person.circle.fill")
                                        .foregroundStyle(.secondary)
                                    StarBadge(rating: r.responderRating)
                                    if let offer = r.offeredPrice {
                                        Text("Offered \(format(offer))")
                                            .font(.caption).bold()
                                    }
                                    Spacer()
                                    if let d = r.createdUtc {
                                        Text(d.formatted(.relative(presentation: .named)))
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Text(r.message)
                                    .font(.body)
                                    .fixedSize(horizontal: false, vertical: true)

                                if r.responderId != nil {
                                    HStack(spacing: 16) {
                                        Button {
                                            ratingTarget = r
                                        } label: {
                                            Label("Rate", systemImage: "star")
                                                .font(.caption)
                                        }
                                        Button {
                                            showChat = true
                                        } label: {
                                            Label("Chat", systemImage: "bubble.left.and.bubble.right")
                                                .font(.caption)
                                        }
                                    }
                                    .buttonStyle(.borderless)
                                    .foregroundStyle(.secondary)
                                }
                            }
                            .padding(14)
                        }
                    }

                    if responses.isEmpty && !loading {
                        Text("No responses yet.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.top, 20)
                    }
                }
                .padding(16)
            }
        }
        .navigationTitle("My Job")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
        .task { await loadResponses() }
        .sheet(item: $ratingTarget) { target in
            RateSheet(
                jobId: job.id,
                rateeUserId: target.responderId ?? "",
                rateeLabel: "this responder",
                onDone: { _ in Task { await loadResponses() } }
            )
            .presentationDetents([.medium])
            .presentationBackground(.thinMaterial)
        }
        .sheet(isPresented: $showChat) {
            ChatView(jobId: job.id, jobTitle: job.title)
                .presentationDetents([.large])
        }
    }

    private func loadResponses() async {
        loading = true
        defer { loading = false }
        responses = (try? await APIClient.shared.responses(for: job.id)) ?? []
    }

    private func format(_ d: Decimal) -> String {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencyCode = job.priceCurrency
        return f.string(from: d as NSDecimalNumber) ?? "\(d)"
    }
}
