using System.Security.Claims;
using JobsMarketplace.Indexes;
using JobsMarketplace.Models;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using OrchardCore.ContentManagement;
using OrchardCore.FileStorage;
using OrchardCore.Media;
using YesSql;
using YesSql.Services;
using ISession = YesSql.ISession;

namespace JobsMarketplace.Controllers;

/// <summary>
/// REST API consumed by the iOS app.
/// Public reads, authenticated writes. Uses the "Api" scheme so OpenID bearer
/// tokens from /connect/token are honoured.
/// </summary>
[Route("api/jobs")]
[ApiController]
[Authorize(AuthenticationSchemes = "Api"), IgnoreAntiforgeryToken, AllowAnonymous]
public sealed class JobsApiController : ControllerBase
{
    private const int MaxImagesPerJob = 5;
    private const int DefaultPageSize = 20;
    private const int MaxPageSize = 100;
    private const double EarthRadiusMeters = 6_371_000;

    private readonly IAuthorizationService _authorizationService;
    private readonly IContentManager _contentManager;
    private readonly ISession _session;
    private readonly IMediaFileStore _mediaFileStore;

    public JobsApiController(
        IAuthorizationService authorizationService,
        IContentManager contentManager,
        ISession session,
        IMediaFileStore mediaFileStore)
    {
        _authorizationService = authorizationService;
        _contentManager = contentManager;
        _session = session;
        _mediaFileStore = mediaFileStore;
    }

    // ------------------------------------------------------------------------
    // GET /api/jobs?lat=..&lng=..&page=1&pageSize=20
    // Nearby feed. Each job has its own radius; we only return jobs whose
    // radius covers the user's location.
    // ------------------------------------------------------------------------
    [HttpGet]
    public async Task<ActionResult<PagedResult<JobDto>>> List(
        [FromQuery] double? lat,
        [FromQuery] double? lng,
        [FromQuery] int page = 1,
        [FromQuery] int pageSize = DefaultPageSize)
    {
        page = Math.Max(1, page);
        pageSize = Math.Clamp(pageSize, 1, MaxPageSize);

        var query = _session.Query<ContentItem, JobPostIndex>()
            .Where(i => i.Published && i.Latest);

        // Narrow with a cheap bounding-box first if we have a caller location.
        // The exact per-job radius check happens in-memory after fetch.
        if (lat.HasValue && lng.HasValue)
        {
            // Use a generous box (~50 km) to limit scan; per-job radius is
            // enforced below so this is only an optimisation.
            const double boxDegrees = 0.5; // ~55 km
            var minLat = lat.Value - boxDegrees;
            var maxLat = lat.Value + boxDegrees;
            var minLng = lng.Value - boxDegrees;
            var maxLng = lng.Value + boxDegrees;
            query = query.Where(i =>
                i.Latitude >= minLat && i.Latitude <= maxLat &&
                i.Longitude >= minLng && i.Longitude <= maxLng);
        }

        var items = await query
            .OrderByDescending(i => i.CreatedUtc)
            .ListAsync();

        var dtos = new List<JobDto>();
        foreach (var item in items)
        {
            var dto = MapJob(item);
            if (lat.HasValue && lng.HasValue)
            {
                var dist = Haversine(lat.Value, lng.Value, dto.Latitude, dto.Longitude);
                if (dist > dto.RadiusMeters)
                {
                    continue; // outside this job's coverage → hide
                }
                dto.DistanceMeters = dist;
            }
            dtos.Add(dto);
        }

        if (lat.HasValue && lng.HasValue)
        {
            dtos.Sort((a, b) => Nullable.Compare(a.DistanceMeters, b.DistanceMeters));
        }

        var total = dtos.Count;
        var paged = dtos.Skip((page - 1) * pageSize).Take(pageSize).ToList();

        await AttachOwnerRatingsAsync(paged);

        return Ok(new PagedResult<JobDto>
        {
            Items = paged,
            Page = page,
            PageSize = pageSize,
            TotalCount = total,
            HasMore = page * pageSize < total,
        });
    }

