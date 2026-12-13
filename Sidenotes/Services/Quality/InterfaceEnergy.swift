import Foundation
import CoreGraphics

/// RG-151 (plan Metal économe, M-H) : interface sobre sans changer l'image au repos.
/// Fonctions pures, testées par tests/QualityChecks.
enum InterfaceEnergyPolicy {
    /// Mode sobre : moteur Metal choisi, Mode économie d'énergie ou chaleur élevée.
    static func sober(metalEngine: Bool, lowPower: Bool, thermalSerious: Bool) -> Bool {
        metalEngine || lowPower || thermalSerious
    }

    /// Animation d'ambiance (clignement du compagnon) : jamais hors scène active,
    /// avec « Réduire les animations », en Mode économie d'énergie ou pendant un geste.
    static func ambientAnimationAllowed(active: Bool, reduceMotion: Bool, lowPower: Bool,
                                        gestureActive: Bool) -> Bool {
        active && !reduceMotion && !lowPower && !gestureActive
    }

    /// Pulsation d'attente : trois cycles en mode sobre, continue sinon (nil).
    static func waitingPulseRepeats(sober: Bool) -> Int? { sober ? 3 : nil }
}

/// RG-151 / ME-09 : profil radial exact d'un disque uniforme flouté par une
/// gaussienne (écart type `sigma`). Remplace un flou temps réel par un dégradé
/// radial calculé une fois : même étendue, même pic, aucun filtre par image.
enum GlowProfile {
    struct Stop: Equatable, Sendable {
        let location: Double   // 0 au centre, 1 à `extent`
        let intensity: Double  // part de l'opacité du disque d'origine (0...1)
    }

    /// Au-delà de 3 écarts types, la lueur est invisible (< 0,3 % du pic).
    static func extent(radius: Double, sigma: Double) -> Double {
        max(0, radius) + 3 * max(0, sigma)
    }

    /// Intensité en r : ∫₀ᴿ ρ/σ² · e^{-(r-ρ)²/2σ²} · i0e(rρ/σ²) dρ, avec i0e(x) = e^{-x}·I₀(x)
    /// évalué par une quadrature sur θ (exposant toujours ≤ 0, donc stable).
    static func intensity(at r: Double, radius: Double, sigma: Double) -> Double {
        guard radius > 0, r.isFinite, r >= 0 else { return 0 }
        guard sigma > 0 else { return r <= radius ? 1 : 0 }
        let s2 = sigma * sigma
        let steps = 160, angles = 48
        let dr = radius / Double(steps)
        var sum = 0.0
        for k in 0..<steps {
            let rho = (Double(k) + 0.5) * dr
            let x = r * rho / s2
            var bessel = 0.0
            for j in 0..<angles {
                let theta = (Double(j) + 0.5) * Double.pi / Double(angles)
                bessel += exp(x * (cos(theta) - 1))
            }
            bessel /= Double(angles)
            let d = r - rho
            sum += rho / s2 * exp(-d * d / (2 * s2)) * bessel * dr
        }
        return min(1, max(0, sum))
    }

    static func stops(radius: Double, sigma: Double, count: Int = 24) -> [Stop] {
        let total = extent(radius: radius, sigma: sigma)
        guard total > 0, count >= 2 else { return [Stop(location: 0, intensity: 1), Stop(location: 1, intensity: 0)] }
        return (0..<count).map { i in
            let location = Double(i) / Double(count - 1)
            let value = i == count - 1 ? 0 : intensity(at: location * total, radius: radius, sigma: sigma)
            return Stop(location: location, intensity: value)
        }
    }
}
