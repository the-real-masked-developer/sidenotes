import Foundation

/// RTI-08 : réserve bornée d'objets coûteux à créer (textures, tampons GPU), rangés par clé de format.
///
/// Contrat :
/// - un objet n'entre dans la réserve que lorsque plus personne ne le possède (le `deinit` de son
///   dernier propriétaire, `RenderPooled`, l'y dépose) ; il n'en sort qu'une fois, pour un seul nouveau
///   propriétaire, qui le réécrit entièrement avant de le publier ;
/// - la réserve est bornée en octets et en nombre ; un dépôt au-delà évince les plus anciens ;
/// - aucune minuterie : la limite suit le profil d'énergie (0 en arrière-plan ou sous pression mémoire).
///
/// Les objets évincés sont rendus à l'appelant pour être libérés hors du verrou.
final class RenderResourcePool<Key: Hashable, Item>: @unchecked Sendable {
    private struct Entry {
        let key: Key
        let item: Item
        let bytes: Int
    }

    private let lock = NSLock()
    private var entries: [Entry] = []          // du plus ancien au plus récent
    private var byteLimit: Int
    private let countLimit: Int
    private var bytes = 0
    private var reuses = 0

    init(byteLimit: Int, countLimit: Int) {
        self.byteLimit = max(0, byteLimit)
        self.countLimit = max(0, countLimit)
    }

    var idleBytes: Int { lock.withLock { bytes } }
    var idleCount: Int { lock.withLock { entries.count } }
    var reuseCount: Int { lock.withLock { reuses } }

    /// Le plus récent objet libre de cette clé (le plus susceptible d'être encore chaud), ou nil.
    func take(_ key: Key) -> Item? {
        lock.withLock {
            guard let index = entries.lastIndex(where: { $0.key == key }) else { return nil }
            let entry = entries.remove(at: index)
            bytes -= entry.bytes
            reuses += 1
            return entry.item
        }
    }

    /// Dépose un objet que plus personne ne possède. Rend les objets à libérer : l'objet lui-même
    /// s'il ne peut être gardé, ou les plus anciens évincés pour lui faire place.
    @discardableResult
    func put(_ item: Item, key: Key, bytes cost: Int) -> [Item] {
        lock.withLock {
            guard cost > 0, cost <= byteLimit, countLimit > 0 else { return [item] }
            entries.append(Entry(key: key, item: item, bytes: cost))
            bytes += cost
            return evictLocked()
        }
    }

    /// Nouvelle limite (profil d'énergie). Rend les objets évincés pour les libérer hors du verrou.
    @discardableResult
    func setByteLimit(_ limit: Int) -> [Item] {
        lock.withLock {
            byteLimit = max(0, limit)
            return evictLocked()
        }
    }

    private func evictLocked() -> [Item] {
        var evicted: [Item] = []
        while !entries.isEmpty, bytes > byteLimit || entries.count > countLimit {
            let entry = entries.removeFirst()
            bytes -= entry.bytes
            evicted.append(entry.item)
        }
        return evicted
    }
}

/// Propriétaire d'un objet emprunté à une réserve : le rend à la réserve quand il disparaît,
/// c'est-à-dire quand plus aucune tuile, couverture publiée ou commande en vol ne le retient.
/// Sans réserve, l'objet est simplement libéré.
final class RenderPooled<Key: Hashable, Item>: @unchecked Sendable {
    let item: Item
    let key: Key
    let bytes: Int
    private let pool: RenderResourcePool<Key, Item>?

    init(item: Item, key: Key, bytes: Int, pool: RenderResourcePool<Key, Item>?) {
        self.item = item
        self.key = key
        self.bytes = bytes
        self.pool = pool
    }

    deinit {
        // Les objets refusés ou évincés sont libérés ici, hors du verrou de la réserve.
        let released = pool?.put(item, key: key, bytes: bytes)
        withExtendedLifetime(released) {}
    }
}
