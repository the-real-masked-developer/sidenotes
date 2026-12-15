import CoreGraphics

/// RG-174 : fournisseur CoreGraphics adossé à une mémoire possédée par un
/// objet Swift (buffer Metal partagé du pool). Le propriétaire est retenu
/// jusqu'à ce que le système libère l'image, puis rendu exactement une fois.
///
/// Le système appelle `releaseData` sur N'IMPORTE QUEL fil : RenderBox
/// détruit ses listes d'affichage en arrière-plan. Ce rappel doit donc être
/// formé hors de tout acteur. Écrit dans une méthode `@MainActor`, Swift 6
/// l'isole au fil principal et le vérifie à l'exécution : plantage
/// EXC_BREAKPOINT dès qu'une image Metal est libérée hors du fil principal
/// (rapport v1.0.353). Le libérateur (`MetalBufferPool.Allocation`) est
/// protégé par verrou et accepte d'être relâché depuis n'importe quel fil.
///
/// `scripts/test_source_guards.py` refuse tout autre `CGDataProvider` à
/// rappel dans l'app : passer par cette fonction.
enum RetainedImageProvider {
    nonisolated static func make(owner: AnyObject, bytes: UnsafeRawPointer, size: Int) -> CGDataProvider? {
        guard size > 0 else { return nil }
        let retained = Unmanaged.passRetained(owner)
        guard let provider = CGDataProvider(dataInfo: retained.toOpaque(), data: bytes, size: size,
                                            releaseData: { info, _, _ in
            guard let info else { return }
            Unmanaged<AnyObject>.fromOpaque(info).release()
        }) else {
            retained.release()
            return nil
        }
        return provider
    }
}
