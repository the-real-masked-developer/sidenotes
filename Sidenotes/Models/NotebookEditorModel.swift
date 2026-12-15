import SwiftUI
import PencilKit
import UniformTypeIdentifiers
import Observation


/// Carnet ouvert : toutes les pages empilées verticalement sur une seule toile d'encre.
/// L'encre est stockée par page sur disque ; ici elle est fusionnée en coordonnées « carnet ».
@MainActor @Observable
final class NotebookEditorModel {
    let docID: UUID
    @ObservationIgnored let store: LibraryStore
    let observationOwner = UUID()
    private var observationEpoch = 0
    @ObservationIgnored private var observationsSuspended = false
    static let gap: CGFloat = 28

    // Mise en page : seule la façade de lecture est exposée au reste de l'éditeur.
    let layout = EditorLayoutController(gap: NotebookEditorModel.gap, minimumSize: CGSize(width: PageMetrics.width, height: PageMetrics.minHeight))
    var pageIDs: [UUID] { layout.pageIDs }
    var origins: [CGPoint] { layout.geometry.origins }
    var widths: [CGFloat] { layout.geometry.widths }
    var heights: [CGFloat] { layout.geometry.heights }
    var totalSize: CGSize { layout.geometry.totalSize }
    var layoutHorizontal: Bool { layout.geometry.horizontal }
    var pullProgress: CGFloat = 0
    var layoutRevision: Int { layout.revision }
    var currentPage: Int { layout.currentPage }
    var scrollRequest: (index: Int, token: Int, page: UUID)? { layout.scrollRequest }

    // Encre et zones de texte
    /// Encre de chaque page, en coordonnées de page (une toile PencilKit par page).
    let inkState = EditorInkController()
    var inks: [UUID: PKDrawing] {
        get { inkState.drawings }
        set { inkState.replaceAll(newValue) }
    }
    func drawing(on page: UUID) -> PKDrawing? { inkState.drawing(on: page) }
    func inkPageRevision(_ page: UUID) -> String { inkState.pageRevision(page) }
    func setDrawing(_ drawing: PKDrawing?, on page: UUID) { inkState.set(drawing, on: page) }
    var drawingRevision: Int {
        get { inkState.drawingRevision }
        set { inkState.drawingRevision = newValue }
    }
    var inkVersion: Int {
        get { inkState.inkVersion }
        set { inkState.inkVersion = newValue }
    }
    private let boxObjects = EditorPageItems<TextBox>()
    var textBoxes: [UUID: [TextBox]] {
        get { boxObjects.all }
        set {
            let changed = boxObjects.replace(newValue)
            for id in changed { persistence.markChanged(id) }
        }
    }
    func boxesOnPage(_ page: UUID) -> [TextBox]? { boxObjects.value(for: page) }
    func setBoxes(_ value: [TextBox]?, on page: UUID) {
        if boxObjects.set(value, on: page) { persistence.markChanged(page) }
    }
    func box(_ id: UUID, on page: UUID) -> TextBox? { boxObjects.object(id, on: page) }
    func boxPages(_ id: UUID) -> Set<UUID> { boxObjects.pages(for: id) }
    func updateBox(_ id: UUID, on page: UUID, _ change: (inout TextBox) -> Void) {
        if boxObjects.update(id, on: page, change) { persistence.markChanged(page) }
    }
    private let imageObjects = EditorPageItems<PageImage>()
    var pageImages: [UUID: [PageImage]] {
        get { imageObjects.all }
        set {
            let changed = imageObjects.replace(newValue)
            for id in changed { persistence.markChanged(id) }
        }
    }
    func imagesOnPage(_ page: UUID) -> [PageImage]? { imageObjects.value(for: page) }
    func setImages(_ value: [PageImage]?, on page: UUID) {
        if imageObjects.set(value, on: page) { persistence.markChanged(page) }
    }
    private let photoObjects = EditorPageItems<SlidePhoto>()
    var pagePhotos: [UUID: [SlidePhoto]] {
        get { photoObjects.all }
        set {
            let changed = photoObjects.replace(newValue)
            for id in changed { persistence.markChanged(id) }
        }
    }
    func photosOnPage(_ page: UUID) -> [SlidePhoto]? { photoObjects.value(for: page) }
    func setPhotos(_ value: [SlidePhoto]?, on page: UUID) {
        if photoObjects.set(value, on: page) { persistence.markChanged(page) }
    }
    func photo(_ id: UUID, on page: UUID) -> SlidePhoto? { photoObjects.object(id, on: page) }
    func photoPages(_ id: UUID) -> Set<UUID> { photoObjects.pages(for: id) }
    func updatePlacedPhoto(_ id: UUID, on page: UUID, _ change: (inout SlidePhoto) -> Void) {
        if photoObjects.update(id, on: page, change) { persistence.markChanged(page) }
    }
    func retainPageObjectObservers(_ pages: Set<UUID>) {
        selectionState.retainPages(pages)
        captionRevisions.retainPages(pages)
        boxObjects.retainPages(pages); imageObjects.retainPages(pages); photoObjects.retainPages(pages)
        tableObjects.retainPages(pages)
        selectionState.retainBoxObservers(Set(textBoxes.values.flatMap { $0.map(\.id) }))
        captureState.retainPhotoObservers(Set(pagePhotos.values.flatMap { $0.map(\.id) }))
        tableFocus.retainKeys(Set(pages.flatMap { tables($0).map(\.id) }))
    }
    var pendingOCR: Set<UUID> {
        get { captureState.pendingOCR }
        set { captureState.pendingOCR = newValue }
    }
    var pendingNotes: Set<UUID> { captureState.pendingNotes }
    var aiPanelPhotoID: UUID?                 // filtre d'inspecteur indépendant de la sélection d'objets
    var aiPanelVisibilityOverride: Bool?      // nil = défaut du mode ; état transitoire, jamais sauvegardé
    var photoRequest: PhotoRequest?            // action demandée depuis la barre de la photo
    var toast: String?

