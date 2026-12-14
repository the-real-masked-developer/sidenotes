import Foundation

/// RG-169 : photos en attente sur l'iPhone pour un carnet supprimé, sur l'iPad,
/// sur l'iPhone (la suppression se synchronise) ou sur les deux.
/// L'iPad qui reçoit est la référence : pour chaque carnet demandé, il dit s'il
/// est dans sa corbeille ou introuvable. Aucune photo n'est supprimée
/// automatiquement : l'utilisateur choisit de les envoyer dans un autre carnet,
/// de les garder dans Fichiers ou de les supprimer.
enum DirectCaptureNotebookState: String, Codable, Sendable, Equatable {
    case present, trashed, missing
}

enum DirectCaptureQueuePolicy {
    /// Borne du message : une file par carnet, jamais une liste illimitée.
    static let maxAsked = 64

    /// iPhone : carnets à demander à cet iPad, sans doublon, triés et bornés.
    static func asked(_ notebooks: [UUID]) -> [UUID] {
        Array(Array(Set(notebooks)).sorted { $0.uuidString < $1.uuidString }.prefix(maxAsked))
    }

    /// iPad : classe uniquement les carnets demandés (liste bornée, sans doublon).
    static func classify(_ notebooks: [UUID], state: (UUID) -> DirectCaptureNotebookState)
        -> (trashed: [UUID], missing: [UUID]) {
        var trashed: [UUID] = [], missing: [UUID] = []
        for id in asked(notebooks) {
            switch state(id) {
            case .present: break
            case .trashed: trashed.append(id)
            case .missing: missing.append(id)
            }
        }
        return (trashed, missing)
    }

    static func key(device: UUID, notebook: UUID) -> String { device.uuidString + "/" + notebook.uuidString }

    /// iPhone : dernier état connu d'un carnet (présent par défaut).
    static func state(_ stored: [String: String], device: UUID, notebook: UUID) -> DirectCaptureNotebookState {
        stored[key(device: device, notebook: notebook)].flatMap(DirectCaptureNotebookState.init(rawValue:)) ?? .present
    }

    /// iPhone : intègre la réponse de l'iPad. Les carnets demandés sont remis à
    /// jour (un carnet restauré redevient normal) ; les autres gardent leur
    /// dernier état connu. Un ancien iPad (aucune liste) ne change rien ; une
    /// réponse incohérente (carnet non demandé, ou dans les deux listes) est ignorée.
    static func merge(_ previous: [String: String], device: UUID, asked: [UUID],
                      trashed: [UUID]?, missing: [UUID]?) -> [String: String] {
        guard trashed != nil || missing != nil else { return previous }
        let askedSet = Set(asked)
        let t = Set(trashed ?? []), m = Set(missing ?? [])
        guard t.isDisjoint(with: m), t.isSubset(of: askedSet), m.isSubset(of: askedSet) else { return previous }
        var next = previous
        for id in askedSet {
            let k = key(device: device, notebook: id)
            if t.contains(id) { next[k] = DirectCaptureNotebookState.trashed.rawValue }
            else if m.contains(id) { next[k] = DirectCaptureNotebookState.missing.rawValue }
            else { next[k] = nil }
        }
        return next
    }

    /// iPhone : un état ne sert qu'aux files encore présentes.
    static func prune(_ stored: [String: String], keeping keys: Set<String>) -> [String: String] {
        stored.filter { keys.contains($0.key) }
    }

    /// Extension d'après les premiers octets, sans conversion de l'image.
    static func fileExtension(for data: Data) -> String {
        let bytes = [UInt8](data.prefix(12))
        if bytes.count >= 3, bytes[0] == 0xFF, bytes[1] == 0xD8, bytes[2] == 0xFF { return "jpg" }
        if bytes.count >= 8, bytes[0...7].elementsEqual([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) { return "png" }
        if bytes.count >= 12, String(decoding: bytes[4...7], as: UTF8.self) == "ftyp" {
            let brand = String(decoding: bytes[8...11], as: UTF8.self)
            if ["heic", "heix", "hevc", "mif1", "msf1"].contains(brand) { return "heic" }
        }
        return "jpg"
    }

    /// Nom de dossier lisible et sûr dans Fichiers (ni « / », ni « : », ni point initial).
    static func folderName(_ title: String) -> String {
        let forbidden = CharacterSet(charactersIn: "/\\:?*\"<>|").union(.controlCharacters).union(.newlines)
        var name = String(String.UnicodeScalarView(title.unicodeScalars.map { forbidden.contains($0) ? "-" : $0 }))
            .trimmingCharacters(in: .whitespaces)
        while name.hasPrefix(".") { name.removeFirst() }
        if name.count > 60 { name = String(name.prefix(60)).trimmingCharacters(in: .whitespaces) }
        return name.isEmpty ? "Carnet" : name
    }

    /// Nom de fichier exporté : date de prise de vue (tri alphabétique = chronologique)
    /// puis identifiant court, unique par photo. Le nom de file commence par
    /// 20 chiffres (microsecondes depuis 1970).
    static func exportName(queueFile: String, id: UUID, data: Data, timeZone: TimeZone = .current) -> String {
        let digits = queueFile.prefix(20)
        let stamp: String
        if digits.count == 20, digits.allSatisfy(\.isASCII), digits.allSatisfy(\.isNumber),
           let micros = Int64(digits), micros > 0 {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = timeZone
            formatter.dateFormat = "yyyy-MM-dd HH-mm-ss"
            stamp = formatter.string(from: Date(timeIntervalSince1970: Double(micros) / 1_000_000))
        } else {
            stamp = "Photo"
        }
        return stamp + " " + String(id.uuidString.prefix(8)) + "." + fileExtension(for: data)
    }
}
