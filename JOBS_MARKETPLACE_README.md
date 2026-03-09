# Jobs Marketplace

A full-stack, location-aware gig economy platform — post short-term jobs, find nearby work, chat with hirers, and rate each other after completion. Built on **OrchardCore CMS (.NET 10)** for the backend and **SwiftUI (iOS 17+)** for the mobile client.

<p align="center">
  <img src="screenshot.png" alt="Jobs Marketplace – Post a Job screen" width="320"/>
</p>

---

## Features

- **Geo-located job feed** — jobs are filtered by the poster's declared service radius; Haversine distance is calculated server-side
- **MapKit view** — browse jobs on a map with each job's coverage circle
- **Photo uploads** — up to 5 images per job; pluggable storage (local disk or AWS S3)
- **Responses & counter-offers** — workers respond with a message and optional counter-price
- **Star ratings** — job owner rates responders; responders rate the owner; upsert per `(rater, ratee, job)`
- **In-app chat** — HTTP-polled messaging thread between owner and responders
- **OAuth bearer auth** — OpenID Connect password flow (OpenIddict); token stored in iOS Keychain
- **Liquid Glass design system** — `.ultraThinMaterial` surfaces, gradient backgrounds, blurred floating orbs
- **AWS S3 hot-swap** — admin UI to enter S3 credentials at runtime; no restart required

---

## Tech Stack

| Layer | Technology |
|-------|-----------|
| Backend framework | ASP.NET Core + OrchardCore (module) |
| Database | YesSql (SQLite by default; PostgreSQL / MySQL supported) |
| Auth | OpenIddict (OpenID Connect, password flow) |
| Media storage | `IMediaFileStore` → local disk or AWS S3 |
| Mobile language | Swift 5 |
| Mobile UI | SwiftUI + `@Observable` |
| Maps | MapKit (iOS 17 `Map` + `MapCircle`) |
| Location | CoreLocation |
| Token storage | Keychain (Security framework) |
| HTTP client | `URLSession` (actor-isolated `APIClient`) |

---

## Project Structure

```
model_b/
├── src/
│   ├── OrchardCore.Cms.Web/          # Host application (entry point)
│   │   ├── appsettings.Development.json
│   │   └── OrchardCore.Cms.Web.csproj
│   └── OrchardCore.Modules/
│       └── JobsMarketplace/          # CMS module (all backend logic)
│           ├── Controllers/
│           │   ├── JobsApiController.cs   # REST API (/api/jobs/*)
│           │   ├── AwsAdminController.cs  # Admin S3/RDS UI
│           │   └── ApiModels.cs           # Request / response DTOs
│           ├── Models/
│           │   ├── JobPostPart.cs
│           │   ├── JobResponsePart.cs
│           │   ├── UserRating.cs
│           │   └── JobMessage.cs
│           ├── Indexes/               # YesSql MapIndexes
│           ├── Drivers/               # Content display drivers
│           ├── Views/                 # Razor views (admin)
│           ├── Recipes/
│           │   └── jobsmarketplace.recipe.json  # Embedded setup recipe
│           ├── Manifest.cs
│           ├── Startup.cs
│           ├── Migrations.cs
│           └── Permissions.cs
└── ios/
    └── JobsMarketplace/
        ├── project.yml                # xcodegen source of truth
        ├── Package.swift
        └── JobsMarketplace/
            ├── JobsMarketplaceApp.swift   # @main, TabView, env injection
            ├── Core/
            │   ├── AppConfig.swift        # baseURL, client ID, defaults
            │   ├── SessionStore.swift     # Auth state (@Observable)
            │   ├── Keychain.swift         # Token storage
            │   └── LocationService.swift  # CLLocationManager wrapper
            ├── Networking/
            │   ├── APIClient.swift        # Actor-isolated HTTP client
            │   └── DTOs.swift             # Codable models
            ├── Features/
            │   ├── FeedView.swift         # Nearby jobs list
            │   ├── MapView.swift          # Jobs on map with radius circles
            │   ├── CreateJobView.swift    # Post a job (photos, map, radius)
            │   ├── JobDetailView.swift    # Job detail + photo gallery
            │   ├── RespondView.swift      # Send response / counter-offer
            │   ├── MyJobsView.swift       # Manage your own jobs
            │   ├── ChatView.swift         # Real-time-style polling chat
            │   ├── LoginView.swift        # Sign in
            │   └── ProfileView.swift      # User profile + sign out
            └── Components/
                ├── Glass.swift            # Liquid glass design system
                ├── PhotoGallery.swift     # Horizontal photo strip
                └── RatingView.swift       # Star picker + badge
```