    // ------------------------------------------------------------------------
    // GET /api/jobs/{id}
    // ------------------------------------------------------------------------
    [HttpGet("{id}")]
    public async Task<ActionResult<JobDto>> Get(string id)
    {
        var item = await _contentManager.GetAsync(id);
        if (item == null || item.As<JobPostPart>() == null)
        {
            return NotFound();
        }
        var dto = MapJob(item);
        await AttachOwnerRatingsAsync([dto]);
        return Ok(dto);
    }

    // ------------------------------------------------------------------------
    // GET /api/jobs/mine
    // ------------------------------------------------------------------------
    [HttpGet("mine")]
    public async Task<ActionResult<PagedResult<JobDto>>> Mine(
        [FromQuery] int page = 1,
        [FromQuery] int pageSize = DefaultPageSize)
    {
        if (User?.Identity?.IsAuthenticated != true)
        {
            return this.ChallengeOrForbid("Api");
        }

        page = Math.Max(1, page);
        pageSize = Math.Clamp(pageSize, 1, MaxPageSize);

        var ownerId = User.FindFirstValue(ClaimTypes.NameIdentifier) ?? User.Identity.Name;

        var query = _session.Query<ContentItem, JobPostIndex>()
            .Where(i => i.OwnerId == ownerId && i.Latest);

        var total = await query.CountAsync();
        var items = await query
            .OrderByDescending(i => i.CreatedUtc)
            .Skip((page - 1) * pageSize)
            .Take(pageSize)
            .ListAsync();

        var dtos = items.Select(MapJob).ToList();
        await AttachOwnerRatingsAsync(dtos);

        return Ok(new PagedResult<JobDto>
        {
            Items = dtos,
            Page = page,
            PageSize = pageSize,
            TotalCount = total,
            HasMore = page * pageSize < total,
        });
    }

    // ------------------------------------------------------------------------
    // POST /api/jobs   (authenticated)
    // ------------------------------------------------------------------------
    [HttpPost]
    public async Task<ActionResult<JobDto>> Create([FromBody] CreateJobRequest request)
    {
        if (!await _authorizationService.AuthorizeAsync(User, Permissions.CreateJobPost))
        {
            return this.ChallengeOrForbid("Api");
        }

        if (string.IsNullOrWhiteSpace(request.Title))
        {
            return BadRequest(new { error = "title is required" });
        }
        if (request.ImageKeys.Count > MaxImagesPerJob)
        {
            return BadRequest(new { error = $"max {MaxImagesPerJob} images" });
        }

        var item = await _contentManager.NewAsync("JobPost");
        item.Owner = User.FindFirstValue(ClaimTypes.NameIdentifier) ?? User.Identity?.Name;
        item.DisplayText = request.Title;

        item.Alter<JobPostPart>(part =>
        {
            part.Description = request.Description;
            part.Category = request.Category;
            part.PriceAmount = request.PriceAmount;
            part.PriceCurrency = request.PriceCurrency;
            part.Latitude = request.Latitude;
            part.Longitude = request.Longitude;
            part.RadiusMeters = request.RadiusMeters;
            part.ImageKeys = request.ImageKeys ?? [];
        });

        await _contentManager.CreateAsync(item, VersionOptions.Published);

        return CreatedAtAction(nameof(Get), new { id = item.ContentItemId }, MapJob(item));
    }