    enum PhotoRequest: Identifiable {
        case crop(UUID), editText(UUID), ai(UUID)
        var id: String {
            switch self {
            case .crop(let i): return "crop\(i)"
            case .editText(let i): return "text\(i)"
            case .ai(let i): return "ai\(i)"
            }
        }
    }
    var selection: Selection? {
        get { selectionState.selection }
        set {
            if let previous = selectionState.selection { persistence.markChanged(previous.pageID) }
            if let next = newValue { persistence.markChanged(next.pageID) }
            selectionState.selection = newValue
        }
    }
    func selection(on page: UUID) -> Selection? { selectionState.selection(on: page) }

    var selectedBoxID: UUID? {
        get { selectionState.selectedBoxID }
        set { selectionState.selectedBoxID = newValue }
    }
    var focusBoxID: UUID? {
        get { selectionState.focusBoxID }
        set { selectionState.focusBoxID = newValue }
    }
    func selectedBoxID(on page: UUID) -> UUID? {
        selectionState.selectedBoxID(in: (boxesOnPage(page) ?? []).map(\.id))
    }
    func focusBoxID(on page: UUID) -> UUID? {
        selectionState.focusBoxID(in: (boxesOnPage(page) ?? []).map(\.id))
    }
    func setSelectedBoxID(_ id: UUID?, on page: UUID) {
        if let id {
            guard let b = box(id, on: page) else { return }
            // RG-176 : une ancienne zone de l'IA (markdown) devient du texte normal dès qu'on la touche pour écrire.
            if b.ai == true { updateBox(id, on: page) { $0.convertAIMarkdownToPlainText() } }
            selectedBoxID = id
        }
        else if selectedBoxID(on: page) != nil { selectedBoxID = nil }
    }
    func setFocusBoxID(_ id: UUID?, on page: UUID) {
        if let id { if box(id, on: page) != nil { focusBoxID = id } }
        else if focusBoxID(on: page) != nil { focusBoxID = nil }
    }

