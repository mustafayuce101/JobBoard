namespace JobsMarketplace.Models;

/// <summary>
/// A single chat message inside a job's conversation thread.
/// Plain YesSql document — no ContentPart, no versioning, no admin UI.
/// The job defines the chat room; owner and responders share one thread.
/// Demo scope: text only, no read receipts, no editing, no deletion.
/// </summary>
public class JobMessage
{
    /// <summary>YesSql document PK. Monotonic — the client uses this as a poll cursor.</summary>
    public long Id { get; set; }

    public string JobContentItemId { get; set; }
    public string SenderId { get; set; }
    public string Text { get; set; }
    public DateTime SentUtc { get; set; }
}
