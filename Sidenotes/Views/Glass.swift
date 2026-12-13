import SwiftUI
import UIKit

// Liquid Glass natif sur iOS 26, matériau translucide en repli sur iOS 17–18.

@available(iOS 26.0, *)
private func makeGlass(tint: Color?, interactive: Bool) -> Glass {
    var g = Glass.regular
    if let tint { g = g.tint(tint) }
    if interactive { g = g.interactive() }
    return g
}

extension View {
    @ViewBuilder
    func glass<S: Shape>(_ shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(makeGlass(tint: tint, interactive: interactive), in: shape)
                .contentShape(shape)                       // pas de toucher qui « traverse » une barre
        } else {
            self
                .background(tint ?? .clear, in: shape)
                .background(.ultraThinMaterial, in: shape)
                .overlay(shape.stroke(.white.opacity(0.25), lineWidth: 0.7))
                .contentShape(shape)
        }
    }

    func glassCapsule(tint: Color? = nil, interactive: Bool = false) -> some View {
        glass(Capsule(), tint: tint, interactive: interactive)
    }
}

struct GlassIconButton: View {
    let systemName: String
    var size: CGFloat = 48
    var tint: Color? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: size * 0.38, weight: .semibold))
                .foregroundStyle(tint == nil ? Color.primary : Color.white)
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .buttonStyle(PressStyle())
        .glass(Circle(), tint: tint, interactive: true)
    }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct AppBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        LinearGradient(
            colors: scheme == .dark
                ? [Color(red: 0.06, green: 0.07, blue: 0.13), Color(red: 0.13, green: 0.08, blue: 0.20)]
                : [Color(red: 0.93, green: 0.95, blue: 1.00), Color(red: 0.99, green: 0.94, blue: 0.97)],
            startPoint: .topLeading, endPoint: .bottomTrailing)
        // RG-151 / ME-09 : mêmes lueurs (disque flouté, rayon 90), précalculées en
        // dégradé radial exact. Plus aucun filtre de flou recalculé à chaque image
        // pendant un défilement ou une animation au-dessus du fond.
        .overlay(alignment: .topLeading) {
            GlowSpot(color: .indigo, alpha: scheme == .dark ? 0.35 : 0.22,
                     diameter: 320, blur: 90, stops: Self.largeGlow)
                .offset(x: -80, y: -60)
        }
        .overlay(alignment: .bottomTrailing) {
            GlowSpot(color: .teal, alpha: scheme == .dark ? 0.25 : 0.18,
                     diameter: 300, blur: 90, stops: Self.smallGlow)
                .offset(x: 80, y: 40)
        }
        .ignoresSafeArea()
    }

    private static let largeGlow = GlowProfile.stops(radius: 160, sigma: 90)
    private static let smallGlow = GlowProfile.stops(radius: 150, sigma: 90)
}

/// Lueur d'ambiance : occupe la même place qu'avant dans la mise en page (le
/// cercle d'origine) et dessine sa diffusion au-delà, sans filtre.
private struct GlowSpot: View {
    let color: Color
    let alpha: Double
    let diameter: CGFloat
    let blur: CGFloat
    let stops: [GlowProfile.Stop]

    var body: some View {
        let extent = CGFloat(GlowProfile.extent(radius: Double(diameter / 2), sigma: Double(blur)))
        Color.clear
            .frame(width: diameter, height: diameter)
            .overlay {
                RadialGradient(gradient: Gradient(stops: stops.map {
                                   Gradient.Stop(color: color.opacity(alpha * $0.intensity), location: $0.location)
                               }),
                               center: .center, startRadius: 0, endRadius: extent)
                    .frame(width: extent * 2, height: extent * 2)
                    .allowsHitTesting(false)
            }
            .accessibilityHidden(true)
    }
}

/// Miniature chargée en arrière-plan, mise en cache.
struct SlideThumbnail: View {
    let url: URL
    let key: String
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color.white
            if let image {
                Image(uiImage: image).resizable().scaledToFit()
            } else {
                ProgressView()
            }
        }
        .task(id: key) { image = await ThumbnailCache.load(url: url, key: key) }
    }
}

extension Color {
    init(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        let v = UInt64(s, radix: 16) ?? 0
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }

    var hexString: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        func c(_ x: CGFloat) -> Int { Int((min(max(x, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", c(r), c(g), c(b))
    }
}
