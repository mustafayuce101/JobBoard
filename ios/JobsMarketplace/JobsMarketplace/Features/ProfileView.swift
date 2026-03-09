import SwiftUI

struct ProfileView: View {
    @Environment(SessionStore.self) private var session
    @Environment(LocationService.self) private var location
    @State private var showLogin = false

    var body: some View {
        NavigationStack {
            GlassScreen {
                ScrollView {
                    VStack(spacing: 20) {
                        header

                        if session.isAuthenticated {
                            infoCard
                            Button(role: .destructive) {
                                session.signOut()
                            } label: {
                                Label("Sign Out", systemImage: "rectangle.portrait.and.arrow.right")
                            }
                            .buttonStyle(GlassButtonStyle())
                        } else {
                            Button { showLogin = true } label: {
                                Label("Sign In", systemImage: "person.crop.circle.badge.plus")
                            }
                            .buttonStyle(GlassButtonStyle())
                        }

                        aboutCard
                    }
                    .padding(16)
                }
            }
            .navigationTitle("Profile")
            .navigationBarTitleDisplayMode(.large)
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
            .sheet(isPresented: $showLogin) {
                LoginView().presentationBackground(.thinMaterial)
            }
        }
    }

    private var header: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(.ultraThinMaterial)
                    .frame(width: 96, height: 96)
                    .overlay {
                        Circle().strokeBorder(
                            LinearGradient(
                                colors: [.white.opacity(0.5), .white.opacity(0.05)],
                                startPoint: .topLeading, endPoint: .bottomTrailing),
                            lineWidth: 1)
                    }
                Image(systemName: session.isAuthenticated ? "person.fill" : "person")
                    .font(.system(size: 40))
                    .foregroundStyle(.secondary)
            }
            Text(session.username ?? "Guest")
                .font(.title3).bold()
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 12)
    }

    private var infoCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 0) {
                row("Username", value: session.username ?? "—", icon: "person")
                Divider().opacity(0.3)
                row("Location", value: locationString, icon: "location")
                Divider().opacity(0.3)
                row("Server", value: AppConfig.baseURL.absoluteString, icon: "server.rack")
            }
        }
    }

    private var aboutCard: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 6) {
                Text("About")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("Jobs Marketplace MVP — backed by OrchardCore CMS. Post local jobs, browse on the map, respond securely.")
                    .font(.footnote)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
        }
    }

    private func row(_ title: String, value: String, icon: String) -> some View {
        HStack {
            Label(title, systemImage: icon)
                .font(.subheadline)
            Spacer()
            Text(value)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(14)
    }

    private var locationString: String {
        guard let c = location.lastLocation else { return "Unknown" }
        return String(format: "%.3f, %.3f", c.latitude, c.longitude)
    }
}
