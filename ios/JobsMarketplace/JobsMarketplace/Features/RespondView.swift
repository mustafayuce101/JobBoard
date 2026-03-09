import SwiftUI

/// Sheet for sending a response to a job owner.
struct RespondView: View {
    let job: Job

    @Environment(\.dismiss) private var dismiss

    @State private var message = ""
    @State private var offerText = ""
    @State private var sending = false
    @State private var error: String?

    private var offeredPrice: Decimal? {
        let trimmed = offerText.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        return Decimal(string: trimmed)
    }

    private var canSend: Bool {
        !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !sending
    }

    var body: some View {
        NavigationStack {
            GlassScreen {
                ScrollView {
                    VStack(spacing: 18) {
                        // Context header
                        GlassCard {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Responding to")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Text(job.title).font(.headline)
                                }
                                Spacer()
                                Text(job.formattedPrice)
                                    .font(.subheadline).bold()
                                    .foregroundStyle(.secondary)
                            }
                            .padding(14)
                        }

                        // Message
                        GlassCard {
                            VStack(alignment: .leading, spacing: 8) {
                                Label("Your message", systemImage: "text.bubble")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                TextField(
                                    "Tell them why you're a good fit…",
                                    text: $message,
                                    axis: .vertical)
                                    .lineLimit(4...8)
                                    .textFieldStyle(.plain)
                            }
                            .padding(14)
                        }

                        // Optional offer
                        GlassCard {
                            VStack(alignment: .leading, spacing: 8) {
                                Label("Your offer (optional)", systemImage: "dollarsign")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                HStack {
                                    Text(job.priceCurrency)
                                        .foregroundStyle(.secondary)
                                    TextField("0.00", text: $offerText)
                                        .keyboardType(.decimalPad)
                                        .textFieldStyle(.plain)
                                }
                            }
                            .padding(14)
                        }

                        if let err = error {
                            Label(err, systemImage: "exclamationmark.triangle")
                                .font(.caption)
                                .foregroundStyle(.red)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        Button(action: send) {
                            if sending { ProgressView().tint(.primary) }
                            else { Label("Send Response", systemImage: "paperplane.fill") }
                        }
                        .buttonStyle(GlassButtonStyle())
                        .disabled(!canSend)
                    }
                    .padding(16)
                }
            }
            .navigationTitle("Respond")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
        }
    }

    private func send() {
        sending = true; error = nil
        Task {
            do {
                let body = CreateResponseRequest(
                    message: message.trimmingCharacters(in: .whitespacesAndNewlines),
                    offeredPrice: offeredPrice)
                _ = try await APIClient.shared.respond(to: job.id, body: body)
                dismiss()
            } catch {
                self.error = error.localizedDescription
            }
            sending = false
        }
    }
}
