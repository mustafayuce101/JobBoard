# JobsMarketplace — iOS

> Location-aware gig economy platform for iOS. Post short-term jobs, find nearby work, negotiate prices, chat with hirers, and rate each other after completion.

<p align="center">
  <img src="screenshot.png" alt="JobsMarketplace – Post a Job screen" width="300"/>
</p>

---

## Overview

**JobsMarketplace iOS** is the mobile client for the Jobs Marketplace platform. It connects to an [OrchardCore](../../README.md)-based backend via a REST/OAuth2 API and provides a fully native SwiftUI experience. The app allows users to discover nearby jobs on a live map, post their own listings with photos and a configurable service radius, exchange messages with potential workers, and maintain a public reputation through a star-rating system.

---

## Features

| Feature | Description |
|---------|-------------|
| **Location-based job feed** | Paginated list of jobs within the user's GPS radius, sorted by distance |
| **MapKit view** | Browse all nearby jobs on a map with per-job service-radius circles |
| **Job posting** | Title, category, budget, up to 5 photos, service location & radius slider |
| **Responses & counter-offers** | Workers reply with a message and an optional counter-price |
| **In-app chat** | HTTP-polled messaging thread between the job owner and each responder |
| **Star ratings** | Mutual rating after job completion; upserted per `(rater, ratee, job)` |
| **OAuth2 authentication** | OpenID Connect password flow; token persisted in iOS Keychain |
| **Liquid Glass design system** | `.ultraThinMaterial` surfaces, gradient orbs, glass cards |

---

## Architecture

The app follows the **MVVM** pattern using modern Swift Observation APIs available in iOS 17+.

```
JobsMarketplace/
├── Core/
│   ├── AppConfig.swift         # Centralised base URL, OAuth client ID, defaults
│   ├── SessionStore.swift      # Auth state machine (@Observable)
│   ├── Keychain.swift          # Secure token persistence (Security framework)
│   └── LocationService.swift   # CLLocationManager wrapper (one-shot + watch)
├── Networking/
│   ├── APIClient.swift         # Actor-isolated URLSession wrapper
│   └── DTOs.swift              # Codable wire models + chat types
├── Features/
│   ├── FeedView.swift          # Infinite-scroll nearby job list
│   ├── MapView.swift           # MapKit job map with radius circles
│   ├── CreateJobView.swift     # Job creation form (photos, map, radius)
│   ├── JobDetailView.swift     # Job info, photo gallery, response management
│   ├── RespondView.swift       # Apply to a job / send counter-offer
│   ├── MyJobsView.swift        # Manage the current user's job listings
│   ├── ChatView.swift          # Real-time-style polling chat
│   ├── LoginView.swift         # Sign-in / sign-up
│   └── ProfileView.swift       # User profile and sign-out
└── Components/
    ├── Glass.swift             # Liquid Glass design system (cards, buttons, BG)
    ├── PhotoGallery.swift      # Reusable horizontal photo picker widget
    └── RatingView.swift        # Star-picker and rating badge component
```

### Key Design Decisions

- **`actor` APIClient** — thread-safe by default; no manual locking required.
- **`@Observable` SessionStore** — iOS 17 Observation framework instead of legacy `ObservableObject`; lower overhead, finer-grained invalidation.
- **`AppConfig.swift`** — all environment-specific values (base URL, OAuth client) live in one place; no scattered string literals.
- **Feature-based folder structure** — each screen is self-contained; adding or removing a feature does not touch unrelated code.
- **HTTP polling for chat** — 3-second `Task.sleep` loop; deliberately avoids a WebSocket dependency for MVP scope.

---

## Tech Stack

| Concern | Technology |
|---------|-----------|
| Language | Swift 5 |
| UI Framework | SwiftUI |
| State management | `@Observable` (iOS 17 Observation framework) |
| Concurrency | Swift Structured Concurrency (`async/await`, `actor`) |
| Maps | MapKit (`Map`, `MapCircle`, `MapAnnotation`) |
| Location | CoreLocation |
| Networking | `URLSession` |
| Token storage | Keychain (Security framework) |
| Photo picker | `PhotosUI` (`PhotosPicker`) |
| Project generation | XcodeGen (`project.yml`) |
| Deployment target | iOS 17.0+ |

---

## Requirements