    // Outils : le composant de préférences possède l'état et ses migrations.
    let toolPreferences = EditorToolPreferences(defaultFingerDrawing: UIDevice.current.userInterfaceIdiom == .phone || Platform.isMac)

    // Outils (préférences mémorisées)
    var tool: EditorTool = .pen {
        didSet {
            if captionEdit != nil { endCaptionEdit() }
            if tool != .text {
                flushPendingRichEdit?()
                richFocus = nil
                deselectBox()
                if activeRichPage != nil { activeTextView?.resignFirstResponder(); activeRichPage = nil }
                flushRichText()
            }
            if tool != .lasso { finalizeSelection() }
            if oldValue != .eraser && tool != oldValue { previousTool = oldValue }
        }
    }
    @ObservationIgnored var previousTool: EditorTool = .pen
    @ObservationIgnored var keyboardPageTool = KeyboardPageToolState()
    var penStyle: PenStyle {
        get { toolPreferences.penStyle }
        set { toolPreferences.penStyle = newValue }
    }
    /// Stabilisation du trait (0 = brut, 1 = très lissé).
    var penStabilization: Double {
        get { toolPreferences.penStabilization }
        set { toolPreferences.penStabilization = newValue }
    }
    var highlighterStabilization: Double {
        get { toolPreferences.highlighterStabilization }
        set { toolPreferences.highlighterStabilization = newValue }
    }
    var highlighterStraight: Bool {
        get { toolPreferences.highlighterStraight }
        set { toolPreferences.highlighterStraight = newValue }
    }
    var highlighterOpacity: Double {
        get { toolPreferences.highlighterOpacity }
        set { toolPreferences.highlighterOpacity = newValue }
    }
    var lassoShape: LassoShape {
        get { toolPreferences.lassoShape }
        set { toolPreferences.lassoShape = newValue }
    }
    var lassoPath: [CGPoint] {
        get { selectionState.lassoPath }
        set { selectionState.lassoPath = newValue }
    }
    var lassoPageID: UUID? {
        get { selectionState.lassoPageID }
        set { selectionState.lassoPageID = newValue }
    }
    func lassoPath(on page: UUID) -> [CGPoint] { selectionState.lassoPath(on: page) }

    var keyboardFingerLasso: Bool {
        get { notebookMetadata?.keyboardFingerLasso ?? false }
        set { store.setKeyboardFingerLasso(newValue, for: docID) }
    }
    func fingerLasso(on page: UUID) -> Bool {
        keyboardFingerLasso && slide(page)?.isKeyboard == true
    }

    /// Tracé stabilisé en direct (sinon : tracé natif PencilKit, sans filtre).
    /// Moteur d'écriture maison (stabilisation activée) : stylo bille et stylo plume.
    // #59 : les nouveaux gestes utilisent exclusivement GPen T ; les anciennes encres restent lisibles.
    let penEngine: PenEngineChoice = .gpenT
    var penEngineOn: Bool { penEngine != .native }
    var usesGPenT: Bool { tool == .pen || tool == .highlighter }
    var liveStabilization: Bool { usesGPenT }
    // Les quatre mines GPen T sont indépendantes pour chaque type de plume.
    static func gpenRange(_ style: PenStyle) -> ClosedRange<CGFloat> { EditorToolPreferences.gpenRange(style) }
    static func gpenDefaults(_ style: PenStyle) -> [CGFloat] { EditorToolPreferences.gpenDefaults(style) }
    var gpenWidths: [String: [CGFloat]] {
        get { toolPreferences.gpenWidths }
        set { toolPreferences.gpenWidths = newValue }
    }
    var activePenWidths: [CGFloat] {
        get { toolPreferences.activePenWidths }
        set { toolPreferences.activePenWidths = newValue }
    }
    /// « Lignes droites » pour les stylos (le surligneur a son propre interrupteur).
    var penStraight: Bool {
        get { toolPreferences.penStraight }
        set { toolPreferences.penStraight = newValue }
    }
    /// Réglages (Réglages › Pages › Écriture au stylet).
    static var pressureOn: Bool { UserDefaults.standard.object(forKey: "ink.pressure") as? Bool ?? true }
    static var tiltOn: Bool { UserDefaults.standard.object(forKey: "ink.tilt") as? Bool ?? true }
    var pressureCurve: PressureCurve { PressureCurve(notebookMetadata?.pressureCurve) }
    func setPressureCurve(_ curve: PressureCurve) {
        saveNow()
        store.setPressureCurve(curve, for: docID)
    }

