import Foundation

/// Compteurs d'activité du moteur Metal, lus par la mesure d'énergie intégrée.
/// Un incrément = un verrou très court ; aucune minuterie, aucun effet sur le rendu.
/// Valeurs cumulées depuis le lancement de l'app (la mesure n'utilise que des différences).
final class RenderActivityCounters: @unchecked Sendable {
    struct Snapshot: Equatable, Sendable {
        var gpuSubmissions = 0
        var presents = 0
        var residencyCommits = 0
    }

    static let shared = RenderActivityCounters()
    private let lock = NSLock()
    private var values = Snapshot()

    /// Un travail envoyé à la carte graphique (command buffer validé).
    func gpuSubmission() { lock.withLock { values.gpuSubmissions &+= 1 } }
    /// Une image présentée à l'écran par le compositeur Metal.
    func present() { lock.withLock { values.presents &+= 1 } }
    /// Une mise à jour d'un ensemble de résidence persistant.
    func residencyCommit() { lock.withLock { values.residencyCommits &+= 1 } }

    var snapshot: Snapshot { lock.withLock { values } }
}