    // ------------------------------------------------------------------------
    // POST /api/jobs/{id}/responses   (authenticated)
    // ------------------------------------------------------------------------
    [HttpPost("{id}/responses")]
    public async Task<ActionResult<JobResponseDto>> Respond(string id, [FromBody] CreateResponseRequest request)
    {
        if (!await _authorizationService.AuthorizeAsync(User, Permissions.RespondToJobPost))
        {
            return this.ChallengeOrForbid("Api");
        }

        var job = await _contentManager.GetAsync(id);
        if (job == null || job.As<JobPostPart>() == null)
        {
            return NotFound();
        }
        if (string.IsNullOrWhiteSpace(request.Message))
        {
            return BadRequest(new { error = "message is required" });
        }

        var response = await _contentManager.NewAsync("JobResponse");
        response.Owner = User.FindFirstValue(ClaimTypes.NameIdentifier) ?? User.Identity?.Name;
        response.DisplayText = $"Response to {job.DisplayText}";

        response.Alter<JobResponsePart>(part =>
        {
            part.JobContentItemId = job.ContentItemId;
            part.Message = request.Message;
            part.OfferedPrice = request.OfferedPrice;
        });

        await _contentManager.CreateAsync(response, VersionOptions.Published);

        return Ok(new JobResponseDto
        {
            Id = response.ContentItemId,
            JobId = job.ContentItemId,
            Message = request.Message,
            OfferedPrice = request.OfferedPrice,
            ResponderId = response.Owner,
            CreatedUtc = response.CreatedUtc,
        });
    }

    // ------------------------------------------------------------------------
    // GET /api/jobs/{id}/responses   (job owner only)
    // ------------------------------------------------------------------------
    [HttpGet("{id}/responses")]
    public async Task<ActionResult<IReadOnlyList<JobResponseDto>>> ListResponses(string id)
    {
        if (User?.Identity?.IsAuthenticated != true)
        {
            return this.ChallengeOrForbid("Api");
        }

        var job = await _contentManager.GetAsync(id);
        if (job == null || job.As<JobPostPart>() == null)
        {
            return NotFound();
        }

        var callerId = User.FindFirstValue(ClaimTypes.NameIdentifier) ?? User.Identity.Name;
        if (!string.Equals(job.Owner, callerId, StringComparison.Ordinal))
        {
            return Forbid("Api");
        }

        var responses = await _session.Query<ContentItem, JobResponseIndex>()
            .Where(i => i.JobContentItemId == id && i.Published && i.Latest)
            .OrderByDescending(i => i.CreatedUtc)
            .ListAsync();

        var result = responses.Select(r =>
        {
            var part = r.As<JobResponsePart>();
            return new JobResponseDto
            {
                Id = r.ContentItemId,
                JobId = part.JobContentItemId,
                Message = part.Message,
                OfferedPrice = part.OfferedPrice,
                ResponderId = r.Owner,
                CreatedUtc = r.CreatedUtc,
            };
        }).ToList();

        var ratings = await LoadRatingSummariesAsync(result.Select(r => r.ResponderId));
        foreach (var r in result)
        {
            if (r.ResponderId != null && ratings.TryGetValue(r.ResponderId, out var summary))
            {
                r.ResponderRating = summary;
            }
        }

        return Ok(result);
    }