    /// Lissage appliqué par le moteur maison (0 = aucun).
    var engineSmoothing: Double { toolPreferences.smoothing(for: tool) }
    var engineStraight: Bool { toolPreferences.straight(for: tool) }
    var penColors: [String] {
        get { toolPreferences.penColors }
        set { toolPreferences.penColors = newValue }
    }
    var penColorIndex: Int {
        get { toolPreferences.penColorIndex }
        set { toolPreferences.penColorIndex = newValue }
    }
    /// Échelle commune à tous les stylos : épaisseur visible du trait, en points de page.
    /// 1,2 pt = écriture standard (stylo 0,5 mm) ; les pastilles vont de fin à très épais.
    static var standardPenWidths: [CGFloat] { EditorToolPreferences.standardPenWidths }
    static var standardHighlighterWidths: [CGFloat] { EditorToolPreferences.standardHighlighterWidths }
    var penWidths: [CGFloat] {
        get { toolPreferences.penWidths }
        set { toolPreferences.penWidths = newValue }
    }
    var penWidthIndex: Int {
        get { toolPreferences.penWidthIndex }
        set { toolPreferences.penWidthIndex = newValue }
    }
    var highlighterColors: [String] {
        get { toolPreferences.highlighterColors }
        set { toolPreferences.highlighterColors = newValue }
    }
    var highlighterColorIndex: Int {
        get { toolPreferences.highlighterColorIndex }
        set { toolPreferences.highlighterColorIndex = newValue }
    }
    var highlighterWidths: [CGFloat] {
        get { toolPreferences.highlighterWidths }
        set { toolPreferences.highlighterWidths = newValue }
    }
    var highlighterWidthIndex: Int {
        get { toolPreferences.highlighterWidthIndex }
        set { toolPreferences.highlighterWidthIndex = newValue }
    }
    var eraserPartial: Bool {
        get { toolPreferences.eraserPartial }
        set { toolPreferences.eraserPartial = newValue }
    }
    var eraserWidths: [CGFloat] {
        get { toolPreferences.eraserWidths }
        set { toolPreferences.eraserWidths = newValue }
    }

    /// Plage du curseur d'épaisseur pour chaque outil.
    var penWidthRange: ClosedRange<CGFloat> {
        // Même plage pour tous les stylos : de 0,1 pt à très épais (le moteur maison n'a pas les limites de PencilKit).
        Self.gpenRange(penStyle)
    }
    static let highlighterWidthRange: ClosedRange<CGFloat> = 1...80
    static let eraserWidthRange: ClosedRange<CGFloat> = 4...80
    var eraserWidthIndex: Int {
        get { toolPreferences.eraserWidthIndex }
        set { toolPreferences.eraserWidthIndex = newValue }
    }
    var shapeSnap: Bool {
        get { toolPreferences.shapeSnap }
        set { toolPreferences.shapeSnap = newValue }
    }
    var dashed = false
    var fingerDrawing: Bool {
        get { toolPreferences.fingerDrawing }
        set {
            toolPreferences.fingerDrawing = newValue
            if tool == .hand && !showHandTool { tool = .pen }
        }
    }
    var pencilSeen: Bool {
        get { toolPreferences.pencilSeen }
        set {
            toolPreferences.pencilSeen = newValue
            if tool == .hand && !showHandTool { tool = .pen }
        }
    }
    var showHandTool: Bool { toolPreferences.showHandTool }

