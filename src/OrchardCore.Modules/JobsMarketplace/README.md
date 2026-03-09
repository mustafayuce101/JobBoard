# Jobs Marketplace

A location-aware gig marketplace. Think TaskRabbit for your neighbourhood: post a
job with a price and a radius, nearby workers see it on a map, respond, chat,
rate each other, done.

Two codebases:

| Piece    | Tech                            | Where                              |
| -------- | ------------------------------- | ---------------------------------- |
| Backend  | OrchardCore module (.NET 10)    | `src/OrchardCore.Modules/JobsMarketplace/` |
| Client   | SwiftUI (iOS 17+)               | `ios/JobsMarketplace/`             |

The backend is a single Orchard module that runs inside the stock OrchardCore
CMS host — you get the admin dashboard, user management, OpenID auth, and media
storage for free. The iOS app talks to it over a flat JSON REST API.

---

## Contents

- [Features](#features)
- [Architecture](#architecture)
- [Install & run](#install--run)
- [REST API](#rest-api)
- [File structure](#file-structure)
- [AWS integration](#aws-integration)
- [Data model](#data-model)
- [Development notes](#development-notes)

---

## Features

| Feature | Backend | iOS |
| --- | --- | --- |
| **Geo-located job posts** — each job has lat/lng + a visibility radius; only users inside that radius see it. Haversine distance + bounding-box prefilter. | `JobsApiController.List` | `FeedView`, `MapView` |
| **Photo uploads** — up to 5 images per job. Goes through `IMediaFileStore` so local disk and S3 are swappable without code changes. | `JobsApiController.UploadMedia` | `CreateJobView` + `PhotoGallery` |
| **Responses / offers** — anyone can respond to a job with a message and an optional counter-price. Job owner sees all responses. | `JobsApiController.Respond`, `.ListResponses` | `RespondView`, `MyJobsView` |
| **Star ratings** — 1–5 stars, scoped per job. Owner rates responder, responder rates owner. Upsert semantics. Aggregated `{avg, count}` shown everywhere a user appears. | `JobsApiController.Rate` + `UserRatingIndex` | `StarBadge`, `StarPicker`, `RateSheet` |
| **In-app chat** — demo-grade HTTP-polling chat per job. Owner + responders share one thread. 3-second poll, cursor-based deltas, no WebSockets. | `JobsApiController.ListMessages`, `.SendMessage` | `ChatView` |
| **OAuth bearer auth** — OpenIddict password flow. The iOS app exchanges username/password for a bearer token at `/connect/token`. | OrchardCore.OpenId (stock) | `APIClient.login`, `Keychain` |
| **AWS S3 admin UI** — CMS form to enter S3 credentials. Writes tenant config, enables the S3 feature, hot-reloads the shell. Zero changes to the stock S3 module. | `AwsAdminController` | — |
| **Admin content editing** — job posts are proper OrchardCore content items, so admins can edit/moderate them from the standard dashboard. | `JobPostPartDisplayDriver` + `JobPostPart.Edit.cshtml` | — |

---

## Architecture

```
┌────────────────────────────────────────────────────────────────────────────┐
│  iOS App (SwiftUI)                                                         │
│  ┌────────────┐  ┌──────────────┐  ┌────────────┐  ┌────────────────────┐  │
│  │  FeedView  │  │  MapView     │  │ CreateJob  │  │ MyJobs → Chat/Rate │  │
│  └─────┬──────┘  └──────┬───────┘  └─────┬──────┘  └─────────┬──────────┘  │
│        └────────────────┴────────────────┴──────────────────┘              │
│                                 │                                          │
│                          ┌──────▼──────┐                                   │
│                          │  APIClient  │  actor · Bearer token · JSON     │
│                          └──────┬──────┘                                   │
└─────────────────────────────────┼──────────────────────────────────────────┘
                                  │ HTTPS
┌─────────────────────────────────▼──────────────────────────────────────────┐
│  OrchardCore host (ASP.NET Core · Kestrel)                                 │
│  ┌──────────────────────────────────────────────────────────────────────┐  │
│  │  JobsMarketplace module                                              │  │
│  │  ┌──────────────────┐  ┌─────────────────────┐  ┌─────────────────┐  │  │
│  │  │ JobsApiController│  │  AwsAdminController │  │  Migrations     │  │  │
│  │  │  /api/jobs/*     │  │  /Admin/.../Aws/*   │  │  (schema 1→2→3) │  │  │
│  │  └────────┬─────────┘  └─────────────────────┘  └─────────────────┘  │  │
│  │           │                                                          │  │
│  │   ┌───────▼───────────────────────────┐                              │  │
│  │   │  YesSql (document store)          │                              │  │
│  │   │  Documents: JobPost, JobResponse, │──┐                           │  │
│  │   │             UserRating, JobMessage│  │                           │  │
│  │   │  Indexes:   JobPostIndex,         │  │                           │  │
│  │   │             JobResponseIndex,     │  │                           │  │
│  │   │             UserRatingIndex,      │  │                           │  │
│  │   │             JobMessageIndex       │  │                           │  │
│  │   └───────────────────────────────────┘  │                           │  │
│  └──────────────────────────────────────────┼───────────────────────────┘  │
│                                             │                              │
│  ┌──────────────────────┐   ┌───────────────▼────────┐                     │
│  │  IMediaFileStore     │   │  SQLite / Postgres /   │                     │
│  │  local ⇄ S3          │   │  MySQL  (RDS)          │                     │
│  └──────────────────────┘   └────────────────────────┘                     │
└────────────────────────────────────────────────────────────────────────────┘
```

### Why OrchardCore?

It gives us, out of the box, everything that isn't the actual marketplace logic:

- **Users + roles** → `OrchardCore.Users`, `OrchardCore.Roles`
- **OAuth2 server** → `OrchardCore.OpenId` (OpenIddict under the hood)
- **Admin dashboard** → `TheAdmin` theme
- **Media pipeline** → `OrchardCore.Media` with pluggable backends (local, S3, Azure)
- **Multi-tenancy** → baked in; each tenant is an isolated shell
- **Document DB over SQL** → YesSql (content items are JSON blobs, indexes are materialised tables)

The marketplace module is ~1,200 LOC of C# sitting on top.

### Why HTTP polling for chat (not SignalR)?

Demo scope. WebSocket lifecycle (bg/fg transitions, reconnect backoff, dupe
suppression) is ~80% of the bugs in a real chat feature. A 3-second poll loop
inside a SwiftUI `.task` auto-cancels when the sheet dismisses — zero lifecycle
to get wrong. Upgrade to SignalR when sub-second latency actually matters.

---

## Install & run

### Prerequisites

| Tool | Version | Notes |
| --- | --- | --- |
| .NET SDK | 10.0+ | `dotnet --version` |
| Xcode | 26+ | iOS 17 deployment target |
| macOS | 14+ | For the iOS simulator |

No database server required to start — SQLite is the default.

### 1. Backend

```bash
cd src/OrchardCore.Cms.Web
dotnet build
dotnet run --urls "http://localhost:5050"
```

First launch opens the OrchardCore setup wizard at `http://localhost:5050`:

| Field | Value |
| --- | --- |
| Site name | anything |
| **Recipe** | **Jobs Marketplace** ← pick this one |
| Database | SQLite (default) |
| Admin username | `admin` |
| Admin password | `JobsMarket1!` (or anything ≥ 8 chars with upper+digit+symbol) |

The recipe enables the module, registers the `jobs-ios` OAuth client, and seeds
two sample jobs in San Francisco.

After setup the admin dashboard lives at `http://localhost:5050/Admin`.

### 2. iOS

```bash
open ios/JobsMarketplace/JobsMarketplace.xcodeproj
```

1. Pick any iPhone simulator → **Run**
2. Set simulator location to San Francisco:
   **Features → Location → Custom…** → `37.7749, -122.4194`
   (the seeded jobs are there)
3. Sign in with the admin credentials from step 1

The app talks to `http://localhost:5050` (`Core/AppConfig.swift`). To test on a
physical device, change that to your Mac's LAN IP.

### Fresh start

Delete the tenant data and re-run setup:

```bash
rm -rf src/OrchardCore.Cms.Web/App_Data
```

---

## REST API

All routes under `/api/jobs`. Auth scheme is `Bearer` (get a token from
`/connect/token`). Responses are camelCase JSON.

### Auth

```http
POST /connect/token
Content-Type: application/x-www-form-urlencoded

grant_type=password&client_id=jobs-ios&username=admin&password=JobsMarket1!
```
```json
{ "access_token": "CfDJ8...", "token_type": "Bearer", "expires_in": 3600 }
```

### Jobs

| Route | Auth | Description |
| --- | --- | --- |
| `GET  /api/jobs?lat=..&lng=..&page=1` | public | Nearby feed. Each job declares its own radius; you only see jobs whose radius covers your location. Sorted by distance. |
| `GET  /api/jobs/{id}` | public | Single job. |
| `GET  /api/jobs/mine` | bearer | Jobs owned by the caller. |
| `POST /api/jobs` | bearer | Create a job. Body: `CreateJobRequest`. |
| `POST /api/jobs/media` | bearer | Multipart upload (field `files`, 1–5 images). Returns storage keys → feed them into `POST /api/jobs`. |

### Responses

| Route | Auth | Description |
| --- | --- | --- |
| `POST /api/jobs/{id}/responses` | bearer | Respond to a job. Body: `{ message, offeredPrice? }`. |
| `GET  /api/jobs/{id}/responses` | bearer · **owner only** | List responses to your job. Each responder carries a `responderRating: {average, count}`. |

### Ratings

| Route | Auth | Description |
| --- | --- | --- |
| `POST /api/jobs/{id}/rate` | bearer | Body: `{ rateeUserId, stars: 1..5 }`. Owner may rate any responder; responder may only rate the owner. Upsert — re-rating overwrites. Returns the ratee's fresh aggregate. |

### Chat

| Route | Auth | Description |
| --- | --- | --- |
| `GET  /api/jobs/{id}/messages?since={id}` | bearer · **participant only** | Messages with `id > since`, oldest first. Poll this. |
| `POST /api/jobs/{id}/messages` | bearer · **participant only** | Body: `{ text }`. Max 2000 chars. Returns the created message — its `id` becomes your next cursor. |

Participant = job owner OR someone with a published response to that job.

#### Example: job DTO

```json
{
  "id": "4td7r9eeqsph0080fmtdbh78wh",
  "title": "Help moving a sofa",
  "description": "Need two people for ~1 hour...",
  "category": "moving",
  "priceAmount": 40.00,
  "priceCurrency": "USD",
  "latitude": 37.7749,
  "longitude": -122.4194,
  "radiusMeters": 8000,
  "imageKeys": ["jobs/2026/03/abc.jpg"],
  "imageUrls": ["http://localhost:5050/media/jobs/2026/03/abc.jpg"],
  "ownerId": "48pvr4xqd7s385jzd5bjt0ap4p",
  "createdUtc": "2026-03-05T10:00:00Z",
  "distanceMeters": 547.3,
  "ownerRating": { "average": 4.5, "count": 12 }
}
```

---

## File structure

### Backend — `src/OrchardCore.Modules/JobsMarketplace/`

```
JobsMarketplace/
├── Manifest.cs                    Feature id, dependencies
├── Startup.cs                     DI registrations (parts, indexes, menu)
├── Migrations.cs                  Schema versions 1→2→3
├── Permissions.cs                 CreateJobPost, RespondToJobPost, ManageAwsSettings
├── AdminMenu.cs                   "Configuration → AWS (S3 + RDS)" nav entry
│
├── Models/
│   ├── JobPostPart.cs             ContentPart: desc, price, lat/lng, radius, image keys
│   ├── JobResponsePart.cs         ContentPart: message, offered price, job ref
│   ├── UserRating.cs              Plain YesSql doc: rater, ratee, job, stars
│   └── JobMessage.cs              Plain YesSql doc: job, sender, text, timestamp
│
├── Indexes/                       YesSql MapIndexes — one SQL table each
│   ├── JobPostIndex.cs            lat/lng/radius for bounding-box queries
│   ├── JobResponseIndex.cs        job id + responder for "who replied?"
│   ├── UserRatingIndex.cs         ratee for aggregate scoring
│   └── JobMessageIndex.cs         job id for thread fetches
│
├── Controllers/
│   ├── JobsApiController.cs       The REST API (all of it, ~670 LOC)
│   ├── AwsAdminController.cs      S3 config form + shell reload
│   └── ApiModels.cs               Wire DTOs — the iOS contract
│
├── Drivers/
│   └── JobPostPartDisplayDriver.cs   Admin UI for editing job posts
│
├── ViewModels/
│   ├── JobPostPartViewModel.cs
│   └── AwsSettingsViewModel.cs
│
├── Views/
│   ├── JobPostPart.Edit.cshtml    Admin form for job fields
│   └── AwsAdmin/Index.cshtml      S3/RDS settings page
│
└── Recipes/
    └── jobsmarketplace.recipe.json   Setup recipe: features + OAuth client + seed data
```

### iOS — `ios/JobsMarketplace/JobsMarketplace/`

```
JobsMarketplace/
├── JobsMarketplaceApp.swift       @main · TabView root
│
├── Core/
│   ├── AppConfig.swift            baseURL, OAuth client id
│   ├── Keychain.swift             Token storage
│   ├── SessionStore.swift         @Observable auth state
│   └── LocationService.swift      CLLocationManager wrapper
│
├── Networking/
│   ├── APIClient.swift            Actor-isolated HTTP client — all endpoints
│   └── DTOs.swift                 Decodable mirrors of the backend DTOs
│
├── Features/
│   ├── FeedView.swift             Nearby jobs list
│   ├── MapView.swift              Same jobs on MapKit
│   ├── JobDetailView.swift        Single job + respond button
│   ├── CreateJobView.swift        Post a job + pick photos
│   ├── RespondView.swift          Send a response / counter-offer
│   ├── MyJobsView.swift           Your posts → responses → Rate / Chat
│   ├── ChatView.swift             Polling chat sheet
│   ├── LoginView.swift            Username/password → token
│   └── ProfileView.swift          Sign out
│
└── Components/
    ├── Glass.swift                Design system: GlassCard, GlassScreen, Chip, button style
    ├── PhotoGallery.swift         Horizontal scroll of AsyncImages
    └── RatingView.swift           StarBadge, StarPicker, RateSheet
```

---

## AWS integration

### S3 (runtime-swappable)

Open the admin at `http://localhost:5050/Admin/JobsMarketplace/Aws/Index`.
Enter bucket, region, optional access/secret keys (leave blank to use the host's
IAM role). On save the controller:

1. Writes `OrchardCore_Media_AmazonS3:*` keys to `App_Data/Sites/Default/appsettings.json`
2. Enables `OrchardCore.Media.AmazonS3` with `force: true` (pulls in `Media.Cache`)
3. Calls `IShellHost.ReloadShellContextAsync` — **Reload**, not Release.
   Release reuses the cached `ShellSettings` → stale `IShellConfiguration` →
   the S3 module's validation gate silently falls back to local disk.

After reload `IMediaFileStore` resolves to `AwsFileStore` and every photo upload
goes to your bucket. Zero changes to the stock S3 module — pure config layering.

### RDS (setup-time only)

OrchardCore pins the database provider at tenant setup — it cannot be
hot-swapped. The AWS admin page surfaces the current provider and hands you
ready-to-paste connection-string templates for RDS PostgreSQL and MySQL.

To move: delete `App_Data`, drop the templates into `appsettings.json` under
`OrchardCore → OrchardCore_AutoSetup → Tenants[0]`, restart.

---

## Data model

### Content items (versioned, admin-editable)

| Type | Parts | Notes |
| --- | --- | --- |
| `JobPost` | `TitlePart` + `JobPostPart` | Draftable, versionable, visible in admin content list |
| `JobResponse` | `JobResponsePart` | Listable but not admin-creatable |

### Plain YesSql documents (no versioning, no admin UI)

| Type | Why not a ContentPart? |
| --- | --- |
| `UserRating` | Write-heavy, never edited, no admin UI needed. A ContentPart would triple the storage for zero benefit. |
| `JobMessage` | Same. Chat messages are immutable fire-and-forget. |

Each plain document has a `long Id` PK assigned by YesSql. For `JobMessage` this
doubles as the polling cursor — strictly monotonic, so the client sends
`?since={lastSeenId}` and gets deltas only.

### Migration history

| Version | What |
| --- | --- |
| 1 | `JobPost` + `JobResponse` content types, `JobPostIndex` (geo), `JobResponseIndex` |
| 2 | `UserRatingIndex` |
| 3 | `JobMessageIndex` |

---

## Development notes

### The `--no-build` trap

`dotnet run --no-build` on the web host does **not** re-copy embedded resources
from referenced modules. If you change a `.cshtml` in `JobsMarketplace/` and run
with `--no-build`, OrchardCore's embedded file provider serves the stale view
baked into the old `JobsMarketplace.dll`.

**Always rebuild the web project** after touching anything in the module:

```bash
dotnet build src/OrchardCore.Cms.Web
```

### `EnableFeaturesAsync(string)` silently no-ops

The `params string[]` overload hardcodes `force: false`. If dependencies aren't
met it logs one line and returns without error. Use the `IFeatureInfo` overload
with `force: true` when you want the dependency chain pulled in automatically.

### OrchardCore login form field names

The form prefixes: `LoginForm.UserName`, `LoginForm.Password`,
`LoginForm.RememberMe` — not bare names. Matters for smoke tests.

### Geo queries

YesSql doesn't do spatial indexes. The feed narrows with a cheap lat/lng
bounding box (~50 km) in SQL, then enforces each job's exact `RadiusMeters`
with Haversine in memory. Fine for city-scale; swap in PostGIS for country-scale.
