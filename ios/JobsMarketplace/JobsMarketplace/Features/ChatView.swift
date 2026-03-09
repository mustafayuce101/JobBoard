import SwiftUI

/// Demo-grade chat sheet for a single job thread.
///
/// Mechanics: 3-second HTTP polling inside `.task`. SwiftUI cancels the task
/// when the sheet dismisses, so there's no manual lifecycle to get wrong.
/// The `since` cursor means each poll only pulls *new* messages — scroll
/// position and typing state survive the tick.
///
/// Deliberately omitted for demo scope: read receipts, typing indicators,
/// push notifications, retry/offline queue, pagination.
struct ChatView: View {
    let jobId: String
    let jobTitle: String

    @State private var messages: [ChatMessage] = []
    @State private var draft = ""
    @State private var sending = false
    @State private var error: String?

    @Environment(\.dismiss) private var dismiss
    @FocusState private var inputFocused: Bool

    private var cursor: Int64 { messages.last?.id ?? 0 }

    var body: some View {
        NavigationStack {
            GlassScreen {
                VStack(spacing: 0) {
                    messageList
                    inputBar
                }
            }
            .navigationTitle(jobTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        // Initial load then poll. `task` auto-cancels on dismiss; Task.sleep
        // throws CancellationError and the loop drops out cleanly.
        .task {
            await poll()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(3))
                await poll()
            }
        }
    }

    // MARK: - Views

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 10) {
                    if messages.isEmpty && error == nil {
                        Text("No messages yet — say hi.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.top, 40)
                    }
                    ForEach(messages) { msg in
                        MessageBubble(message: msg).id(msg.id)
                    }
                    if let err = error {
                        Text(err)
                            .font(.caption)
                            .foregroundStyle(.red)
                            .padding(.horizontal)
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            // Scroll to bottom only when new messages actually arrive;
            // a no-delta poll leaves `cursor` unchanged so this doesn't fire
            // and the user can freely scroll back through history.
            .onChange(of: cursor) {
                withAnimation(.easeOut(duration: 0.2)) {
                    proxy.scrollTo(cursor, anchor: .bottom)
                }
            }
        }
    }

    private var inputBar: some View {
        HStack(spacing: 10) {
            TextField("Message", text: $draft, axis: .vertical)
                .lineLimit(1...4)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(.white.opacity(0.3), lineWidth: 0.5)
                }
                .focused($inputFocused)

            Button(action: send) {
                Image(systemName: sending ? "hourglass" : "arrow.up.circle.fill")
                    .font(.title)
                    .symbolEffect(.pulse, isActive: sending)
            }
            .disabled(sending || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial)
    }

    // MARK: - Networking

    private func poll() async {
        do {
            let fresh = try await APIClient.shared.messages(for: jobId, since: cursor)
            if !fresh.isEmpty {
                messages.append(contentsOf: fresh)
            }
            error = nil
        } catch is CancellationError {
            // sheet dismissed mid-flight — ignore
        } catch {
            // Don't spam the UI on transient blips (radio dead spots etc);
            // only surface an error if we never managed to load anything.
            if messages.isEmpty { self.error = error.localizedDescription }
        }
    }

    private func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        sending = true
        draft = "" // optimistic clear; on failure we restore it
        Task {
            do {
                let sent = try await APIClient.shared.sendMessage(jobId: jobId, text: text)
                await MainActor.run {
                    // Appending locally means the bubble appears instantly
                    // instead of waiting up to 3 s for the next poll. The
                    // poll's `since` cursor is now >= sent.id so no dupe.
                    messages.append(sent)
                    sending = false
                }
            } catch {
                await MainActor.run {
                    self.draft = text
                    self.error = error.localizedDescription
                    self.sending = false
                }
            }
        }
    }
}

// ----------------------------------------------------------------------------
// Bubble
// ----------------------------------------------------------------------------

private struct MessageBubble: View {
    let message: ChatMessage

    var body: some View {
        HStack {
            if message.isMine { Spacer(minLength: 50) }

            VStack(alignment: message.isMine ? .trailing : .leading, spacing: 3) {
                Text(message.text)
                    .font(.body)
                    .foregroundStyle(message.isMine ? Color.white : .primary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(message.isMine
                                  ? AnyShapeStyle(Color.accentColor.gradient)
                                  : AnyShapeStyle(.thinMaterial))
                            .overlay {
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .strokeBorder(.white.opacity(message.isMine ? 0.2 : 0.3), lineWidth: 0.5)
                            }
                    }
                Text(message.sentUtc.formatted(date: .omitted, time: .shortened))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            if !message.isMine { Spacer(minLength: 50) }
        }
    }
}