    // Historique
    typealias Snapshot = EditorHistorySnapshot
    let history = EditorHistoryController(initial: Snapshot(inks: [:], rich: [:], boxes: [:], images: [:], photos: [:]),
                                          makeStep: EditorHistorySnapshot.step)
    var historyVersion: Int { history.revision }
    var canUndo: Bool { history.canUndo || typingPending }
    /// Frappe au clavier pas encore entrée dans l'historique (annulable quand même).
    var typingPending: Bool {
        get { richState.typingPending }
        set { richState.typingPending = newValue }
    }
    var canRedo: Bool { history.canRedo }

    // Caches détenus par un composant indépendant ; aucune copie de l'état du carnet.
    let mediaCache = EditorMediaCache()

    func invalidateThumbnails() {
        inkVersion += 1
        mediaCache.invalidateAll()
    }
    let persistence = EditorPersistenceController()
    @ObservationIgnored var inkGestureActive: (() -> Bool)?

    init(docID: UUID, store: LibraryStore) {
        self.docID = docID
        self.store = store
        store.beginEditorObservations(docID, owner: observationOwner)
        inkState.onMutation = { [weak self] page in
            guard let self else { return }
            if let page { self.persistence.markChanged(page) }
            else { self.persistence.markAllChanged() }
        }
        // Sur iPhone, le doigt écrit : on ouvre le carnet en mode « Naviguer » pour pouvoir défiler sans gribouiller.
        if UIDevice.current.userInterfaceIdiom == .phone && showHandTool { tool = .hand }
        if tool == .hand && !showHandTool { tool = .pen }
        store.repairKeyboardPages(docID)
        typingStyle = notebookTypingStyle
        reload(keepInk: false)
    }

    var document: ScanDocument? {
        _ = observationEpoch
        return store.editorDocument(docID, owner: observationOwner)
    }
    var notebookMetadata: NotebookEditorMetadata? {
        _ = observationEpoch
        return store.editorMetadata(docID, owner: observationOwner)
    }
    func resumeEditorObservations() {
        guard observationsSuspended else { return }
        store.beginEditorObservations(docID, owner: observationOwner)
        observationsSuspended = false
        observationEpoch &+= 1
    }
    func suspendEditorObservations() {
        observationsSuspended = true
        store.endEditorObservations(docID, owner: observationOwner)
    }
    var inkReadBlocked: Bool { store.hasInkReadIssue(for: docID) }

    func retryInkRead() {
        guard inkReadBlocked, !store.hasPendingWrites(for: docID) else { return }
        store.prepare(docID)
        store.refresh(docID)
        reload(keepInk: false)
    }
    func slide(_ id: UUID) -> Slide? {
        _ = observationEpoch
        return store.slide(id, in: docID, hint: layout.lookupHint(for: id), owner: observationOwner)
    }

    func indexOfPage(_ id: UUID) -> Int? { layout.index(of: id) }
    /// Fichier PDF d'une page importée d'un PDF (une page), ouvert une fois (cache).
    /// Couverture en PDF vectoriel (dessinée en tuiles nettes, comme une page PDF importée).
    func coverDocument(_ id: UUID) -> CGPDFDocument? {
        guard let s = slide(id), s.isCover,
              let doc = store.pagePresentation(docID, cover: true, owner: observationOwner) else { return nil }
        var info = CoverInfo(title: doc.title, colorHex: doc.coverHex ?? "#5856D6", date: doc.createdAt)
        info.font = doc.coverFont
        info.style = doc.coverStyle
        info.label = doc.coverLabel
        return CoverPDF.document(for: info, tone: PaperSpec.of(s, in: doc).tone)
    }