    // ------------------------------------------------------------------------
    // POST /api/jobs/{id}/rate   (authenticated)
    // Rate the counterparty on a job. Poster rates a responder; responder
    // rates the poster. One rating per (rater, ratee, job) — re-posting
    // overwrites the previous star count.
    // ------------------------------------------------------------------------
    [HttpPost("{id}/rate")]
    public async Task<ActionResult<UserRatingSummaryDto>> Rate(string id, [FromBody] RateUserRequest request)
    {
        if (User?.Identity?.IsAuthenticated != true)
        {
            return this.ChallengeOrForbid("Api");
        }
        if (request.Stars is < 1 or > 5)
        {
            return BadRequest(new { error = "stars must be 1..5" });
        }
        if (string.IsNullOrWhiteSpace(request.RateeUserId))
        {
            return BadRequest(new { error = "rateeUserId is required" });
        }

        var raterId = User.FindFirstValue(ClaimTypes.NameIdentifier) ?? User.Identity.Name;
        if (string.Equals(raterId, request.RateeUserId, StringComparison.Ordinal))
        {
            return BadRequest(new { error = "cannot rate yourself" });
        }

        var job = await _contentManager.GetAsync(id);
        if (job == null || job.As<JobPostPart>() == null)
        {
            return NotFound();
        }

        // Authorise: rater must be either the job owner, or someone who
        // responded to this job. The ratee must be on the opposite side.
        var jobOwnerId = job.Owner;
        var responderIds = (await _session.QueryIndex<JobResponseIndex>()
                .Where(i => i.JobContentItemId == id && i.Latest)
                .ListAsync())
            .Select(i => i.ResponderId)
            .ToHashSet(StringComparer.Ordinal);

        var raterIsOwner = string.Equals(raterId, jobOwnerId, StringComparison.Ordinal);
        var raterIsResponder = responderIds.Contains(raterId);

        if (raterIsOwner)
        {
            // Owner may rate any responder on their job.
            if (!responderIds.Contains(request.RateeUserId))
            {
                return BadRequest(new { error = "ratee did not respond to this job" });
            }
        }
        else if (raterIsResponder)
        {
            // Responder may only rate the job owner.
            if (!string.Equals(request.RateeUserId, jobOwnerId, StringComparison.Ordinal))
            {
                return BadRequest(new { error = "responders may only rate the job owner" });
            }
        }
        else
        {
            return Forbid("Api");
        }

        // Upsert.
        var existing = await _session.Query<UserRating, UserRatingIndex>()
            .Where(i => i.RaterUserId == raterId
                     && i.RateeUserId == request.RateeUserId
                     && i.JobContentItemId == id)
            .FirstOrDefaultAsync();

        if (existing != null)
        {
            existing.Stars = request.Stars;
            existing.CreatedUtc = DateTime.UtcNow;
            await _session.SaveAsync(existing);
        }
        else
        {
            await _session.SaveAsync(new UserRating
            {
                RaterUserId = raterId,
                RateeUserId = request.RateeUserId,
                JobContentItemId = id,
                Stars = request.Stars,
                CreatedUtc = DateTime.UtcNow,
            });
        }

        await _session.SaveChangesAsync();

        // Return the ratee's fresh aggregate so the client can update UI in place.
        var summaries = await LoadRatingSummariesAsync([request.RateeUserId]);
        return Ok(summaries.GetValueOrDefault(request.RateeUserId)
                  ?? new UserRatingSummaryDto { Average = request.Stars, Count = 1 });
    }

    // ------------------------------------------------------------------------
    // GET /api/jobs/{id}/messages?since={lastId}
    // Chat thread for a job. Caller must be the job owner OR someone who
    // responded — same participant gate as /rate. Returns messages with
    // Id > since, ordered oldest→newest. Client polls this every few seconds.
    // ------------------------------------------------------------------------
    [HttpGet("{id}/messages")]
    public async Task<ActionResult<IReadOnlyList<JobMessageDto>>> ListMessages(
        string id, [FromQuery] long since = 0)
    {
        if (User?.Identity?.IsAuthenticated != true)
        {
            return this.ChallengeOrForbid("Api");
        }

        var callerId = User.FindFirstValue(ClaimTypes.NameIdentifier) ?? User.Identity.Name;
        if (!await IsChatParticipantAsync(id, callerId))
        {
            return Forbid("Api");
        }

        // One index scan per poll. Filter on Id in memory: YesSql's DocumentId
        // (the FK to Document.Id) isn't exposed as an index column, but threads
        // are tiny at demo scale so fetching the whole conversation is cheap.
        var messages = await _session.Query<JobMessage, JobMessageIndex>()
            .Where(i => i.JobContentItemId == id)
            .OrderBy(i => i.SentUtc)
            .ListAsync();

        var result = messages
            .Where(m => m.Id > since)
            .Select(m => new JobMessageDto
            {
                Id = m.Id,
                JobId = m.JobContentItemId,
                SenderId = m.SenderId,
                Text = m.Text,
                SentUtc = m.SentUtc,
                IsMine = string.Equals(m.SenderId, callerId, StringComparison.Ordinal),
            })
            .ToList();

        return Ok(result);
    }

