import Foundation

/// RTI-09 : tenue d'un ensemble de résidence Metal persistant, sans framework (testable seul).
///
/// À chaque soumission, on indique les objets nécessaires. Le plan rend ceux à ajouter et ceux
/// à retirer : un objet inutilisé pendant plus de `keepIdle` soumissions est retiré, et au-delà
/// de `capacity` objets, les plus longtemps inutilisés partent d'abord. Un objet nécessaire à la
/// soumission en cours n'est jamais retiré. Aucun changement : rien à valider (pas de `commit`).
///
/// Contrat d'emploi : ne retirer un objet que lorsqu'aucun travail GPU qui l'utilise n'est en
/// vol (soumissions sérialisées et attendues, comme le trait en direct).
struct ResidencyAging<ID: Hashable> {
    struct Change {
        var added: Set<ID> = []
        var removed: Set<ID> = []
        var isEmpty: Bool { added.isEmpty && removed.isEmpty }
    }

    /// Nombre de soumissions écoulées depuis le dernier usage de chaque objet résident.
    private(set) var idle: [ID: Int] = [:]
    let keepIdle: Int
    let capacity: Int

    init(keepIdle: Int, capacity: Int) {
        self.keepIdle = max(0, keepIdle)
        self.capacity = max(0, capacity)
    }

    var count: Int { idle.count }
    func contains(_ id: ID) -> Bool { idle[id] != nil }

    mutating func update(needed: Set<ID>) -> Change {
        var change = Change()
        var next: [ID: Int] = [:]
        next.reserveCapacity(max(idle.count, needed.count))
        for (id, age) in idle where !needed.contains(id) {
            if age + 1 > keepIdle { change.removed.insert(id) } else { next[id] = age + 1 }
        }
        for id in needed {
            if idle[id] == nil { change.added.insert(id) }
            next[id] = 0
        }
        if next.count > capacity {
            // Les plus longtemps inutilisés d'abord ; les objets nécessaires restent.
            let spare = next.filter { !needed.contains($0.key) }.sorted { $0.value > $1.value }
            for (id, _) in spare where next.count > capacity {
                next[id] = nil
                change.removed.insert(id)
            }
        }
        idle = next
        return change
    }

    /// Tout retirer (fin d'usage, arrière-plan). Rend les objets à retirer.
    mutating func removeAll() -> Set<ID> {
        let all = Set(idle.keys)
        idle = [:]
        return all
    }
}