    func pdfDocument(_ id: UUID) -> CGPDFDocument? {
        guard let s = slide(id), s.isPDF else { return nil }
        return PDFPageCache.document(store.paths.pdfPage(docID, s.id))
    }
    /// Octets dédiés à la génération de tuiles visible, hors cache CGPDFDocument
    /// de présentation. Le fichier importé est une page PDF immuable.
    func pdfTileDrawing(_ id: UUID, document: CGPDFDocument) -> PDFTileDrawing? {
        guard let s = slide(id) else { return nil }
        if s.isCover { return CoverPDF.tileDrawing(for: document) }
        guard s.isPDF, let data = try? Data(contentsOf: store.paths.pdfPage(docID, s.id),
                                            options: .mappedIfSafe) else { return nil }
        return PDFTileDrawing(data: data)
    }
    var currentPageID: UUID? { pageIDs.indices.contains(currentPage) ? pageIDs[currentPage] : nil }


    // MARK: État des domaines (identité observable conservée)
    /// Doigt posé sur un objet sélectionné (le déplacer, le redimensionner) : le carnet ne défile pas pendant ce temps.
    var objectDragging: Bool {
        get { selectionState.objectDragging }
        set { selectionState.objectDragging = newValue }
    }
    var onObjectDrag: ((Bool) -> Void)? {
        get { selectionState.onObjectDrag }
        set { selectionState.onObjectDrag = newValue }
    }
    struct CaptionEdit: Equatable { var photo: UUID; var page: UUID; var point: CGPoint }
    /// Texte reconnu en cours de modification, directement sur la page (pas de fenêtre).
    @ObservationIgnored private var captionEditStorage: CaptionEdit?
    @ObservationIgnored private let captionRevisions = PageObservationRevisions()
    var captionEdit: CaptionEdit? {
        get { access(keyPath: \.captionEdit); return captionEditStorage }
        set {
            guard captionEditStorage != newValue else { return }
            withMutation(keyPath: \.captionEdit) {
                let previous = captionEditStorage?.page
                captionEditStorage = newValue
                if let previous { captionRevisions.invalidate(previous) }
                if let next = newValue?.page, next != previous { captionRevisions.invalidate(next) }
            }
        }
    }

    func captionEdit(on page: UUID) -> CaptionEdit? {
        _ = captionRevisions.key(for: page)
        return captionEditStorage?.page == page ? captionEditStorage : nil
    }

    /// Tableaux en cours de modification (enregistrés peu après la dernière frappe).
    @ObservationIgnored var tableSaveTask: Task<Void, Never>?
    private let tableObjects = EditorPageItems<PageTable>()
    var tableDrafts: [UUID: [PageTable]] {
        get { tableObjects.all }
        set { tableObjects.replace(newValue) }
    }
    func draftTablesOnPage(_ page: UUID) -> [PageTable]? { tableObjects.value(for: page) }
    func hasTableDraft(on page: UUID) -> Bool { tableObjects.hasValue(for: page) }
    func setTableDraft(_ value: [PageTable]?, on page: UUID) { tableObjects.set(value, on: page) }
    func draftTable(_ id: UUID, on page: UUID) -> PageTable? { tableObjects.object(id, on: page) }
    func updateDraftTable(_ id: UUID, on page: UUID, _ change: (inout PageTable) -> Void) -> Bool {
        tableObjects.update(id, on: page, change)
    }
    struct CellRef: Hashable { var table: UUID; var row: Int; var column: Int }
    @ObservationIgnored private let tableFocus = EditorScopedFocus<CellRef>(key: { $0.table })
    var focusTableCell: CellRef? {
        get { tableFocus.current }
        set { tableFocus.set(newValue) }
    }
    func focusTableCell(on page: UUID) -> CellRef? {
        tables(page).compactMap { tableFocus.value(for: $0.id) }.first
    }
    func consumeTableFocus(_ ref: CellRef, on page: UUID) -> Bool {
        guard focusTableCell == ref, focusTableCell(on: page) == ref else { return false }
        focusTableCell = nil
        return true
    }