    // ------------------------------------------------------------------------
    // POST /api/jobs/{id}/messages
    // ------------------------------------------------------------------------
    [HttpPost("{id}/messages")]
    public async Task<ActionResult<JobMessageDto>> SendMessage(
        string id, [FromBody] SendMessageRequest request)
    {
        if (User?.Identity?.IsAuthenticated != true)
        {
            return this.ChallengeOrForbid("Api");
        }
        if (string.IsNullOrWhiteSpace(request.Text))
        {
            return BadRequest(new { error = "text is required" });
        }
        if (request.Text.Length > 2000)
        {
            return BadRequest(new { error = "text too long (max 2000)" });
        }

        var callerId = User.FindFirstValue(ClaimTypes.NameIdentifier) ?? User.Identity.Name;
        if (!await IsChatParticipantAsync(id, callerId))
        {
            return Forbid("Api");
        }

        var msg = new JobMessage
        {
            JobContentItemId = id,
            SenderId = callerId,
            Text = request.Text.Trim(),
            SentUtc = DateTime.UtcNow,
        };
        await _session.SaveAsync(msg);
        await _session.SaveChangesAsync(); // flush so msg.Id is assigned

        return Ok(new JobMessageDto
        {
            Id = msg.Id,
            JobId = msg.JobContentItemId,
            SenderId = msg.SenderId,
            Text = msg.Text,
            SentUtc = msg.SentUtc,
            IsMine = true,
        });
    }

    /// <summary>
    /// Chat is open to the job owner and anyone with a published response.
    /// Returns false if the job doesn't exist.
    /// </summary>
    private async Task<bool> IsChatParticipantAsync(string jobId, string callerId)
    {
        var job = await _contentManager.GetAsync(jobId);
        if (job == null || job.As<JobPostPart>() == null)
        {
            return false;
        }
        if (string.Equals(job.Owner, callerId, StringComparison.Ordinal))
        {
            return true;
        }

        var responded = await _session.QueryIndex<JobResponseIndex>()
            .Where(i => i.JobContentItemId == jobId
                     && i.ResponderId == callerId
                     && i.Latest)
            .CountAsync();
        return responded > 0;
    }

    // ------------------------------------------------------------------------
    // POST /api/jobs/media   (multipart/form-data, field name "files", 1..5)
    // Returns storage keys + public URLs. Keys are fed back in POST /api/jobs.
    // Storage goes through IMediaFileStore so enabling the
    // OrchardCore.Media.AmazonS3 feature transparently persists to S3.
    // ------------------------------------------------------------------------
    [HttpPost("media")]
    [RequestSizeLimit(30_000_000)]
    public async Task<ActionResult<IReadOnlyList<UploadedImageDto>>> UploadMedia(
        [FromForm] IFormFileCollection files)
    {
        if (!await _authorizationService.AuthorizeAsync(User, Permissions.CreateJobPost))
        {
            return this.ChallengeOrForbid("Api");
        }
        if (files == null || files.Count == 0)
        {
            return BadRequest(new { error = "no files" });
        }
        if (files.Count > MaxImagesPerJob)
        {
            return BadRequest(new { error = $"max {MaxImagesPerJob} files" });
        }

        var allowed = new[] { ".jpg", ".jpeg", ".png", ".webp", ".heic" };
        var results = new List<UploadedImageDto>(files.Count);

        foreach (var file in files)
        {
            var ext = Path.GetExtension(file.FileName).ToLowerInvariant();
            if (string.IsNullOrEmpty(ext) || !allowed.Contains(ext))
            {
                return BadRequest(new { error = $"unsupported extension: {ext}" });
            }

            // Deterministic, collision-free key. Stored under jobs/{yyyy}/{MM}/.
            var key = _mediaFileStore.Combine(
                "jobs",
                DateTime.UtcNow.ToString("yyyy"),
                DateTime.UtcNow.ToString("MM"),
                $"{Guid.NewGuid():N}{ext}");

            await using var stream = file.OpenReadStream();
            var storedKey = await _mediaFileStore.CreateFileFromStreamAsync(key, stream, overwrite: false);

            results.Add(new UploadedImageDto
            {
                Key = storedKey,
                Url = Absolutize(_mediaFileStore.MapPathToPublicUrl(storedKey)),
            });
        }

        return Ok(results);
    }

