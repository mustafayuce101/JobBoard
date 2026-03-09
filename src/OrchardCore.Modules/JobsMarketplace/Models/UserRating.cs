namespace JobsMarketplace.Models;

/// <summary>
/// A single star rating from one user to another, scoped to a job.
/// Stored as a plain YesSql document — no admin UI, no versioning needed.
/// One rater can leave at most one rating per (ratee, job); re-rating overwrites.
/// </summary>
public class UserRating
{
    /// <summary>YesSql document PK.</summary>
    public long Id { get; set; }

    public string RaterUserId { get; set; }
    public string RateeUserId { get; set; }
    public string JobContentItemId { get; set; }

    /// <summary>1..5 inclusive.</summary>
    public int Stars { get; set; }

    public DateTime CreatedUtc { get; set; }
}