    /// Page copiée (pour la coller ensuite, dans ce carnet ou un autre).
    static var pageClipboard: (doc: UUID, page: UUID)?

    /// Palette d'origine des couleurs rapides (intégrée ou personnelle).
    var penPaletteID: UUID? {
        get { toolPreferences.penPaletteID }
        set { toolPreferences.penPaletteID = newValue }
    }
    var highlighterPaletteID: UUID? {
        get { toolPreferences.highlighterPaletteID }
        set { toolPreferences.highlighterPaletteID = newValue }
    }

    typealias RichFocus = EditorRichFocus
    let richState = EditorRichTextController()
    var richCache: [UUID: NSAttributedString] { richState.cachedTexts }
    func richPageRevision(_ id: UUID) -> String { richState.pageKey(id) }
    var richDirty: Set<UUID> { richState.dirtyPages }
    var activeTextView: UITextView? {
        get { richState.activeTextView }
        set { richState.activeTextView = newValue }
    }
    var richVersion: Int {
        get { richState.richVersion }
        set { richState.richVersion = newValue }
    }
    /// Change quand annuler / rétablir remplace le texte clavier (même pendant la frappe).
    var richReloadToken: Int {
        get { richState.richReloadToken }
        set { richState.richReloadToken = newValue }
    }
    var activeRichPage: UUID? {
        get { richState.activeRichPage }
        set { richState.activeRichPage = newValue }
    }
    var typingStyle: RichStyle {
        get { richState.typingStyle }
        set { richState.typingStyle = newValue }
    }
    var insertionStyle: RichStyle? {
        get { richState.insertionStyle }
        set { richState.insertionStyle = newValue }
    }
    var applyingTypingStyle: Bool {
        get { richState.applyingTypingStyle }
        set { richState.applyingTypingStyle = newValue }
    }

    var richFocus: RichFocus? {
        get { richState.richFocus }
        set { richState.richFocus = newValue }
    }
    func richFocus(on page: UUID) -> RichFocus? { richState.focus(on: page) }
    var flushPendingRichEdit: (() -> Void)? {
        get { richState.flushPendingRichEdit }
        set { richState.flushPendingRichEdit = newValue }
    }

    /// Retrait affiché momentanément en transparence pendant le réglage des marges.
    var marginGuide: CGFloat? {
        get { richState.marginGuide }
        set { richState.marginGuide = newValue }
    }
    var marginDrafts: [UUID: CGFloat?] {
        get { richState.marginDrafts }
        set { richState.marginDrafts = newValue }
    }

    /// Échelle d'affichage des pages (les pastilles d'épaisseur montrent la vraie taille du trait).
    var viewZoom: CGFloat = 1

    enum TOCKind { case simple, detailed, numbered }

    /// Autres appareils ayant ce carnet ouvert en ce moment.
    let syncSession = EditorSyncController()
    var othersEditing: [String] { syncSession.othersEditing }

    /// Vérifie régulièrement les changements faits sur l'autre appareil et les intègre en direct.


    var tapUndo: Bool = NotebookEditorModel.tapUndoEnabled { didSet { Self.tapUndoEnabled = tapUndo } }

    typealias Selection = EditorSelection
    let selectionState = EditorSelectionController()

    /// Le cadre d'aperçu seul bouge pendant le maintien. L'objet et ses métadonnées
    /// ne sont transformés qu'au relâchement, via la sélection existante.
    var directDragPreview: CGRect? {
        get { selectionState.directDragPreview }
        set { selectionState.directDragPreview = newValue }
    }

