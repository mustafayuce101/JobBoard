import SwiftUI

// ----------------------------------------------------------------------------
// Star-rating building blocks.
// ----------------------------------------------------------------------------

/// Compact read-only badge: ★ 4.3 (12)
/// Shows "New" when the user has no ratings yet.
struct StarBadge: View {
    let rating: UserRating?

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "star.fill")
                .font(.caption2)
                .foregroundStyle(rating == nil ? Color.secondary : .yellow)
            if let r = rating {
                Text(r.formatted)
                    .font(.caption).fontWeight(.semibold)
                    .monospacedDigit()
                Text("(\(r.count))")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            } else {
                Text("New")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(.regularMaterial, in: Capsule())
        .overlay { Capsule().strokeBorder(.white.opacity(0.25), lineWidth: 0.5) }
    }
}

/// Interactive 1–5 star picker.
struct StarPicker: View {
    @Binding var stars: Int

    var body: some View {
        HStack(spacing: 10) {
            ForEach(1...5, id: \.self) { n in
                Image(systemName: n <= stars ? "star.fill" : "star")
                    .font(.title)
                    .foregroundStyle(n <= stars ? Color.yellow : .secondary)
                    .scaleEffect(n == stars ? 1.15 : 1)
                    .onTapGesture { stars = n }
            }
        }
        .animation(.spring(duration: 0.25), value: stars)
    }
}

/// Sheet presented when rating a counterparty. Handles the network call.
struct RateSheet: View {
    let jobId: String
    let rateeUserId: String
    let rateeLabel: String            // e.g. "the job poster" / "this responder"
    var onDone: (UserRating) -> Void = { _ in }

    @State private var stars = 5
    @State private var sending = false
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            GlassScreen {
                VStack(spacing: 28) {
                    VStack(spacing: 6) {
                        Text("Rate \(rateeLabel)")
                            .font(.title3).bold()
                        Text("How was your experience?")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 30)

                    StarPicker(stars: $stars)
                        .padding(.vertical, 8)

                    if let err = error {
                        Text(err)
                            .font(.caption)
                            .foregroundStyle(.red)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }

                    Button(action: submit) {
                        if sending { ProgressView() } else { Text("Submit rating") }
                    }
                    .buttonStyle(GlassButtonStyle())
                    .disabled(sending)
                    .padding(.horizontal, 24)

                    Spacer()
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }

    private func submit() {
        sending = true; error = nil
        Task {
            do {
                let fresh = try await APIClient.shared.rate(
                    jobId: jobId, rateeUserId: rateeUserId, stars: stars)
                await MainActor.run {
                    onDone(fresh)
                    dismiss()
                }
            } catch {
                await MainActor.run {
                    self.error = error.localizedDescription
                    sending = false
                }
            }
        }
    }
}
