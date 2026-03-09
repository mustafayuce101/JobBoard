import SwiftUI

// ----------------------------------------------------------------------------
// App entry point.
//
// When embedding these sources in a real Xcode App target, add an
// Info.plist with:
//   NSLocationWhenInUseUsageDescription = "Find jobs near you."
//   NSPhotoLibraryUsageDescription      = "Attach photos to your job post."
//   NSAppTransportSecurity -> NSAllowsArbitraryLoads = YES   (dev http only)
// ----------------------------------------------------------------------------

@main
struct JobsMarketplaceApp: App {
    @State private var session = SessionStore()
    @State private var location = LocationService()

    var body: some Scene {
        WindowGroup {
            RootTabs()
                .environment(session)
                .environment(location)
                .task {
                    location.requestPermission()
                    location.requestOneShot()
                }
        }
    }
}

struct RootTabs: View {
    @Environment(SessionStore.self) private var session

    var body: some View {
        TabView {
            FeedView()
                .tabItem { Label("Feed", systemImage: "list.bullet.below.rectangle") }

            JobsMapView()
                .tabItem { Label("Map", systemImage: "map") }

            CreateJobView()
                .tabItem { Label("Post", systemImage: "plus.circle.fill") }

            MyJobsView()
                .tabItem { Label("My Jobs", systemImage: "tray.full") }
                .badge(session.isAuthenticated ? nil : "!")

            ProfileView()
                .tabItem { Label("Profile", systemImage: "person.crop.circle") }
        }
        .tint(.indigo)
        // Glassy tab bar.
        .onAppear {
            let appearance = UITabBarAppearance()
            appearance.configureWithDefaultBackground()
            appearance.backgroundEffect = UIBlurEffect(style: .systemUltraThinMaterial)
            UITabBar.appearance().standardAppearance = appearance
            UITabBar.appearance().scrollEdgeAppearance = appearance
        }
    }
}
