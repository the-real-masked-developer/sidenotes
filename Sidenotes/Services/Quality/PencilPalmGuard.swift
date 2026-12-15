import Foundation

/// RG-175 : une main posée sur la page pendant l'écriture au Pencil ne doit
/// jamais déplacer une diapo (ni ouvrir le menu Coller). L'appui long au doigt
/// n'est accepté que si le Pencil n'est pas sur l'écran et a été relevé depuis
/// assez longtemps : entre deux traits, la paume reste posée et immobile.
/// Une diapo déjà tenue est rendue à sa place exacte dès que le Pencil touche
/// (voir `NotebookCanvas.Coordinator.cancelHeldObjectForPencil`).
/// Sans Pencil (iPhone, doigt seul) : aucun changement.
enum PencilPalmGuard {
    /// Délai après le relevé du Pencil pendant lequel un appui long au doigt
    /// est attribué à la paume.
    static let quietAfterLift: TimeInterval = 0.8

    /// `lastLift` et `now` : même horloge monotone (secondes).
    static func allowsFingerHold(pencilInContact: Bool, lastLift: TimeInterval?, now: TimeInterval) -> Bool {
        guard !pencilInContact else { return false }
        guard let lastLift, lastLift.isFinite, now.isFinite else { return true }
        let elapsed = now - lastLift
        // Horloge incohérente : prudence ; le prochain relevé la remet à jour.
        guard elapsed >= 0 else { return false }
        return elapsed >= quietAfterLift
    }
}
