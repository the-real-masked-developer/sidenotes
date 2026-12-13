#if !targetEnvironment(simulator)
import Foundation
import Metal

/// RTI-09 : un ensemble de résidence Metal gardé d'une soumission à l'autre, au lieu d'un
/// ensemble neuf à chaque image (Apple : créer les ensembles une fois, les mettre à jour peu).
/// Il n'est validé (`commit`) que si son contenu change ; en régime établi (textures recyclées
/// par la réserve RTI-08), une image de trait ne crée ni ne valide aucun ensemble.
///
/// Les objets résidents sont retenus ici jusqu'à leur retrait : leur identité ne peut donc pas
/// être réattribuée à un autre objet. À n'employer que pour des soumissions sérialisées dont on
/// attend la fin GPU avant la suivante (voir `ResidencyAging`).
@available(iOS 26.0, macCatalyst 26.0, *)
final class MetalResidencyCache: @unchecked Sendable {
    private let lock = NSLock()
    private let residency: any MTLResidencySet
    private var aging: ResidencyAging<ObjectIdentifier>
    private var held: [ObjectIdentifier: any MTLAllocation] = [:]
    private var commitCount = 0

    init?(device: any MTLDevice, keepIdle: Int = 2, capacity: Int = 64) {
        let descriptor = MTLResidencySetDescriptor()
        descriptor.initialCapacity = max(1, capacity)
        guard let residency = try? device.makeResidencySet(descriptor: descriptor) else { return nil }
        self.residency = residency
        self.aging = ResidencyAging(keepIdle: keepIdle, capacity: capacity)
    }

    /// Nombre de validations depuis la création (diagnostic et tests sur appareil).
    var commits: Int { lock.withLock { commitCount } }
    var residentCount: Int { lock.withLock { held.count } }

    /// Ensemble prêt pour la prochaine soumission, contenant au moins `allocations`.
    func prepare(_ allocations: [any MTLAllocation]) -> any MTLResidencySet {
        lock.withLock {
            var needed: [ObjectIdentifier: any MTLAllocation] = [:]
            for allocation in allocations { needed[ObjectIdentifier(allocation as AnyObject)] = allocation }
            let change = aging.update(needed: Set(needed.keys))
            for id in change.removed {
                if let allocation = held.removeValue(forKey: id) { residency.removeAllocation(allocation) }
            }
            for id in change.added {
                if let allocation = needed[id] {
                    residency.addAllocation(allocation)
                    held[id] = allocation
                }
            }
            if !change.isEmpty {
                residency.commit()
                commitCount += 1
                RenderActivityCounters.shared.residencyCommit()
            }
            return residency
        }
    }

    /// Retire tout (arrière-plan, pression mémoire). Même contrat : aucune commande en vol.
    func removeAll() {
        lock.withLock {
            let ids = aging.removeAll()
            for id in ids {
                if let allocation = held.removeValue(forKey: id) { residency.removeAllocation(allocation) }
            }
            if !ids.isEmpty {
                residency.commit()
                commitCount += 1
                RenderActivityCounters.shared.residencyCommit()
            }
        }
    }
}

/// RTI-10 : vidage des ensembles persistants en arrière-plan, sous pression mémoire ou à marge
/// critique. N'enregistrer qu'un ensemble dont **chaque** soumission détient le permis GPU exclusif
/// et attend son feedback avant de le rendre : en détenant ce permis, aucune commande qui l'utilise
/// n'est en vol, le retrait est donc sûr. Ne crée aucun moteur Metal.
@available(iOS 26.0, macCatalyst 26.0, *)
@MainActor
enum MetalResidencyTrim {
    private final class Ref {
        weak var cache: MetalResidencyCache?
        init(_ cache: MetalResidencyCache) { self.cache = cache }
    }
    private static var refs: [Ref] = []

    static func register(_ cache: MetalResidencyCache) {
        refs.removeAll { $0.cache == nil }
        refs.append(Ref(cache))
    }

    static func trimAll() {
        refs.removeAll { $0.cache == nil }
        let caches = refs.compactMap { $0.cache }.filter { $0.residentCount > 0 }
        guard !caches.isEmpty else { return }
        Task { @MainActor in
            let scheduler = RenderEnergyScheduler.shared
            guard let permit = try? await scheduler.acquire(.interactive) else { return }
            defer { scheduler.release(permit) }
            for cache in caches { cache.removeAll() }
        }
    }
}
#endif
