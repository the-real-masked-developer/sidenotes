import UIKit
import PDFKit
import PencilKit
import Observation
import UniformTypeIdentifiers

extension LibraryStore {
    // MARK: Corbeille (30 jours)

    func deleteDocument(_ id: UUID) {
        guard let i = index(id) else { return }
        setDocumentDeletedAt(.now, at: i)
        persist(i)
    }

    func restoreDocument(_ id: UUID) {
        guard let i = index(id) else { return }
        setDocumentDeletedAt(nil, at: i)
        persist(i)
    }

    func deletePermanently(_ id: UUID) {
        finishAsyncInkWrite()
        guard !hasPendingWrites(for: id), !journalBlocked.contains(id) else {
            reportError("Enregistrement en attente : suppression reportée."); return
        }
        let title = document(id)?.title ?? "Carnet"
        do {
            try FileManager.default.removeItem(at: folder(id))
            documents.removeAll { $0.id == id }
            failedDocuments.remove(id)
            pendingInk[id] = nil
        } catch { reportError("Suppression impossible : " + error.localizedDescription); return }
        // RG-169 : clichés de secours jamais livrés à ce carnet → Fichiers, hors du main thread.
        let drafts = CourseDraftStore.local(id)
        let target = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Photos en attente", isDirectory: true)
            .appendingPathComponent(DirectCaptureQueuePolicy.folderName(title), isDirectory: true)
        Task.detached(priority: .utility) { _ = try? drafts.export(to: target) }
    }

    func purgeTrash() {
        let limit = Date.now.addingTimeInterval(-Double(Self.trashDays) * 86_400)
        for doc in documents where (doc.deletedAt ?? .distantFuture) < limit { deletePermanently(doc.id) }
    }

    // MARK: Dossiers

    func subfolders(of parent: UUID?) -> [LibraryFolder] {
        (catalog.foldersByParent[parent] ?? []).map { folderRecords[$0] }
    }

    func documents(in folderID: UUID?) -> [ScanDocument] { (catalog.documentsByFolder[folderID] ?? []).map { documents[$0] } }
    func folder(id: UUID) -> LibraryFolder? { catalog.folderPositions[id].map { folderRecords[$0] } }

    func folderIsTrashed(_ id: UUID?) -> Bool {
        id.map { catalog.trashedAncestors.contains($0) } ?? false
    }

    var trashedFolders: [LibraryFolder] {
        catalog.trashedFolders.map { folderRecords[$0] }
    }

    @discardableResult
    func trashItems(documents ids: Set<UUID>, folders folderIDs: Set<UUID>) -> Bool {
        retryPendingWrites()
        guard !hasPendingWrites else { return false }
        let now = Date.now
        // Une seule mutation des métadonnées des dossiers. Aucun carnet ni sous-dossier
        // n'est déplacé ou modifié par la mise à la corbeille de son parent.
        let roots = folderIDs.filter { id in
            !folderIsTrashed(id) && !FolderHierarchy.hasAncestor(folder(id: id)?.parentID,
                parent: { self.folder(id: $0)?.parentID }, matches: { folderIDs.contains($0) })
        }
        let previous = folderRecords
        for i in folderRecords.indices where roots.contains(folderRecords[i].id) {
            folderRecords[i].deletedAt = now
        }
        if previous != folderRecords {
            saveFolders()
            if foldersDirty {
                folderRecords = previous
                foldersDirty = false
                return false
            }
        }
        // Un carnet déjà masqué par un dossier sélectionné n'a pas de tombstone
        // indépendant : restaurer le dossier restaure son contenu à l'identique.
        for id in ids {
            guard let doc = document(id), doc.deletedAt == nil, !folderIsTrashed(doc.folderID) else { continue }
            deleteDocument(id)
        }
        return !hasPendingWrites
    }

