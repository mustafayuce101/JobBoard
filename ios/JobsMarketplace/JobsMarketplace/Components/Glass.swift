import SwiftUI

// ----------------------------------------------------------------------------
// Liquid-glass building blocks.
// Translucent materials + subtle inner stroke + soft shadow. No heavy animation.
// ----------------------------------------------------------------------------

/// Frosted-glass card surface. Wrap any content to get a translucent panel.
struct GlassCard<Content: View>: View {
    var cornerRadius: CGFloat = 22
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .background {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay {
                        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [.white.opacity(0.45), .white.opacity(0.05)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing),
                                lineWidth: 1)
                    }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .shadow(color: .black.opacity(0.12), radius: 14, x: 0, y: 6)
    }
}

/// Soft animated gradient used as the root backdrop behind all screens.
struct LiquidBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(hue: 0.58, saturation: 0.55, brightness: 0.95),
                    Color(hue: 0.72, saturation: 0.40, brightness: 0.85),
                    Color(hue: 0.92, saturation: 0.30, brightness: 0.95),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Floating blobs for depth; blurred so they "bleed" through glass above.
            Circle()
                .fill(Color.teal.opacity(0.35))
                .frame(width: 280)
                .blur(radius: 60)
                .offset(x: -120, y: -200)

            Circle()
                .fill(Color.purple.opacity(0.25))
                .frame(width: 320)
                .blur(radius: 70)
                .offset(x: 140, y: 260)
        }
        .ignoresSafeArea()
    }
}

/// Prominent action button with glassy fill.
struct GlassButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background {
                Capsule()
                    .fill(.thinMaterial)
                    .overlay {
                        Capsule().strokeBorder(.white.opacity(0.35), lineWidth: 1)
                    }
            }
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

/// Wrap a screen: gives it the liquid background and padded scroll container.
struct GlassScreen<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        ZStack {
            LiquidBackground()
            content()
        }
    }
}

/// Small translucent chip for categories / distance badges.
struct Chip: View {
    let text: String
    var systemImage: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            if let s = systemImage { Image(systemName: s).font(.caption2) }
            Text(text).font(.caption).fontWeight(.medium)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(.regularMaterial, in: Capsule())
        .overlay { Capsule().strokeBorder(.white.opacity(0.25), lineWidth: 0.5) }
    }
}