    // ------------------------------------------------------------------------
    // Mapping / helpers
    // ------------------------------------------------------------------------

    private JobDto MapJob(ContentItem item)
    {
        var part = item.As<JobPostPart>();
        var keys = part.ImageKeys ?? [];
        return new JobDto
        {
            Id = item.ContentItemId,
            Title = item.DisplayText,
            Description = part.Description,
            Category = part.Category,
            PriceAmount = part.PriceAmount,
            PriceCurrency = part.PriceCurrency,
            Latitude = part.Latitude,
            Longitude = part.Longitude,
            RadiusMeters = part.RadiusMeters,
            ImageKeys = keys,
            ImageUrls = keys.Select(k => Absolutize(_mediaFileStore.MapPathToPublicUrl(k))).ToList(),
            OwnerId = item.Owner,
            CreatedUtc = item.CreatedUtc,
        };
    }

    private string Absolutize(string url)
    {
        if (string.IsNullOrEmpty(url) || url.StartsWith("http", StringComparison.OrdinalIgnoreCase))
        {
            return url;
        }
        return $"{Request.Scheme}://{Request.Host}{Request.PathBase}{url}";
    }

    private static double Haversine(double lat1, double lon1, double lat2, double lon2)
    {
        var dLat = ToRad(lat2 - lat1);
        var dLon = ToRad(lon2 - lon1);
        var a = Math.Sin(dLat / 2) * Math.Sin(dLat / 2) +
                Math.Cos(ToRad(lat1)) * Math.Cos(ToRad(lat2)) *
                Math.Sin(dLon / 2) * Math.Sin(dLon / 2);
        var c = 2 * Math.Atan2(Math.Sqrt(a), Math.Sqrt(1 - a));
        return EarthRadiusMeters * c;
    }

    private static double ToRad(double deg) => deg * Math.PI / 180.0;

    private async Task AttachOwnerRatingsAsync(IList<JobDto> jobs)
    {
        var ratings = await LoadRatingSummariesAsync(jobs.Select(j => j.OwnerId));
        foreach (var j in jobs)
        {
            if (j.OwnerId != null && ratings.TryGetValue(j.OwnerId, out var summary))
            {
                j.OwnerRating = summary;
            }
        }
    }

    /// <summary>
    /// Batch-load aggregate {avg, count} for a set of ratee user IDs.
    /// One index query regardless of how many users are being looked up.
    /// </summary>
    private async Task<Dictionary<string, UserRatingSummaryDto>> LoadRatingSummariesAsync(IEnumerable<string> userIds)
    {
        var ids = userIds.Where(id => !string.IsNullOrEmpty(id)).Distinct().ToArray();
        if (ids.Length == 0)
        {
            return [];
        }

        var rows = await _session.QueryIndex<UserRatingIndex>()
            .Where(i => i.RateeUserId.IsIn(ids))
            .ListAsync();

        return rows
            .GroupBy(r => r.RateeUserId)
            .ToDictionary(
                g => g.Key,
                g => new UserRatingSummaryDto
                {
                    Average = Math.Round(g.Average(x => (double)x.Stars), 2),
                    Count = g.Count(),
                });
    }
}