    func restoreFolder(_ id: UUID) {
        retryPendingWrites()
        guard !hasPendingWrites else { return }
        guard let i = folderRecords.firstIndex(where: { $0.id == id }),
              folderRecords[i].deletedAt != nil else { return }
        let previous = folderRecords
        folderRecords[i].deletedAt = nil
        saveFolders()
        if foldersDirty { folderRecords = previous; foldersDirty = false }
    }

    /// Retrait définitif d'un dossier uniquement après confirmation explicite.
    /// Ne pas lancer un effacement récursif automatique sur des données iCloud
    /// potentiellement non téléchargées. Un carnet non relu bloque l'opération.
    func deleteTrashedFolderPermanently(_ id: UUID) {
        guard trashedFolders.contains(where: { $0.id == id }) else { return }
        retryPendingWrites()
        guard !hasPendingWrites, persistenceError == nil else {
            reportError("La bibliothèque doit être entièrement disponible avant de supprimer ce dossier.")
            return
        }
        let subtree = Set(folderRecords.filter { f in
            FolderHierarchy.hasAncestor(f.id, parent: { self.folder(id: $0)?.parentID }, matches: { $0 == id })
        }.map(\.id))
        let children = documents.filter { $0.folderID.map(subtree.contains) == true }.map(\.id)
        // Vérifier tous les répertoires physiques : un document qui n'a pas été
        // chargé pourrait appartenir au dossier. Ne jamais le rendre orphelin.
        guard let entries = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil),
              Set(entries.compactMap { UUID(uuidString: $0.lastPathComponent) }).isSubset(of: Set(documents.map(\.id))),
              children.allSatisfy({ !newerFormat.contains($0) }) else {
            reportError("Certains carnets ne sont pas disponibles. Aucun dossier n'a été supprimé.")
            return
        }
        for child in children { deletePermanently(child) }
        guard children.allSatisfy({ document($0) == nil }) else { return }
        folderRecords.removeAll { subtree.contains($0.id) }
        saveFolders()
    }

    /// Chemin « Parent › Enfant » (pour les menus de déplacement).
    func folderPath(_ f: LibraryFolder) -> String {
        var names = [f.name]
        var parent = f.parentID
        var visited: Set<UUID> = [f.id]
        while let p = parent, visited.insert(p).inserted, let pf = folder(id: p) {
            names.append(pf.name); parent = pf.parentID
        }
        return names.reversed().joined(separator: " › ")
    }

    @discardableResult
    func saveFolder(_ f: LibraryFolder) -> LibraryFolder {
        if let i = folderRecords.firstIndex(where: { $0.id == f.id }) { folderRecords[i] = f } else { folderRecords.append(f) }
        saveFolders()
        return f
    }

    /// Supprime le dossier ; son contenu remonte d'un niveau (rien n'est perdu).
    func deleteFolder(_ id: UUID) {
        guard let f = folder(id: id) else { return }
        for i in folderRecords.indices where folderRecords[i].parentID == id { folderRecords[i].parentID = f.parentID }
        for i in documents.indices where documents[i].folderID == id {
            setDocumentFolder(f.parentID, at: i)
            persist(i)
        }
        folderRecords.removeAll { $0.id == id }
        saveFolders()
    }

    func moveDocument(_ docID: UUID, to folderID: UUID?) {
        guard let i = index(docID), !folderIsTrashed(folderID), !folderIsTrashed(documents[i].folderID) else { return }
        setDocumentFolder(folderID, at: i)
        persist(i)
    }

    func moveFolder(_ id: UUID, to parent: UUID?) {
        guard id != parent, !folderIsTrashed(id), !folderIsTrashed(parent),
              let i = folderRecords.firstIndex(where: { $0.id == id }) else { return }
        // Un cycle issu d'anciennes métadonnées ne doit pas bloquer le thread principal.
        let parents = Dictionary(folderRecords.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        guard FolderHierarchy.canMove(id, to: parent, parent: { parents[$0]?.parentID }) else { return }
        folderRecords[i].parentID = parent
        saveFolders()
    }

}