---

## API Reference

All endpoints are served from the backend host (default `http://localhost:5050`).

| Method | Path | Auth | Description |
|--------|------|------|-------------|
| `POST` | `/connect/token` | — | Obtain bearer token (password flow) |
| `GET` | `/api/jobs` | — | Nearby job feed (`?lat=&lng=&page=`) |
| `GET` | `/api/jobs/{id}` | — | Single job detail |
| `GET` | `/api/jobs/mine` | Bearer | Current user's jobs |
| `POST` | `/api/jobs` | Bearer | Create a job |
| `POST` | `/api/jobs/media` | Bearer | Upload images (multipart, field `files`) |
| `POST` | `/api/jobs/{id}/responses` | Bearer | Respond to a job |
| `GET` | `/api/jobs/{id}/responses` | Bearer (owner) | List responses |
| `POST` | `/api/jobs/{id}/rate` | Bearer | Rate a user (1–5 stars) |
| `GET` | `/api/jobs/{id}/messages` | Bearer | Poll chat (`?since={id}`) |
| `POST` | `/api/jobs/{id}/messages` | Bearer | Send a chat message |

Admin UI: `GET /Admin/JobsMarketplace/Aws/Index` — S3 / RDS configuration.

---

## Installation & Setup

### Prerequisites

- [.NET 10 SDK](https://dotnet.microsoft.com/download)
- [Xcode 16+](https://developer.apple.com/xcode/) (for iOS)
- [xcodegen](https://github.com/yonaskolb/XcodeGen) — `brew install xcodegen`

---

### Backend

```bash
# 1. Clone the repo
git clone <repo-url>
cd model_b

# 2. Build and run
cd src/OrchardCore.Cms.Web
dotnet build
dotnet run --framework net10.0 --no-launch-profile --urls "http://localhost:5050"
```

On first launch, the **OrchardCore setup wizard** opens at `http://localhost:5050`. Select the **"Jobs Marketplace"** recipe and set your admin credentials.

> **Default test credentials** (seeded by the recipe):
> - Username: `admin` / Password: `JobsMarket1!`

To reset the database and re-run setup:

```bash
rm -rf src/OrchardCore.Cms.Web/App_Data
```

> **Note:** After editing `jobsmarketplace.recipe.json`, always run `dotnet build` — the recipe is an embedded resource and `--no-build` will run the stale version.

---

### iOS App

```bash
# 1. Regenerate the Xcode project from project.yml
cd ios/JobsMarketplace
xcodegen generate

# 2. Open in Xcode
open JobsMarketplace.xcodeproj
```

3. In `JobsMarketplace/Core/AppConfig.swift`, set `baseURL` to your backend address:
   - Simulator: `http://localhost:5050` (default)
   - Physical device: `http://<your-mac-lan-ip>:5050`

4. Select the **iPhone 17 Pro** simulator (or any iOS 17+ device) and press **Run**.

5. Set a fake GPS location so the seeded San Francisco jobs appear:  
   **Features → Location → Custom Location… → 37.7749, -122.4194**

---

### AWS S3 Media Storage (optional)

1. Go to `http://localhost:5050/Admin/JobsMarketplace/Aws/Index`
2. Enter your S3 bucket name, region, and IAM credentials
3. Save — the feature is hot-enabled and all subsequent uploads go to S3

---

## Development Notes

- **Port 5050** avoids conflicts with AirPlay Receiver (5000) and sibling projects.
- **Chat** uses 3-second HTTP polling; no WebSockets in this build.
- **Ratings** are upserted — re-rating a user overwrites the previous score.
- **iOS scope param**: the `jobs-ios` OAuth client has no declared scopes; omit `scope=` from the token request or the server returns `invalid_request`.

---

## License

MIT