    /// Contenu copié : tout ce qu'il faut pour le recoller ailleurs (autre page, autre carnet), fichiers compris.
    struct ClipPayload: Codable {
        var version = 1
        var bounds: CGRect
        var drawing: Data?
        var boxes: [TextBox] = []
        var images: [PageImage] = []
        var photos: [SlidePhoto] = []
        var tables: [PageTable] = []
        var files: [String: Data] = [:]        // « <id>-img », « <id>-photo », « <id>-photo-original »
        func validateMedia() throws {
            guard [1,2].contains(version), version == 2 || !photos.contains(where: { $0.retainedMediaIDs.count > 1 || $0.captureComposite == true }) else {
                throw CocoaError(.fileReadUnsupportedScheme)
            }
            let required = images.map { "\($0.id.uuidString)-img" }
                + photos.flatMap { photo in photo.retainedMediaIDs.flatMap { ["\($0.uuidString)-photo", "\($0.uuidString)-photo-original"] } }
            try SyncIO.validateClipMedia(files, required: required)
        }
    }
    static let clipType = "com.monnom.sidenotes.clip"
    /// Sur l'iPhone / l'iPad : demande d'un autre appareil (bandeau « Prendre la photo »).
    var pendingCaptureRequest: CaptureRequest? {
        get { captureState.pendingCaptureRequest }
        set { captureState.pendingCaptureRequest = newValue }
    }
    /// Sur le Mac : demande envoyée, en attente de la photo.
    var waitingCapture: CaptureRequest? {
        get { captureState.waitingCapture }
        set { captureState.waitingCapture = newValue }
    }
    /// Sur le Mac : la photo demandée vient d'arriver (la fenêtre d'attente se ferme).
    var receivedCaptureToken: Int {
        get { captureState.receivedCaptureToken }
        set { captureState.receivedCaptureToken = newValue }
    }

    enum LectureLayout: String, CaseIterable, Identifiable {
        case stack, side
        var id: String { rawValue }
        var label: String { self == .stack ? "Photo au-dessus" : "Photo à gauche, texte à droite" }
    }

    /// Une diapo vient d'arriver de l'autre appareil (mode cours) : indice de sa page, pour « Voir ».
    var newSlideBanner: Int? {
        get { captureState.newSlideBanner }
        set { captureState.newSlideBanner = newValue }
    }

    /// Cadres réservés par une photo en cours de traitement : deux photos rapprochées ne visent jamais le même cadre.
    let captureState = EditorCaptureController()
    var reservedSlots: [UUID: Set<Int>] { captureState.reservedSlots }

    /// Emplacements en ordre de lecture, indépendants des objets de notes.
    struct LectureSlotAddress: Equatable {
        let page: UUID
        let slot: Int
    }

    var chatBusy: Set<UUID> { captureState.chatBusy }

    static let chatSystem = """
    Tu es l'assistant pédagogique de Sidenotes. Un étudiant suit un cours et te pose une question sur la diapo \
    affichée. Réponds en français, clairement et simplement, en t'appuyant d'abord sur le contenu de la diapo. \
    Sois concis (moins de 150 mots, sauf si on te demande plus). Mets les mots-clés en **gras**. \
    Si la diapo ne permet pas de répondre, dis-le puis réponds avec tes connaissances.
    """

    typealias CompanionNudge = EditorCompanionNudge
    /// Bulle du compagnon (nil : pas de bulle).
    var companionNudge: CompanionNudge? {
        get { captureState.companionNudge }
        set { captureState.companionNudge = newValue }
    }
    /// Dernière diapo ajoutée (prise, lue depuis la galerie, reçue de l'autre appareil) : ses options sont chez le compagnon.
    var companionPhoto: UUID? {
        get { captureState.companionPhoto }
        set { captureState.companionPhoto = newValue }
    }

    /// Mise en page des diapos : « sur la page affichée » (défaut), « sous le contenu, sinon nouvelle page » ou « une par page ».
    static let layoutKey = "slideLayout"

}