- **Xcode 16+** (included in macOS Sequoia developer tools)
- **iOS 17.0** or later (Simulator or physical device)
- **[XcodeGen](https://github.com/yonaskolb/XcodeGen)** — `brew install xcodegen`
- Backend running at `http://localhost:5050` (see [backend setup](../../JOBS_MARKETPLACE_README.md))

---

## Getting Started

### 1. Generate the Xcode project

```bash
cd ios/JobsMarketplace
xcodegen generate
```

> XcodeGen reads `project.yml` and produces `JobsMarketplace.xcodeproj`. Re-run this command whenever you add or remove Swift source files.

### 2. Configure the backend URL

Open `JobsMarketplace/Core/AppConfig.swift` and set `baseURL`:

```swift
// Simulator (default)
static let baseURL = "http://localhost:5050"

// Physical device — use your Mac's LAN IP
static let baseURL = "http://192.168.1.x:5050"
```

### 3. Open in Xcode

```bash
open JobsMarketplace.xcodeproj
```

### 4. Select a target and run

- **Simulator:** Choose **iPhone 17 Pro** (or any iOS 17+ simulator) from the device picker and press **Run (⌘R)**.
- **Device:** Connect your iPhone, select it in the device picker, and press **Run**.

### 5. Set a GPS location (Simulator only)

The backend's seed data uses San Francisco coordinates. In the Simulator menu:

```
Features → Location → Custom Location…
Latitude:  37.7749
Longitude: -122.4194
```

### 6. Sign in

Use the default credentials seeded by the backend recipe:

```
Username: admin
Password: JobsMarket1!
```

---

## Running on the Command Line

If you prefer `xcodebuild` over the Xcode IDE:

```bash
# Build
xcodebuild \
  -project JobsMarketplace.xcodeproj \
  -scheme JobsMarketplace \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -configuration Debug \
  build

# Boot the simulator and install
UDID=$(xcrun simctl list devices available | grep "iPhone 17 Pro" | head -1 | grep -oE '[A-F0-9-]{36}')
xcrun simctl boot "$UDID"
open -a Simulator
xcrun simctl install "$UDID" \
  ~/Library/Developer/Xcode/DerivedData/JobsMarketplace-*/Build/Products/Debug-iphonesimulator/JobsMarketplace.app
xcrun simctl launch "$UDID" com.localjobs.JobsMarketplace
```

---

## API Integration

The app communicates with the backend over HTTP. All endpoints are prefixed with the `baseURL` defined in `AppConfig.swift`.

| Method | Path | Auth | Description |
|--------|------|------|-------------|
| `POST` | `/connect/token` | — | Obtain bearer token |
| `GET` | `/api/jobs` | — | Nearby job feed (`?lat=&lng=&page=`) |
| `GET` | `/api/jobs/{id}` | — | Job detail |
| `GET` | `/api/jobs/mine` | Bearer | Current user's listings |
| `POST` | `/api/jobs` | Bearer | Create a job |
| `POST` | `/api/jobs/media` | Bearer | Upload photos (multipart) |
| `POST` | `/api/jobs/{id}/responses` | Bearer | Respond to a job |
| `GET` | `/api/jobs/{id}/responses` | Bearer | List responses (owner only) |
| `POST` | `/api/jobs/{id}/rate` | Bearer | Rate a user (1–5 stars) |
| `GET` | `/api/jobs/{id}/messages` | Bearer | Poll chat (`?since={id}`) |
| `POST` | `/api/jobs/{id}/messages` | Bearer | Send a chat message |

> Token is stored in the iOS Keychain and injected as an `Authorization: Bearer <token>` header by `APIClient`.

---

## Development Notes

- **Port 5050** is used by the backend to avoid conflicts with AirPlay Receiver (5000).
- **Arbitrary loads** (`NSAllowsArbitraryLoads`) are enabled in `Info.plist` to allow plain HTTP connections to `localhost` in development. Remove this before shipping to production.
- **Chat polling** interval is 3 seconds (`Task.sleep(for: .seconds(3))`); cancellation is tied to the SwiftUI view lifecycle via `.task {}`.
- **Photo uploads** accept JPEG and PNG; the app encodes selected `PhotosPickerItem` assets to JPEG before uploading.
- **Ratings** are upserted — re-rating the same user on the same job replaces the previous score.

---

## Related

- [Full project README & backend setup](../../JOBS_MARKETPLACE_README.md)
- [OrchardCore CMS documentation](../../README.md)

---

## License

MIT
