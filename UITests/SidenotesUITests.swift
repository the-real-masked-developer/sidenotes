import XCTest

/// Tests de l'interface sur un iPad simulé (GitHub Actions). Ils jouent les tests de `docs/TESTS.md`
/// qui n'ont pas besoin d'Apple Pencil, de caméra, d'iCloud ni de deux appareils, et prennent des captures d'écran.
/// Chaque test porte l'identifiant du test correspondant dans `docs/TESTS.md`.
final class SidenotesUITests: XCTestCase {
    private var app: XCUIApplication!
    override func setUpWithError() throws {
        continueAfterFailure = false
        // Baseline CI-02 : attendre le repos de SpringBoard avant chaque lancement.
        XCUIDevice.shared.appearance = .light
        app = XCUIApplication()
        // -SidenotesBenchSeconds : phases de 4 s pour la mesure automatique (sans effet ailleurs).
        app.launchArguments += ["-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR", "-SidenotesSampleSlides",
                                "-SidenotesBenchSeconds", "4"]
        app.launch()
        passSetup()
    }

    // MARK: Outils

    /// Premier lancement : on garde la bibliothèque dans l'app (pas d'explorateur de fichiers dans les tests).
    private func passSetup() {
        let setupLabel = "Plus tard : garder dans l'app"
        let homeLabel = "Nouveau carnet"
        // isHittable vérifie déjà l'existence. Une requête combinée évite
        // les quatre instantanés AX séquentiels de l'ancienne condition.
        // LibraryView masque l'accueil à AX pendant la configuration.
        let ready = app.buttons.matching(NSPredicate(format: "label == %@ OR label == %@",
                                                       setupLabel, homeLabel)).firstMatch
        guard waitUntil(60, { ready.isHittable }) else {
            shot("setup-accueil-inaccessible")
            XCTFail("L'accueil ou la configuration doit être accessible au toucher après lancement")
            return
        }
        let label = ready.label
        if label == setupLabel {
            ready.tap()
            let home = app.buttons[homeLabel].firstMatch
            guard waitUntil(60, { home.isHittable }) else {
                shot("setup-accueil-apres-configuration-inaccessible")
                XCTFail("L'accueil est accessible après la configuration")
                return
            }
            XCTAssertFalse(app.buttons[setupLabel].exists, "La configuration est fermée")
        } else {
            XCTAssertEqual(label, homeLabel, "L'accueil est accessible au toucher")
        }
    }

    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    private func unique(_ base: String) -> String { "\(base) \(Int.random(in: 1000...9999))" }

    private func notebook(_ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
    }

    @discardableResult
    private func createNotebook(_ title: String, keyboard: Bool = false, cover: Bool = false) -> Bool {
        let create = app.buttons["Nouveau carnet"].firstMatch
        create.tap()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 8), "La fenêtre Nouveau carnet s'ouvre")
        field.tap()
        field.typeText(title)
        if !cover {
            // Ne pas dessiner par erreur sur une couverture si l'élément AX tarde à apparaître.
            let sw = app.switches["Page de couverture"].firstMatch
            guard sw.waitForExistence(timeout: 15) else {
                XCTFail("Interrupteur de couverture absent")
                return false
            }
            setSwitch(sw, on: false, "Sans page de couverture")
        }
        if keyboard {
            let tile = app.buttons["Écriture clavier"].firstMatch
            XCTAssertTrue(tile.waitForExistence(timeout: 5))
            tile.tap()
        }
        app.buttons["Créer"].tap()
        return app.buttons["Plus d'options"].waitForExistence(timeout: 15)
    }

    private func goHome() {
        app.buttons["Accueil"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Nouveau carnet"].firstMatch.waitForExistence(timeout: 10), "Retour à l'accueil")
    }

    private func openMore() {
        app.buttons["Plus d'options"].tap()
    }

    /// Attend qu'un élément disparaisse (au lieu d'une pause fixe).
    private func waitUntilGone(_ element: XCUIElement, timeout: TimeInterval) -> Bool {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter.wait(for: [gone], timeout: timeout) == .completed
    }

    /// Le tap doit réellement obtenir le focus, même avec un clavier matériel.
    private func focusKeyboardEditor(_ editor: XCUIElement) {
        let focused = app.textViews.matching(identifier: "keyboard.editor")
            .matching(NSPredicate(format: "hasKeyboardFocus == true")).firstMatch
        editor.tap()
        if waitUntil(3, { focused.exists }) { return }
        // Un champ très grand peut avoir son centre sous un autre plan.
        // Retoucher une zone visible du même champ, jamais injecter le focus.
        let visible = editor.frame.intersection(app.frame)
        if !visible.isNull && !visible.isEmpty {
            let origin = app.frame.origin
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: visible.midX - origin.x,
                                     dy: visible.minY + visible.height * 0.35 - origin.y)).tap()
        }
        if waitUntil(8, { focused.exists }) { return }
        // CI-10 : sur une machine lente, un toucher peut se perdre : un dernier toucher du champ.
        editor.tap()
        if !waitUntil(12, { focused.exists }) {
            shot("keyboard-focus-absent")
            XCTFail("Le toucher du champ clavier doit obtenir le focus natif")
        }
    }

    /// Attend qu'une condition soit vraie (au lieu d'une pause fixe) ; renvoie faux après `timeout`.
    @discardableResult
    private func waitUntil(_ timeout: TimeInterval, _ condition: @escaping () -> Bool) -> Bool {
        let met = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in condition() }, object: nil)
        return XCTWaiter.wait(for: [met], timeout: timeout) == .completed
    }

    /// Met un interrupteur dans l'état voulu et le vérifie. D'abord le toucher habituel (sur l'élément) ; s'il n'a pas
    /// basculé (toucher tombé sur le libellé : carnet créé avec couverture par erreur, CI-03), toucher le bouton
    /// lui-même. Jusqu'à 3 essais ; aucune lecture si l'interrupteur a disparu.
    private func setSwitch(_ sw: XCUIElement, on: Bool, _ message: String) {
        let want = on ? "1" : "0"
        func state() -> String? { sw.exists ? sw.value as? String : nil }
        for attempt in 0..<3 where sw.exists && state() != want {
            let knob = sw.switches.firstMatch
            if attempt > 0, knob.exists { knob.tap() } else { sw.tap() }
            waitUntil(2) { state() == want }
        }
        XCTAssertEqual(state(), want, message)
    }

    // MARK: Accueil

    /// ACC-01, ACC-02, RG-01 : un toucher ouvre le carnet (et non la sélection multiple).
    func testTapOpensNotebook() {
        let title = unique("Ouvrir")
        XCTAssertTrue(createNotebook(title), "Le carnet créé s'ouvre")
        shot("carnet-vide")
        goHome()
        shot("accueil")
        notebook(title).tap()
        XCTAssertTrue(app.buttons["Plus d'options"].waitForExistence(timeout: 10), "RG-01 : un toucher ouvre le carnet")
        XCTAssertFalse(app.buttons["Tout"].exists, "RG-01 : pas de sélection multiple")
    }

    /// ACC-07 : maintenir un carnet = sélection multiple, sans l'ouvrir.
    func testLongPressSelects() {
        let title = unique("Maintenir")
        XCTAssertTrue(createNotebook(title))
        goHome()
        notebook(title).press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Tout"].waitForExistence(timeout: 5), "ACC-07 : sélection multiple")
        XCTAssertFalse(app.buttons["Plus d'options"].exists, "ACC-07 : le carnet ne s'ouvre pas")
        shot("accueil-selection")
        app.buttons["Terminer la sélection"].firstMatch.tap()
        XCTAssertTrue(waitUntilGone(app.buttons["Tout"].firstMatch, timeout: 5), "RG-167 : Terminer quitte la sélection")
        checkFolderLongPressAndSettings()
    }

    /// ACC-03, ACC-04, RG-02 : le menu ⋯ s'ouvre et reste ouvert ; favori.
    func testItemMenuAndFavorite() {
        let title = unique("Menu")
        XCTAssertTrue(createNotebook(title))
        goHome()
        let cover = notebook(title)
        XCTAssertTrue(cover.waitForExistence(timeout: 5))
        let options = app.buttons.matching(NSPredicate(format: "label == 'Options'")).allElementsBoundByIndex
            .first { $0.frame.intersects(cover.frame) }
        XCTAssertNotNil(options, "Bouton ⋯ sur la couverture")
        options?.tap()
        let fav = app.buttons["Ajouter aux favoris"]
        XCTAssertTrue(fav.waitForExistence(timeout: 5), "RG-02 : le menu reste ouvert")
        XCTAssertFalse(app.buttons["Tout"].exists, "RG-02 : pas de sélection multiple")
        shot("accueil-menu")
        fav.tap()
        XCTAssertTrue(app.staticTexts["Favoris"].waitForExistence(timeout: 5), "ACC-04 : rangée Favoris")
    }

    /// RG-166, RG-167, RG-168 : maintenir un dossier le soulève sans lancer la
    /// sélection multiple ; barre de sélection ; Réglages dans un dossier.
    /// Appelé à la fin d'ACC-07 (même groupe CI, aucun nouveau groupe).
    private func checkFolderLongPressAndSettings() {
        let name = unique("Dossier")
        app.buttons["Nouveau dossier"].firstMatch.tap()
        let field = app.textFields["folder.name"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 8))
        field.tap()
        field.typeText(name)
        app.buttons["OK"].firstMatch.tap()
        let tile = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 8), "Dossier créé")
        tile.press(forDuration: 1.2)
        XCTAssertFalse(app.buttons["Tout"].waitForExistence(timeout: 2), "RG-166 : pas de sélection multiple")
        let multi = app.buttons["Sélection multiple"].firstMatch
        XCTAssertTrue(multi.waitForExistence(timeout: 5))
        multi.tap()
        XCTAssertTrue(app.buttons["Tout"].waitForExistence(timeout: 5), "RG-167 : barre de sélection")
        tile.tap()
        XCTAssertTrue(app.buttons["Options du dossier"].waitForExistence(timeout: 5), "RG-167 : options d'un dossier seul")
        shot("bibliotheque-selection-dossier")
        app.buttons["Terminer la sélection"].firstMatch.tap()
        XCTAssertTrue(waitUntilGone(app.buttons["Tout"].firstMatch, timeout: 5))
        Thread.sleep(forTimeInterval: 0.6)                          // fin de la protection du toucher après appui long
        tile.tap()
        let settings = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Réglages'")).firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 8), "RG-168 : Réglages accessibles dans un dossier")
    }

    /// ACC-11, RG-09 : fenêtre Nouveau carnet lisible en mode sombre (capture à vérifier).
    func testNewNotebookSheetDarkMode() {
        XCUIDevice.shared.appearance = .dark
        defer { XCUIDevice.shared.appearance = .light }
        app.buttons["Nouveau carnet"].firstMatch.tap()
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 8))
        app.textFields.firstMatch.tap()
        app.textFields.firstMatch.typeText("Mode sombre")
        shot("nouveau-carnet-sombre")
        app.buttons["Annuler"].firstMatch.tap()
    }

    /// SYN-01 : un carnet créé est toujours là après avoir quitté l'app.
    func testPersistenceAfterRelaunch() {
        let title = unique("Persistance")
        XCTAssertTrue(createNotebook(title))
        goHome()
        app.terminate()
        app.launch()
        passSetup()
        XCTAssertTrue(notebook(title).waitForExistence(timeout: 10), "SYN-01 : le carnet est conservé")
    }

    // MARK: Pages clavier

    /// CLA-01, CLA-02, RG-05 : taper du texte ; « Titre » appliqué une seule fois, toujours reconnu.
    func testKeyboardPageTitleStyle() {
        XCTAssertTrue(createNotebook(unique("Clavier"), keyboard: true))
        let textTool = app.buttons["Texte"].firstMatch
        if !textTool.isSelected { textTool.tap() }
        let editor = app.textViews.matching(identifier: "keyboard.editor").firstMatch
        let found = editor.waitForExistence(timeout: 8)
        shot("page-clavier-ouverte")
        XCTAssertTrue(found, "Zone d'écriture clavier")
        focusKeyboardEditor(editor)
        app.typeText("Introduction au cours")
        let styles = app.buttons["keyboard.styles"]
        XCTAssertTrue(styles.waitForExistence(timeout: 5))
        for round in 1...3 {
            styles.tap()
            let title = app.buttons["style.title"]
            XCTAssertTrue(title.waitForExistence(timeout: 5), "Liste des styles (\(round))")
            title.tap()
            XCTAssertTrue(styles.waitForExistence(timeout: 5))
            XCTAssertEqual(styles.value as? String, "Titre", "RG-05 : le style reste « Titre » (\(round))")
        }
        shot("page-clavier-titre")
        XCTAssertTrue((editor.value as? String ?? "").contains("Introduction au cours"), "CLA-01 : texte tapé intact")
    }

    /// RG-13, CLA-01, CLA-05 : frappe rapide par rafales, avec des pauses qui déclenchent l'historique (0,6 s),
    /// l'enregistrement du texte (1 s) et l'enregistrement automatique (3 s) : aucune lettre perdue, aucun retour en arrière.
    func testKeyboardFastTypingNoRollback() {
        XCTAssertTrue(createNotebook(unique("Frappe"), keyboard: true))
        let textTool = app.buttons["Texte"].firstMatch
        if !textTool.isSelected { textTool.tap() }
        let editor = app.textViews.matching(identifier: "keyboard.editor").firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 8))
        focusKeyboardEditor(editor)
        let bursts = [
            "La cellule est l'unité de base du vivant. ",
            "Elle contient un noyau, des mitochondries et un réticulum. ",
            "Les protéines sont fabriquées par les ribosomes. ",
            "Fin du premier paragraphe."
        ]
        var typed = ""
        for (i, b) in bursts.enumerated() {
            app.typeText(b)
            typed += b
            Thread.sleep(forTimeInterval: i % 2 == 0 ? 1.5 : 4)        // pauses : historique, enregistrements
        }
        // Un changement de taille suivi d'une frappe ne doit pas revenir à la valeur précédente.
        let size = app.buttons["keyboard.size"].firstMatch
        XCTAssertTrue(size.waitForExistence(timeout: 5))
        size.tap()
        let preset = app.buttons["24"].firstMatch
        XCTAssertTrue(preset.waitForExistence(timeout: 5))
        preset.tap()
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.45)).tap()
        XCTAssertTrue(waitUntil(5) { (size.value as? String) == "24" }, "Taille explicitement choisie")
        let value = (editor.value as? String) ?? ""
        shot("page-clavier-frappe")
        XCTAssertEqual(value.replacingOccurrences(of: "\u{200B}", with: ""), typed, "RG-13 : texte intact après les enregistrements")
    }

    /// RG-13, CLA-05 : en grosse taille, le texte déborde sur la page suivante sans rien perdre.
    @MainActor
    func testKeyboardOverflowKeepsEverything() {
        XCTAssertTrue(createNotebook(unique("Débordement"), keyboard: true))
        let textTool = app.buttons["Texte"].firstMatch
        if !textTool.isSelected { textTool.tap() }
        let editor = app.textViews.matching(identifier: "keyboard.editor").firstMatch
        XCTAssertTrue(editor.waitForExistence(timeout: 8))
        focusKeyboardEditor(editor)
        let size = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Taille du texte'")).firstMatch
        XCTAssertTrue(size.waitForExistence(timeout: 5))
        size.tap()
        let big = app.buttons["64"].firstMatch
        XCTAssertTrue(big.waitForExistence(timeout: 5))
        big.tap()
        // Ferme le panneau en touchant la page (le coin bas-gauche, c'est le clavier à l'écran).
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        let hittable = NSPredicate(format: "isHittable == true")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: hittable, object: editor)], timeout: 5), .completed)
        focusKeyboardEditor(editor)
        let words = (1...30).map { "mot\($0)" }
        for chunk in stride(from: 0, to: words.count, by: 10) {
            // Le texte passe sur la page suivante et le curseur avec lui : on tape là où est le curseur.
            app.typeText(words[chunk..<min(chunk + 10, words.count)].joined(separator: " ") + " ")
            Thread.sleep(forTimeInterval: 2)
        }
        let expected = words.joined(separator: " ") + " "
        // Le report sur la page suivante se termine : on attend le texte complet (au plus 10 s) au lieu de 4 s fixes.
        // Lecture sur un instantané de l'écran : une zone recréée pendant le report ne fait pas échouer l'attente.
        let app = self.app!
        @MainActor func snapshotMatches() -> Bool {
            guard let root = try? app.snapshot() else { return false }
            var editors: [XCUIElementSnapshot] = []
            func walk(_ node: XCUIElementSnapshot) {
                if node.elementType == .textView && node.identifier == "keyboard.editor" { editors.append(node) }
                node.children.forEach(walk)
            }
            walk(root)
            let text = editors.sorted { $0.frame.minY < $1.frame.minY }
                .map { ($0.value as? String) ?? "" }.joined()
                .replacingOccurrences(of: "\u{200B}", with: "")
            return text == expected
        }
        let deadline = Date().addingTimeInterval(10)
        while !snapshotMatches(), Date() < deadline {
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        shot("page-clavier-debordement")
        let all = app.textViews.matching(identifier: "keyboard.editor").allElementsBoundByIndex
            .sorted { $0.frame.minY < $1.frame.minY }
            .map { ($0.value as? String) ?? "" }.joined()
            .replacingOccurrences(of: "\u{200B}", with: "")
        XCTAssertEqual(all, expected, "RG-13 : texte intégral, ordre et espaces conservés")
    }

    // MARK: Écriture, annuler, coller

    /// ANN-01 (partiel), STY-16 : écrire au doigt, annuler, rétablir.
    func testDrawUndoRedo() {
        XCTAssertTrue(createNotebook(unique("Dessin")))
        openMore()
        let finger = app.switches["Dessiner avec le doigt"]
        XCTAssertTrue(finger.waitForExistence(timeout: 5))
        setSwitch(finger, on: true, "Dessiner avec le doigt")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.95)).tap()       // ferme le panneau
        XCTAssertTrue(waitUntilGone(finger, timeout: 15), "Le panneau d'options ne doit plus intercepter le geste")
        let pen = app.buttons["Stylo"].firstMatch
        XCTAssertTrue(pen.waitForExistence(timeout: 8))
        if !pen.isSelected { pen.tap() }              // déjà choisi : le toucher ouvrirait ses options
        XCTAssertTrue(waitUntil(15) { pen.isSelected }, "Le stylo est actif avant de dessiner")
        let undo = app.buttons["editor.undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        XCTAssertFalse(undo.isEnabled, "ANN-01 : rien à annuler dans un carnet neuf")
        let a = app.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.55))
        let b = app.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.6))
        a.press(forDuration: 0.05, thenDragTo: b)
        // Un seul trait réel, aucun retry ni injection de dessin. Les boutons
        // sont déjà localisés : un prédicat sur l'état évite les deux lectures
        // AX synchrones (exists, isEnabled) par évaluation.
        func waitEnabled(_ button: XCUIElement, _ enabled: Bool, timeout: TimeInterval) -> Bool {
            let state = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == %@", NSNumber(value: enabled)), object: button)
            return XCTWaiter.wait(for: [state], timeout: timeout) == .completed
        }
        // Vérifier le comportement avant d'appeler le service de capture du
        // simulateur : un timeout de capture ne doit pas masquer l'assertion.
        XCTAssertTrue(waitEnabled(undo, true, timeout: 25), "ANN-01 : le trait réel active Annuler")
        shot("carnet-trait")
        undo.tap()
        let redo = app.buttons["editor.redo"]
        let undone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == NO"), object: undo)
        let redoAvailable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == YES"), object: redo)
        XCTAssertEqual(XCTWaiter.wait(for: [undone, redoAvailable], timeout: 5), .completed,
                       "ANN-01 : plus rien à annuler et Rétablir disponible après le seul trait")
        shot("carnet-apres-annuler")
        redo.tap()
        XCTAssertTrue(waitEnabled(undo, true, timeout: 5), "ANN-01 : le trait est revenu")
        // RG-142 : le volet doit rester utilisable avec de l'encre réelle,
        // sans supprimer le trait ni dépendre d'un drawable Metal.
        let pages = app.buttons["Pages"].firstMatch
        let close = app.buttons["Fermer le volet des pages"]
        pages.tap()
        XCTAssertTrue(close.waitForExistence(timeout:8))
        let thumbnail = app.descendants(matching:.any).matching(NSPredicate(format:"identifier BEGINSWITH 'pages.thumbnail.'")).firstMatch
        XCTAssertTrue(thumbnail.waitForExistence(timeout:8))
        close.tap()
        XCTAssertTrue(waitUntilGone(close,timeout:8))
        XCTAssertTrue(waitEnabled(undo,true,timeout:5))
    }

    /// PAG-04, PAG-05, RG-17 : étiquette du titre de la couverture choisie avec aperçu, puis changée depuis le carnet.
    func testCoverLabelChoice() {
        app.buttons["Nouveau carnet"].firstMatch.tap()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 8))
        field.tap()
        field.typeText(unique("Couverture"))
        let sw = app.switches["Page de couverture"].firstMatch
        if sw.waitForExistence(timeout: 3) { setSwitch(sw, on: true, "Avec page de couverture") }
        let preview = app.descendants(matching: .any)["newNotebook.coverPreview"].firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 5), "Aperçu de la couverture")
        XCTAssertEqual(preview.value as? String, "auto", "Étiquette « Auto » par défaut")
        for raw in ["tag", "none", "capsule", "ribbon"] {
            let tile = app.buttons["coverLabel.\(raw)"].firstMatch
            XCTAssertTrue(tile.waitForExistence(timeout: 5), "PAG-04 : étiquette \(raw) proposée")
            tile.tap()
            XCTAssertEqual(preview.value as? String, raw, "PAG-04 : l'aperçu suit l'étiquette choisie")
        }
        shot("nouveau-carnet-etiquette")
        app.buttons["Créer"].tap()
        XCTAssertTrue(app.buttons["Plus d'options"].waitForExistence(timeout: 15), "RG-17 : le carnet s'ouvre sur sa couverture")
        Thread.sleep(forTimeInterval: 1)
        shot("couverture-ruban")
        openMore()
        let none = app.buttons["Étiquette : Aucune"].firstMatch
        XCTAssertTrue(none.waitForExistence(timeout: 5), "PAG-05 : étiquettes dans ⋯ › Carnet")
        none.tap()
        Thread.sleep(forTimeInterval: 1)
        shot("couverture-sans-etiquette")
        XCTAssertTrue(app.buttons["Plus d'options"].exists, "PAG-05 : pas de plantage après le changement")
    }

    /// BAR-01, BAR-02 : toucher l'outil actif masque puis réaffiche la barre flottante ; un autre outil l'affiche.
    func testFloatingBarToggle() {
        XCTAssertTrue(createNotebook(unique("Barre")))
        let undo = app.buttons["editor.undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 5), "BAR-01 : barre flottante visible à l'ouverture")
        let pen = app.buttons["Stylo"].firstMatch
        XCTAssertTrue(pen.isSelected, "Le stylo est l'outil actif")
        pen.tap()
        let gone = NSPredicate(format: "exists == false")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: gone, object: undo)], timeout: 5), .completed)
        shot("barre-flottante-masquee")
        pen.tap()
        XCTAssertTrue(undo.waitForExistence(timeout: 5), "BAR-01 : réaffichée au 2e toucher")
        pen.tap()
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: gone, object: undo)], timeout: 5), .completed)
        app.buttons["Gomme"].firstMatch.tap()
        XCTAssertTrue(undo.waitForExistence(timeout: 5), "BAR-02 : un autre outil réaffiche sa barre")
        shot("barre-flottante-gomme")
    }

    /// SUR-08 : le surligneur est dans la barre flottante (plus dans la barre du haut) ; aller-retour avec le stylo.
    /// Puis COU-05, RG-183 : bandeau de la fenêtre « Couleurs » (déplacer, retirer, ajouter depuis une palette).
    func testHighlighterInFloatingBar() {
        XCTAssertTrue(createNotebook(unique("Surligneur")))
        let hl = app.buttons["editor.highlighter"]
        XCTAssertTrue(hl.waitForExistence(timeout: 5), "SUR-08 : surligneur dans la barre flottante")
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label == 'Surligneur'")).count, 1,
                       "SUR-08 : un seul bouton Surligneur (plus dans la barre du haut)")
        hl.tap()
        let back = app.buttons["Revenir au stylo"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 3), "SUR-08 : surligneur actif, retour au stylo proposé")
        XCTAssertEqual(app.buttons["editor.highlighter"].label, "Options : Surligneur")
        shot("surligneur-barre-flottante")
        back.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label == 'Surligneur'")).firstMatch.waitForExistence(timeout: 3),
                      "SUR-08 : retour au stylo")
        checkQuickColorsStrip()
    }

    /// COU-05, RG-183 : fenêtre « Couleurs ». Maintenir puis glisser une couleur la déplace (et non toute la palette),
    /// la glisser vers le bas la retire, puis on la rajoute depuis une palette.
    private func checkQuickColorsStrip() {
        let open = app.buttons["Couleurs et palettes"].firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 3), "COU-05 : bouton « + » des couleurs")
        open.tap()
        let any = app.descendants(matching: .any)
        let first = any["quickColor.0"]
        XCTAssertTrue(first.waitForExistence(timeout: 5), "COU-05 : bandeau des couleurs rapides")
        let swatches = any.matching(NSPredicate(format: "identifier BEGINSWITH %@", "quickColor."))
        let count = swatches.count
        guard count >= 3 else { return XCTFail("COU-05 : au moins trois couleurs rapides (\(count))") }
        func hex(_ i: Int) -> String {
            String(((any["quickColor.\(i)"].value as? String) ?? "").prefix(7)).uppercased()
        }
        let h0 = hex(0), h1 = hex(1), h2 = hex(2)
        // Le bandeau s'ouvre centré sur la couleur choisie : revenir au début si la 1re est cachée.
        for _ in 0..<4 where !first.isHittable {
            swatches.allElementsBoundByIndex.first(where: { $0.isHittable })?.swipeRight()
        }
        XCTAssertTrue(first.isHittable, "COU-05 : début du bandeau visible")
        shot("couleurs-bandeau")

        // Déplacer : la 1re couleur glissée de deux cases et demie va à la 3e place.
        let start = first.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.7, thenDragTo: start.withOffset(CGVector(dx: 100, dy: 0)),
                    withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertTrue(waitUntil(4) { hex(2) == h0 }, "RG-183 : la couleur glissée est posée à la 3e place")
        XCTAssertEqual(hex(0), h1, "RG-183 : les voisines ont glissé d'une case")
        XCTAssertEqual(hex(1), h2, "RG-183 : les voisines ont glissé d'une case")
        XCTAssertEqual(swatches.count, count, "RG-183 : aucune couleur perdue ni palette déplacée")
        shot("couleurs-bandeau-deplacee")

        // Retirer : la 2e couleur (h2) glissée vers le bas.
        let second = any["quickColor.1"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        second.press(forDuration: 0.7, thenDragTo: second.withOffset(CGVector(dx: 0, dy: 72)),
                     withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertTrue(waitUntil(4) { swatches.count == count - 1 }, "COU-05 : glisser vers le bas retire la couleur")
        XCTAssertEqual(hex(1), h0, "COU-05 : les suivantes se resserrent")

        // Ajouter depuis une palette : la couleur retirée (ou, à défaut, une couleur absente).
        let add = any["quickColors.addFromPalette"]
        XCTAssertTrue(add.waitForExistence(timeout: 3), "COU-05 : « Ajouter des couleurs d'une palette »")
        add.tap()
        XCTAssertTrue(app.navigationBars["Ajouter des couleurs"].waitForExistence(timeout: 4), "COU-05 : écran d'ajout")
        let removed = app.buttons["paletteColor.\(h2)"].firstMatch
        let foundRemoved = removed.waitForExistence(timeout: 2)
        let pick = foundRemoved ? removed
            : app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND NOT (value == %@)",
                                               "paletteColor.", "dans l'accès rapide")).firstMatch
        let expected = foundRemoved ? h2 : String(pick.identifier.dropFirst("paletteColor.".count))
        for _ in 0..<3 where pick.exists && !pick.isHittable { app.swipeUp() }
        XCTAssertTrue(pick.exists, "COU-05 : une couleur de palette à ajouter")
        pick.tap()
        XCTAssertTrue(waitUntil(4) { (pick.value as? String) == "dans l'accès rapide" }, "COU-05 : coche sur la couleur ajoutée")
        shot("couleurs-ajout-palette")
        app.navigationBars["Ajouter des couleurs"].buttons.firstMatch.tap()
        XCTAssertTrue(waitUntil(4) { swatches.count == count }, "COU-05 : la couleur ajoutée apparaît dans le bandeau")
        XCTAssertEqual(hex(count - 1), expected, "COU-05 : ajoutée à la fin de l'accès rapide")
    }

    /// COMP-09, COMP-10 : « Fais une figure ! » : danse, yoga puis chenille, sans plantage
    /// (nommé pour passer avant testCompanionMenu, qui masque le compagnon).
    func testCompanionDance() {
        XCTAssertTrue(createNotebook(unique("Figures")))
        let buddy = app.descendants(matching: .any)["Compagnon"].firstMatch
        XCTAssertTrue(buddy.waitForExistence(timeout: 5), "Le compagnon est affiché")
        // Danse disco, yoga, chenille (dépliage, reptation, réenroulement) : captures pendant chaque étape.
        let figures: [[(String, Double)]] = [
            [("compagnon-disco", 2.2)],
            [("compagnon-yoga-tapis", 1.7), ("compagnon-yoga-soleil", 2.0), ("compagnon-yoga-pince", 1.0)],
            [("compagnon-chenille-depli", 1.0), ("compagnon-chenille-rampe", 2.4), ("compagnon-chenille-repli", 3.4)]
        ]
        for shots in figures {
            buddy.tap()
            let trick = app.buttons["Fais une figure !"].firstMatch
            XCTAssertTrue(trick.waitForExistence(timeout: 5), "COMP-10 : « Fais une figure ! » dans ses options")
            trick.tap()
            for (name, wait) in shots {
                Thread.sleep(forTimeInterval: wait)
                shot(name)
            }
            Thread.sleep(forTimeInterval: 6)
            XCTAssertTrue(buddy.exists, "COMP-09 : le compagnon est toujours là après la figure")
        }
    }

    /// COMP-01, COMP-02, COMP-06 : le compagnon est là, ses options s'ouvrent, on peut le masquer.
    func testCompanionMenu() {
        XCTAssertTrue(createNotebook(unique("Compagnon")))
        let buddy = app.descendants(matching: .any)["Compagnon"].firstMatch
        XCTAssertTrue(buddy.waitForExistence(timeout: 5), "COMP-01 : le compagnon est affiché")
        shot("compagnon")
        buddy.tap()
        let camera = app.buttons["Photographier une diapo"].firstMatch
        XCTAssertTrue(camera.waitForExistence(timeout: 5), "COMP-02 : ses options s'ouvrent")
        shot("compagnon-options")
        let hide = app.buttons["Masquer le compagnon"].firstMatch
        XCTAssertTrue(hide.waitForExistence(timeout: 5))
        XCTAssertTrue(hide.isHittable, "COMP-06 : commande de masquage accessible")
        hide.tap()
        XCTAssertTrue(waitUntilGone(buddy, timeout: 10), "COMP-06 : compagnon masqué")
        goHome()
        XCTAssertTrue(createNotebook(unique("Compagnon masqué")))
        XCTAssertTrue(waitUntilGone(app.descendants(matching: .any)["Compagnon"].firstMatch, timeout: 10),
                      "COMP-06 : le réglage de masquage persiste dans un autre carnet")
    }

    /// OBJ-11 (texte) : coller un texte copié ailleurs.
    func testPasteTextFromOtherApp() {
        let notebookTitle = unique("Coller")
        XCTAssertTrue(createNotebook(notebookTitle))
        UIPasteboard.general.string = "Texte collé par le test automatique"
        XCTAssertTrue(UIPasteboard.general.hasStrings, "Le presse-papiers externe contient bien du texte")
        openMore()
        XCTAssertFalse(app.buttons["notebook.paste"].exists, "Coller n'est plus dans les options")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.85)).tap()
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55)).press(forDuration: 0.9)
        let paste = app.descendants(matching: .any).matching(NSPredicate(
            format: "label IN %@", ["Coller", "Paste"])).firstMatch
        XCTAssertTrue(paste.waitForExistence(timeout: 8), "Coller reste dans le menu contextuel de la page")
        paste.tap()
        // iOS peut demander l'autorisation de lire le presse-papiers externe.
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        // Swift 6 : chaque requête XCTest reçoit son propre prédicat.
        // Ne pas réutiliser une référence Foundation non Sendable entre
        // deux appels isolés sur l'acteur principal.
        let allow = springboard.buttons.matching(NSPredicate(
            format: "label IN %@", ["Allow Paste", "Autoriser le collage", "Autoriser"])).firstMatch
        let inApp = app.alerts.buttons.matching(NSPredicate(
            format: "label IN %@", ["Allow Paste", "Autoriser le collage", "Autoriser"])).firstMatch
        let toast = app.staticTexts["Texte collé"]
        // CI-09 : le toucher « Coller » peut rester bloqué ~11 s par la vérification des alertes
        // système de XCTest ; le message, transitoire, est alors déjà reparti. Le texte collé
        // lui-même, visible dans la page, prouve aussi le collage (rien n'est assoupli sinon).
        let pastedText = "Texte collé par le test automatique"
        let pastedLabel = app.descendants(matching: .any).matching(NSPredicate(
            format: "label CONTAINS %@", pastedText)).firstMatch
        let pastedValue = app.textViews.matching(NSPredicate(format: "value CONTAINS %@", pastedText)).firstMatch
        // La confirmation est transitoire : observer dès le retour du tap,
        // sans attendre d'abord une alerte qui peut ne jamais apparaître.
        let confirmed = waitUntil(15) {
            if toast.exists || pastedLabel.exists || pastedValue.exists { return true }
            if inApp.exists && inApp.isHittable { inApp.tap() }
            else if allow.exists && allow.isHittable { allow.tap() }
            return toast.exists || pastedLabel.exists || pastedValue.exists
        }
        if !confirmed {
            // CI-09 : après le toucher, XCTest peut attendre ~9 s que l'app soit au repos ; le message
            // (6 s) est alors déjà reparti. Ce n'est pas un échec du collage : la preuve qui compte
            // est le texte retrouvé après réouverture du carnet, vérifiée juste après.
            shot("collage-confirmation-absente")
            let hierarchy = XCTAttachment(string: app.debugDescription)
            hierarchy.name = "collage-hierarchie-accessibilite"
            hierarchy.lifetime = .keepAlways
            add(hierarchy)
        }
        shot("carnet-colle")
        // Désélectionner en quittant puis rouvrir le carnet : vérifier aussi le texte persistant.
        let title = app.buttons["Accueil"].firstMatch
        XCTAssertTrue(title.exists)
        goHome()
        let created = notebook(notebookTitle)
        XCTAssertTrue(created.waitForExistence(timeout: 10))
        created.tap()
        let search = app.buttons["Rechercher"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap()
        let query = app.searchFields.firstMatch
        XCTAssertTrue(query.waitForExistence(timeout: 8))
        query.tap()
        query.typeText("Texte collé par le test automatique")
        let result = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Texte collé par le test automatique")).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 8),
                      "Le contenu collé est retrouvé après réouverture" + (confirmed ? "" : " (message « Texte collé » non vu)"))
    }

    // MARK: Mode cours et volet IA

    /// COURS-07/08 (réglages), COURS-20 à 23 (pages à cadres), IA-05/IA-08 (volet) : réglages du mode cours,
    /// diapos d'exemple dans les cadres, puis volet IA.
    func testLectureModeAndAIPanel() {
        XCTAssertTrue(createNotebook(unique("Cours")))
        openMore()
        // testDrawUndoRedo active une préférence persistante du doigt.
        // Reproduire le mode iPad Pencil + navigation au doigt : un tap
        // au stylo avec dessin au doigt actif appartient au moteur d'encre.
        let finger = app.switches["Dessiner avec le doigt"].firstMatch
        XCTAssertTrue(finger.waitForExistence(timeout: 5))
        setSwitch(finger, on: false, "RG-137c : le doigt navigue, le Pencil écrit")
        let lecture = app.buttons["Diapos et notes…"]
        XCTAssertTrue(lecture.waitForExistence(timeout: 5))
        lecture.tap()
        XCTAssertTrue(app.navigationBars["Diapos et notes"].waitForExistence(timeout: 8) || app.staticTexts["Diapos et notes"].exists)
        let notesRole = app.buttons["lecture.role.notes"].firstMatch
        XCTAssertTrue(notesRole.waitForExistence(timeout: 5), "COURS-20 : les trois rôles")
        XCTAssertTrue(app.buttons["lecture.role.camera"].exists && app.buttons["lecture.role.both"].exists)
        notesRole.tap()
        app.buttons["lecture.landscape"].firstMatch.tap()
        app.buttons["lecture.count.4"].firstMatch.tap()
        XCTAssertTrue(app.buttons["lecture.count.4"].firstMatch.isSelected, "COURS-21 : 4 diapos par page")
        shot("mode-cours-reglages-paysage-4")
        app.buttons["lecture.portrait"].firstMatch.tap()
        app.buttons["lecture.count.3"].firstMatch.tap()
        app.buttons["Dans le volet"].firstMatch.tap()
        shot("mode-cours-reglages")
        app.buttons["lecture.start"].firstMatch.tap()
        // Diapos d'exemple (le simulateur n'a pas de caméra) : elles remplissent les cadres dans l'ordre.
        Thread.sleep(forTimeInterval: 5)
        shot("mode-cours-page-cadres")
        let panelButton = app.buttons["Volet IA"].firstMatch
        XCTAssertTrue(panelButton.waitForExistence(timeout: 8), "Bouton ✨ Volet IA dans la barre")
        let panelTitle = app.staticTexts["lecture.ai.title"].firstMatch
        // RG-155 (remplace RG-137) : le cours démarre volet IA fermé ; le bouton l'ouvre.
        XCTAssertFalse(panelTitle.waitForExistence(timeout: 3), "RG-155 : volet IA fermé au démarrage du cours")
        panelButton.tap()
        XCTAssertTrue(panelTitle.waitForExistence(timeout: 10), "RG-155 : le bouton ouvre le volet")
        let lectureButton = app.buttons["editor.toolbar.lecture"].firstMatch
        XCTAssertLessThanOrEqual(panelButton.frame.maxX, lectureButton.frame.minX)
        for category in ["transcription", "explanation", "complement", "correction"] {
            XCTAssertTrue(app.buttons["lecture.ai.tab.\(category)"].exists, "Catégorie \(category)")
        }
        let entry = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "lecture.ai.slide.")).firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 25), "Une diapo d'exemple dans le volet")
        entry.tap()
        XCTAssertTrue(app.buttons["lecture.ai.all"].waitForExistence(timeout: 8), "Filtre par diapo")
        // Toucher la marge du carnet, hors diapo et hors du volet : retour aux
        // résultats de toutes les diapos, y compris après une navigation depuis le volet.
        let canvas = app.scrollViews["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 10), "Le carnet est accessible")
        // Dans la marge interne (24 pt au zoom ajusté), pas au bord système de l'écran.
        let outside = canvas.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 20, dy: canvas.frame.height * 0.68))
        outside.tap()
        var cleared = waitUntilGone(app.buttons["lecture.ai.all"].firstMatch, timeout: 15)
        if !cleared && panelTitle.exists {
            // CI-10 : le toucher a pu se perdre (défilement encore en cours, machine lente) :
            // le filtre est toujours là et le volet ouvert, donc rien n'a été reçu. Un second essai.
            shot("rg137c-premier-toucher-perdu")
            outside.tap()
            cleared = waitUntilGone(app.buttons["lecture.ai.all"].firstMatch, timeout: 15)
        }
        if !cleared { shot("rg137c-filtre-non-efface") }
        XCTAssertTrue(cleared, "RG-137c : un toucher ailleurs efface le filtre")
        XCTAssertTrue(panelTitle.exists, "Le premier toucher ne ferme pas le volet")
        XCTAssertTrue(app.staticTexts["lecture.ai.scope"].label.hasPrefix("Toutes les diapos"))
        outside.tap()
        XCTAssertTrue(waitUntilGone(panelTitle, timeout: 10), "RG-137c : le second toucher ferme le volet")
        panelButton.tap()
        XCTAssertTrue(panelTitle.waitForExistence(timeout: 10))
        entry.tap()
        let allButton = app.buttons["lecture.ai.all"].firstMatch
        XCTAssertTrue(allButton.waitForExistence(timeout: 8))
        allButton.tap()
        XCTAssertTrue(waitUntilGone(allButton, timeout: 8), "Le bouton Toutes reste fonctionnel")
        panelButton.tap()
        XCTAssertTrue(waitUntilGone(panelTitle, timeout: 10), "RG-137b : fermeture pendant le cours")
        panelButton.tap()
        XCTAssertTrue(panelTitle.waitForExistence(timeout: 10), "RG-137b : réouverture pendant le cours")
        app.buttons["Fermer le volet IA"].tap()
        XCTAssertTrue(waitUntilGone(panelTitle, timeout: 10), "RG-137b : fermeture par la croix")
        panelButton.tap()
        XCTAssertTrue(panelTitle.waitForExistence(timeout: 10))
        shot("volet-ia")
    }

    /// COURS-32 : carnet créé « Cours avec diapos » : sa première page est une page à cadres, et le mode cours la reprend.
    /// COURS-33 : Mode photo depuis l'accueil.
    /// RG-64 : le chemin ordinaire Nouveau carnet permet de choisir un cours,
    /// avec couverture par défaut, un seul réglage d'aspect et ouverture persistante.
    func testCreateCourseFromNewNotebook() {
        let title = unique("Création cours")
        app.buttons["Nouveau carnet"].firstMatch.tap()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 8), "La création ordinaire s'ouvre")
        field.tap()
        field.typeText(title)
        let course = app.buttons["newNotebook.kind.lecture"].firstMatch
        if !course.isHittable { app.swipeDown() }
        XCTAssertTrue(course.waitForExistence(timeout: 5))
        course.tap()
        XCTAssertTrue(course.isSelected)
        let frames = app.switches["lecture.noteFrames"].firstMatch
        for _ in 0..<4 where !frames.isHittable { app.swipeUp() }
        XCTAssertTrue(frames.waitForExistence(timeout: 5), "Commande unique fond et bordures")
        XCTAssertFalse(app.switches["Fond des notes"].exists)
        XCTAssertFalse(app.switches["Bordures des notes"].exists)
        setSwitch(frames, on: false, "Masquer fond et bordures ensemble")
        setSwitch(frames, on: true, "Réafficher fond et bordures ensemble")
        setSwitch(frames, on: false, "Conserver le choix OFF")
        app.buttons["newNotebook.create"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Plus d'options"].waitForExistence(timeout: 15), "Le carnet créé s'ouvre")
        goHome()
        app.terminate()
        app.launch()
        passSetup()
        let created = notebook(title)
        XCTAssertTrue(created.waitForExistence(timeout: 10), "Le carnet créé est bien enregistré")
        created.tap()
        XCTAssertTrue(app.buttons["Plus d'options"].waitForExistence(timeout: 15))
        // RG-75 : les deux commandes fixes restent distinctes et touchables après réouverture.
        let lectureButton = app.buttons["editor.toolbar.lecture"].firstMatch
        let photoButton = app.buttons["editor.toolbar.photo"].firstMatch
        XCTAssertTrue(lectureButton.waitForExistence(timeout: 8))
        XCTAssertTrue(photoButton.waitForExistence(timeout: 8))
        XCTAssertTrue(lectureButton.isHittable && photoButton.isHittable)
        XCTAssertEqual(lectureButton.label, "Diapos et notes")
        XCTAssertEqual(photoButton.label, "Photographier une diapo sur cette page")
        XCTAssertLessThanOrEqual(lectureButton.frame.maxX, photoButton.frame.minX)
        lectureButton.tap()
        XCTAssertTrue(app.navigationBars["Diapos et notes"].waitForExistence(timeout: 8),
                      "Le bouton Cours ouvre ses réglages et non la caméra")
        let persisted = app.switches["lecture.noteFrames"].firstMatch
        for _ in 0..<4 where !persisted.isHittable { app.swipeUp() }
        XCTAssertTrue(persisted.waitForExistence(timeout: 8))
        XCTAssertEqual(persisted.value as? String, "0", "Choix du fond et des bordures conservé après relance")
        shot("creation-cours-reg64")
    }

    // MARK: RG-65 — parcours exacts signalés sur iPad réel

    private func selectCreationOption(_ id: String) {
        let option = app.buttons[id].firstMatch
        let form = app.scrollViews["newNotebook.form"].firstMatch
        guard form.waitForExistence(timeout: 5) else {
            XCTFail("Formulaire de création absent : \(id)")
            return
        }

        // RG-86 / CI-07 : une seule recherche AX a pris 21 s lors de RG-137c,
        // suivie d'un second défilement à la fin du budget de 45 s.
        // Conserver trois positions stables et un seul tap, avec un budget
        // borné pour permettre le défilement ET l'observation après le geste.
        let deadline = ProcessInfo.processInfo.systemUptime + 90
        var viewport = form.frame.insetBy(dx: 6, dy: 30)
        var previousFrame: CGRect?
        var stableSamples = 0
        var scrolls = 0
        var lastFrame = CGRect.null
        while ProcessInfo.processInfo.systemUptime < deadline {
            let exists = option.exists
            let frame = exists ? option.frame : .null
            lastFrame = frame
            let visible = exists && !frame.isEmpty && !frame.isNull
                && viewport.contains(CGPoint(x: frame.midX, y: frame.midY))
                && option.isHittable
            if visible {
                if let previous = previousFrame,
                   abs(frame.midX - previous.midX) < 1,
                   abs(frame.midY - previous.midY) < 1 {
                    stableSamples += 1
                } else {
                    stableSamples = 1
                }
                previousFrame = frame
                if stableSamples >= 3 {
                    // CI-10 : sur une machine lente, un toucher peut se perdre. Jusqu'à 3 touchers
                    // tant que l'option n'est pas sélectionnée (une option déjà choisie n'est jamais
                    // retouchée) ; l'état final reste exigé.
                    var touches = 0
                    while !option.isSelected && touches < 3 {
                        // Le point de hit-test calculé par XCTest tient compte de
                        // l'occlusion et du contenu visible, contrairement au centre brut.
                        option.tap()
                        touches += 1
                        if waitUntil(touches < 3 ? 8 : 15, { option.isSelected }) { break }
                    }
                    if !option.isSelected {
                        shot("rg86-option-non-selectionnee-" + id)
                        XCTFail("Option sélectionnée : \(id)")
                    }
                    return
                }
            } else {
                previousFrame = nil
                stableSamples = 0
                // Si le cadre est déjà dans la zone utile, attendre sa disponibilité
                // plutôt que faire défiler un élément temporairement non hittable.
                let centerInside = exists && !frame.isEmpty && !frame.isNull
                    && viewport.contains(CGPoint(x: frame.midX, y: frame.midY))
                if !centerInside && scrolls < 12 {
                    let above = exists && !frame.isNull && frame.midY < viewport.minY
                    // Le contenu est centré et plafonné à 760 pt. À x=96 %,
                    // le doigt peut tomber dans la gouttière extérieure sur iPad.
                    // Viser l'intérieur de la colonne, en alternant deux lignes
                    // de geste pour éviter un contrôle de défilement imbriqué.
                    let formFrame = form.frame
                    let contentWidth = min(formFrame.width, 760)
                    let x = 0.5 + (scrolls.isMultiple(of: 2) ? 0.36 : 0.23)
                        * contentWidth / max(formFrame.width, 1)
                    let from = form.coordinate(withNormalizedOffset: CGVector(dx: x, dy: above ? 0.25 : 0.78))
                    let to = form.coordinate(withNormalizedOffset: CGVector(dx: x, dy: above ? 0.78 : 0.25))
                    from.press(forDuration: 0.05, thenDragTo: to)
                    scrolls += 1
                    viewport = form.frame.insetBy(dx: 6, dy: 30)
                }
            }
            // Intervalle entre mesures, pas une hypothèse sur la fin d'une animation.
            Thread.sleep(forTimeInterval: 0.25)
        }
        shot("rg86-option-non-stabilisee-" + id)
        XCTFail("Option non stabilisée dans le formulaire : \(id), cadre \(lastFrame), zone utile \(viewport), échantillons stables \(stableSamples), défilements \(scrolls)")
    }

    private func libraryNotebookIDs() -> Set<String> {
        Set(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "library.notebook."))
            .allElementsBoundByIndex.map { $0.identifier })
    }

    private func createExactNotebook(previousIDs: Set<String>, expected: [String], screenshot: String) {
        shot(screenshot + "-formulaire")
        let create = app.buttons["newNotebook.create"].firstMatch
        XCTAssertTrue(create.exists && create.isHittable, "Créer est accessible")
        create.tap()
        XCTAssertTrue(app.buttons["Plus d'options"].waitForExistence(timeout: 15), "Ouverture effective après création")
        XCTAssertFalse(app.descendants(matching: .any)["newNotebook.creationError"].exists)
        shot(screenshot + "-ouvert")
        goHome()
        XCTAssertTrue(waitUntil(10) { self.libraryNotebookIDs().subtracting(previousIDs).count == 1 }, "Un seul nouveau carnet")
        let ids = libraryNotebookIDs().subtracting(previousIDs)
        guard let id = ids.first else { XCTFail("Carnet absent"); return }
        app.terminate()
        app.launch()
        passSetup()
        let created = app.buttons[id].firstMatch
        XCTAssertTrue(created.waitForExistence(timeout: 10), "Même carnet conservé après relance")
        let description = created.value as? String ?? ""
        for property in expected {
            XCTAssertTrue(description.components(separatedBy: ", ").contains(property), "Propriété persistante : \(property) ; reçu : \(description)")
        }
        created.tap()
        XCTAssertTrue(app.buttons["Plus d'options"].waitForExistence(timeout: 15), "Réouverture effective du même carnet")
        shot(screenshot + "-reouvert")
    }

    /// Choisit une vignette d'un sélecteur (y compris dans une rangée horizontale : XCTest la fait défiler).
    private func pick(_ id: String) {
        let option = app.buttons[id].firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 8), "Option proposée : \(id)")
        // CI-10 : jusqu'à 3 touchers tant que l'option n'est pas sélectionnée (un toucher peut se
        // perdre sur une machine lente) ; jamais sur une option déjà choisie ; état final exigé.
        var touches = 0
        while !option.isSelected && touches < 3 {
            option.tap()
            touches += 1
            if waitUntil(touches < 3 ? 8 : 12, { option.exists && option.isSelected }) { break }
        }
        XCTAssertTrue(option.exists && option.isSelected, "Option sélectionnée : \(id)")
    }

    /// PAG-07, PAG-08, ACC-14 — collection Horizons 2026 (candidate) : six couvertures, six étiquettes,
    /// une couverture créée en grand et les formes de dossier, en captures pour comparer à la planche.
    func testHorizonsCollectionGallery() {
        app.buttons["Nouveau carnet"].firstMatch.tap()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 8))
        field.tap()
        field.typeText("Physiologie animale")
        let sw = app.switches["Page de couverture"].firstMatch
        if sw.waitForExistence(timeout: 3) { setSwitch(sw, on: true, "Avec page de couverture") }
        pick("coverColor.13")                                   // Lagune, famille Sarcelle
        for style in ["aurora", "bauhaus", "topo", "arch", "wave", "riso"] { pick("coverStyle.\(style)") }
        shot("horizons-styles")
        for label in ["tab", "stamp", "ticket", "sticky", "frost", "underline"] { pick("coverLabel.\(label)") }
        shot("horizons-etiquettes")
        pick("coverLabel.auto")
        app.buttons["Créer"].tap()
        XCTAssertTrue(app.buttons["Plus d'options"].waitForExistence(timeout: 15), "PAG-07 : le carnet s'ouvre sur sa couverture")
        Thread.sleep(forTimeInterval: 1.5)                          // rendu de la couverture avant la capture
        shot("horizons-couverture-risographie")
        goHome()
        app.buttons["Nouveau dossier"].firstMatch.tap()
        let box = app.buttons["folderStyle.box"].firstMatch
        XCTAssertTrue(box.waitForExistence(timeout: 8), "ACC-14 : formes de dossier proposées")
        shot("horizons-formes-dossier")
        pick("folderStyle.box")
        let folderPreview = app.descendants(matching: .any)["folder.preview"].firstMatch
        let folderName = app.textFields["folder.name"].firstMatch
        XCTAssertTrue(folderPreview.waitForExistence(timeout: 8), "RG-138 : aperçu accessible")
        XCTAssertTrue(folderName.waitForExistence(timeout: 8))
        XCTAssertGreaterThanOrEqual(folderName.frame.minY - folderPreview.frame.maxY, 12,
                                    "RG-138 : espace entre l'aperçu Boîte et le champ du nom")
        shot("horizons-dossier-boite")
        // ACC-15 : les 50 icônes de sciences, en bas de la fiche du dossier, puis les 40 icônes ajoutées.
        for _ in 0..<10 { app.swipeUp() }
        shot("horizons-icones-sciences")
        for _ in 0..<6 { app.swipeUp() }
        shot("icones-matieres")
    }

    func testCreateExactPortraitLectureNotebook() {
        let before = libraryNotebookIDs()
        app.buttons["Nouveau carnet"].firstMatch.tap()
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 8))
        // Aucun titre saisi : reproduire le titre automatique de l'application.
        selectCreationOption("newNotebook.kind.lecture")
        selectCreationOption("lecture.portrait")
        selectCreationOption("lecture.count.2")
        selectCreationOption("coverStyle.minimal")
        selectCreationOption("coverLabel.card")
        selectCreationOption("coverFont.system-serif")
        selectCreationOption("paperStyle.lined")
        selectCreationOption("paperTone.white")
        selectCreationOption("layout.portrait")
        createExactNotebook(previousIDs: before, expected: ["Cours avec diapos", "Portrait", "2 diapos par page",
            "Avec couverture", "Minimal", "Carte", "New York", "Ligné", "Blanc"],
            screenshot: "rg65-cours-portrait")
    }

    func testCreateExactLandscapeFreeNotebook() {
        let before = libraryNotebookIDs()
        app.buttons["Nouveau carnet"].firstMatch.tap()
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 8))
        selectCreationOption("newNotebook.kind.free")
        selectCreationOption("coverColor.2") // Sauge
        selectCreationOption("coverStyle.classic")
        selectCreationOption("coverLabel.capsule")
        selectCreationOption("coverFont.system")
        selectCreationOption("paperStyle.grid")
        selectCreationOption("paperTone.white")
        selectCreationOption("layout.landscape")
        createExactNotebook(previousIDs: before, expected: ["Carnet libre", "Sauge", "Classique", "Pastille",
            "SF Pro", "Quadrillé", "Blanc", "Paysage", "Avec couverture"],
            screenshot: "rg65-libre-paysage")
    }

    func testLectureNotebookAtCreation() {
        // Directement depuis la bibliothèque : ＋ › Nouveau cours avec diapos (fenêtre préréglée en mode cours).
        app.buttons["Ajouter"].firstMatch.tap()
        let direct = app.buttons["Nouveau cours avec diapos"].firstMatch
        XCTAssertTrue(direct.waitForExistence(timeout: 5), "COURS-32 : entrée « Nouveau cours avec diapos »")
        direct.tap()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 8), "La fenêtre Nouveau carnet s'ouvre")
        field.tap()
        field.typeText(unique("Biologie"))
        let sw = app.switches["Page de couverture"].firstMatch
        if sw.waitForExistence(timeout: 3) { setSwitch(sw, on: false, "Sans page de couverture") }
        let kind = app.buttons["newNotebook.kind.lecture"].firstMatch
        XCTAssertTrue(kind.waitForExistence(timeout: 5), "COURS-32 : type « Cours avec diapos »")
        XCTAssertTrue(kind.isSelected, "COURS-32 : déjà choisi depuis l'entrée directe")
        selectCreationOption("lecture.role.both")
        selectCreationOption("lecture.landscape")
        selectCreationOption("lecture.count.2")
        shot("nouveau-carnet-cours")
        app.buttons["Créer"].tap()
        XCTAssertTrue(app.buttons["Plus d'options"].waitForExistence(timeout: 15))
        Thread.sleep(forTimeInterval: 1.5)
        shot("carnet-cours-premiere-page")
        openMore()
        let lecture = app.buttons["Diapos et notes…"]
        XCTAssertTrue(lecture.waitForExistence(timeout: 5))
        lecture.tap()
        let two = app.buttons["lecture.count.2"].firstMatch
        XCTAssertTrue(two.waitForExistence(timeout: 8))
        XCTAssertTrue(two.isSelected, "COURS-32 : la page choisie à la création est reprise")
        app.buttons["lecture.role.both"].firstMatch.tap()
        app.buttons["lecture.start"].firstMatch.tap()
        // 3 diapos d'exemple, 2 par page : la première page se remplit, la 3e diapo ouvre une nouvelle page.
        Thread.sleep(forTimeInterval: 5)
        shot("carnet-cours-diapos")
        // COURS-33 / COURS-36 : le nouveau parcours déporté est prioritaire,
        // le parcours local reste disponible sans régression.
        goHome()
        let photoMode = app.buttons["library.photoMode"].firstMatch
        XCTAssertTrue(photoMode.waitForExistence(timeout: 5), "COURS-33 : bouton Mode photo sur l'accueil")
        photoMode.tap()
        XCTAssertTrue(app.staticTexts["Appareils à proximité"].waitForExistence(timeout: 8), "COURS-36 : raccourci direct indépendant du carnet")
        XCTAssertTrue(app.buttons["Reconnecter"].firstMatch.exists)
        XCTAssertFalse(app.buttons["photoMode.start"].exists, "Le raccourci ne propose pas de carnet local")
        shot("mode-photo-directCamera")
        app.buttons["Fermer"].firstMatch.tap()
        XCTAssertTrue(photoMode.waitForExistence(timeout: 8))

        // Le même rôle caméra depuis la création rejoint un carnet existant
        // sans ajouter de carnet à la bibliothèque de l'iPhone.
        let prior = libraryNotebookIDs()
        app.buttons["Ajouter"].firstMatch.tap()
        let newCourse = app.buttons["Nouveau cours avec diapos"].firstMatch
        XCTAssertTrue(newCourse.waitForExistence(timeout: 5))
        newCourse.tap()
        selectCreationOption("lecture.role.camera")
        let pair = app.buttons["newNotebook.create"].firstMatch
        XCTAssertEqual(pair.label, "Jumeler")
        pair.tap()
        XCTAssertTrue(app.staticTexts["Appareils à proximité"].waitForExistence(timeout: 8))
        app.buttons["Fermer"].firstMatch.tap()
        XCTAssertTrue(pair.waitForExistence(timeout: 8))
        app.buttons["Annuler"].firstMatch.tap()
        XCTAssertTrue(photoMode.waitForExistence(timeout: 8))
        XCTAssertEqual(libraryNotebookIDs(), prior, "La caméra seule ne crée aucun carnet local")
    }

    /// CAR-16 / COURS-34 / COURS-35 : la nouvelle page ressemble à la précédente ; « Page de cours » quand le mode cours
    /// est actif ; encadré des zones de notes optionnel.
    func testNewPageLikePrevious() {
        app.buttons["Ajouter"].firstMatch.tap()
        let direct = app.buttons["Nouveau cours avec diapos"].firstMatch
        XCTAssertTrue(direct.waitForExistence(timeout: 5))
        direct.tap()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 8))
        field.tap()
        field.typeText(unique("Physio"))
        // Fermer le clavier du titre avant de viser les options du formulaire.
        field.typeText("\n")
        let sw = app.switches["Page de couverture"].firstMatch
        if sw.waitForExistence(timeout: 3) { setSwitch(sw, on: false, "Sans page de couverture") }
        selectCreationOption("lecture.landscape")
        selectCreationOption("lecture.count.4")
        // COURS-35 : les éléments hors écran peuvent être absents de l'arbre AX.
        // Révéler le contrôle dans le formulaire AVANT d'exiger son existence.
        let form = app.scrollViews["newNotebook.form"].firstMatch
        XCTAssertTrue(form.waitForExistence(timeout: 5), "Formulaire de création")
        let frames = app.switches["lecture.noteFrames"].firstMatch
        let deadline = ProcessInfo.processInfo.systemUptime + 45
        var scrolls = 0
        while ProcessInfo.processInfo.systemUptime < deadline {
            let viewport = form.frame.insetBy(dx: 6, dy: 20)
            let exists = frames.exists
            let frame = exists ? frames.frame : .null
            let hasFrame = exists && !frame.isNull && !frame.isEmpty
            if hasFrame && viewport.contains(CGPoint(x: frame.midX, y: frame.midY)) && frames.isHittable {
                break
            }
            if scrolls < 8 {
                // Le contrôle se trouve sous les choix de diapos. Corriger le sens
                // si son cadre est connu et se trouve au-dessus du viewport.
                let above = hasFrame && frame.midY < viewport.minY
                let from = form.coordinate(withNormalizedOffset: CGVector(dx: 0.96, dy: above ? 0.30 : 0.70))
                let to = form.coordinate(withNormalizedOffset: CGVector(dx: 0.96, dy: above ? 0.70 : 0.30))
                from.press(forDuration: 0.05, thenDragTo: to)
                scrolls += 1
            }
            Thread.sleep(forTimeInterval: 0.25)
        }
        if !frames.exists || !frames.isHittable { shot("cours35-interrupteur-inaccessible") }
        XCTAssertTrue(frames.exists && frames.isHittable, "COURS-35 : interrupteur de l'encadré accessible")
        setSwitch(frames, on: false, "COURS-35 : encadré désactivé")
        shot("nouveau-cours-sans-encadre")
        app.buttons["Créer"].tap()
        XCTAssertTrue(app.buttons["Plus d'options"].waitForExistence(timeout: 15))
        let add = app.buttons["Ajouter une page"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        let like = app.buttons["addPage.likeCurrent"].firstMatch
        XCTAssertTrue(like.waitForExistence(timeout: 5), "Comme cette page")
        XCTAssertTrue(app.buttons["addPage.lecture"].firstMatch.exists, "COURS-34 : « Page de cours » proposée")
        shot("ajout-page-cours")
        like.tap()
        Thread.sleep(forTimeInterval: 1.5)
        shot("nouvelle-page-comme-precedente")
    }

    /// RG-121 : déplacer la troisième page lorsque la quatrième est active.
    func testRG121ReorderPageWithLastPageActive() {
        XCTAssertTrue(createNotebook(unique("Réordre"), cover: true))
        app.buttons["Pages"].firstMatch.tap()
        let close = app.buttons["Fermer le volet des pages"]
        XCTAssertTrue(close.waitForExistence(timeout: 8))
        for index in 2...3 {
            let menu = app.buttons["Page \(index), options"].firstMatch
            // L'option suivante est déjà vérifiée au début de l'itération
            // suivante. Éviter la double attente AX sur la même Page 3.
            // CI-10 : la lecture de l'écran peut prendre ~11 s sur une machine lente.
            XCTAssertTrue(waitUntil(30) { menu.isHittable }, "Menu de la page \(index) utilisable")
            menu.tap()
            let add = app.buttons["Ajouter une page après"].firstMatch
            XCTAssertTrue(add.waitForExistence(timeout: 5))
            add.tap()
        }
        XCTAssertTrue(app.buttons["Page 4, options"].firstMatch.waitForExistence(timeout: 12))
        func thumb(_ index: Int) -> XCUIElement {
            app.descendants(matching: .any).matching(NSPredicate(
                format: "identifier BEGINSWITH %@ AND label == %@", "pages.thumbnail.", "Page \(index)")).firstMatch
        }
        let last = thumb(4), source = thumb(3), target = thumb(2)
        XCTAssertTrue(last.waitForExistence(timeout: 8))
        let lastID = last.identifier
        last.tap()
        XCTAssertTrue(app.buttons["4 / 4"].firstMatch.waitForExistence(timeout: 12), "La quatrième page est active")
        XCTAssertTrue(source.waitForExistence(timeout: 8))
        XCTAssertTrue(target.waitForExistence(timeout: 8))
        let sourceID = source.identifier, targetID = target.identifier
        source.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(
            forDuration: 0.6, thenDragTo: target.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)))
        let moved = app.descendants(matching: .any)[sourceID].firstMatch
        let previous = app.descendants(matching: .any)[targetID].firstMatch
        let active = app.descendants(matching: .any)[lastID].firstMatch
        XCTAssertTrue(waitUntil(15) {
            moved.exists && previous.exists && active.exists &&
            moved.label == "Page 2" && previous.label == "Page 3" && active.label == "Page 4"
        }, "Le déplacement conserve les identités et la page active")
        XCTAssertTrue(app.buttons["4 / 4"].firstMatch.exists)
        shot("rg121-reordre-page4-active")
        close.tap()
        XCTAssertTrue(waitUntil(8) { self.app.buttons["Plus d'options"].firstMatch.isHittable })
    }

    // MARK: Volet des pages, réglages (captures)

    /// NRJ-01 : la mesure d'énergie se lance, s'arrête et produit un rapport partageable.
    func testEnergyMeasurementReport() {
        let settings = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Réglages'")).firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 10), "Réglages accessibles depuis l'accueil")
        settings.tap()
        let pagesTab = app.buttons["Pages"].firstMatch
        XCTAssertTrue(pagesTab.waitForExistence(timeout: 8), "Rubrique Pages")
        pagesTab.tap()
        let start = app.buttons["energy.start"].firstMatch
        // Le formulaire des réglages : la liste qui contient le sélecteur de rubrique.
        let form = app.collectionViews.containing(.button, identifier: "Pages").firstMatch
        XCTAssertTrue(form.waitForExistence(timeout: 8), "Formulaire des réglages")
        // La section peut se trouver plus bas dans le formulaire (lignes créées à l'affichage).
        var swipes = 0
        while !(start.exists && start.isHittable), swipes < 6 {
            form.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(start.waitForExistence(timeout: 5) && start.isHittable, "NRJ-01 : bouton « Lancer la mesure »")
        start.tap()
        let stop = app.buttons["energy.stop"].firstMatch
        XCTAssertTrue(stop.waitForExistence(timeout: 5), "NRJ-01 : mesure en cours")
        shot("mesure-energie-en-cours")
        // Scénario : deux relevés à des instants distincts avant l'arrêt.
        Thread.sleep(forTimeInterval: 2)
        stop.tap()
        let share = app.buttons["energy.share"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 8), "NRJ-01 : rapport partageable")
        let headline = app.staticTexts["energy.headline"].firstMatch
        XCTAssertTrue(headline.waitForExistence(timeout: 3) && headline.label.contains("Normal"),
                      "NRJ-01 : résumé du rapport (moteur Normal sur simulateur)")
        XCTAssertTrue(start.waitForExistence(timeout: 3), "NRJ-01 : une nouvelle mesure peut être lancée")
        shot("mesure-energie-rapport")

        // AUTO-37 : autotest du rendu, juste sous la mesure (même écran, groupes CI limités à 5 tests).
        // Sur simulateur : le contrôle « repos » tourne, la carte graphique est ignorée, le rapport est créé.
        let selfTest = app.buttons["selftest.start"].firstMatch
        swipes = 0
        while !(selfTest.exists && selfTest.isHittable), swipes < 6 {
            form.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(selfTest.waitForExistence(timeout: 5) && selfTest.isHittable, "AUTO-37 : bouton « Lancer l'autotest »")
        selfTest.tap()
        let selfTestShare = app.buttons["selftest.share"].firstMatch
        XCTAssertTrue(selfTestShare.waitForExistence(timeout: 45), "AUTO-37 : rapport d'autotest partageable")
        let selfTestHeadline = app.staticTexts["selftest.headline"].firstMatch
        XCTAssertTrue(selfTestHeadline.waitForExistence(timeout: 5), "AUTO-37 : résumé affiché")
        XCTAssertTrue(selfTestHeadline.label.contains("1 réussi") && selfTestHeadline.label.contains("0 échec")
                      && selfTestHeadline.label.contains("1 ignoré"),
                      "AUTO-37 : repos vérifié, carte graphique ignorée sur simulateur (\(selfTestHeadline.label))")
        XCTAssertTrue(selfTest.waitForExistence(timeout: 5), "AUTO-37 : un nouvel autotest peut être lancé")
        shot("autotest-rendu-rapport")

        // AUTO-38 : mesure automatique (phases de 4 s ici). Les réglages se ferment, le carnet de test
        // s'ouvre et s'écrit seul (Normal puis Metal, Metal indisponible sur simulateur), puis il est supprimé.
        let bench = app.buttons["bench.start"].firstMatch
        swipes = 0
        while !(bench.exists && bench.isHittable), swipes < 6 {
            form.swipeDown()
            swipes += 1
        }
        XCTAssertTrue(bench.waitForExistence(timeout: 5) && bench.isHittable, "AUTO-38 : bouton « Lancer la mesure automatique »")
        bench.tap()
        let banner = app.descendants(matching: .any)["bench.banner"].firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 20), "AUTO-38 : bandeau de la mesure automatique")
        XCTAssertTrue(app.descendants(matching: .any)["editor.canvas"].firstMatch.waitForExistence(timeout: 25),
                      "AUTO-38 : le carnet de test est ouvert")
        shot("mesure-auto-en-cours")
        XCTAssertTrue(waitUntilGone(banner, timeout: 150), "AUTO-38 : la mesure automatique se termine seule")
        let finished = app.buttons["bench.finished"].firstMatch
        if finished.waitForExistence(timeout: 5) { finished.tap() }
        let leftover = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "Mesure d'énergie automatique")).firstMatch
        XCTAssertTrue(waitUntilGone(leftover, timeout: 15), "AUTO-38 : le carnet de test est supprimé")
        XCTAssertTrue(settings.waitForExistence(timeout: 10), "Réglages accessibles après la mesure")
        settings.tap()
        XCTAssertTrue(pagesTab.waitForExistence(timeout: 8), "Rubrique Pages")
        pagesTab.tap()
        let benchShare = app.buttons["bench.share"].firstMatch
        swipes = 0
        while !(benchShare.exists && benchShare.isHittable), swipes < 6 {
            form.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(benchShare.waitForExistence(timeout: 5), "AUTO-38 : rapport de la mesure automatique partageable")
        let benchHeadline = app.staticTexts["bench.headline"].firstMatch
        XCTAssertTrue(benchHeadline.waitForExistence(timeout: 3) && benchHeadline.label.contains("Metal 4 indisponible"),
                      "AUTO-38 : résumé (Metal indisponible sur simulateur) : \(benchHeadline.label)")
        shot("mesure-auto-rapport")
    }

    /// CAR-05 : volet des pages ; captures des réglages.
    func testPagesPanelAndSettingsScreens() {
        XCTAssertTrue(createNotebook(unique("Volet")))
        let pages = app.buttons["Pages"].firstMatch
        pages.tap()
        XCTAssertTrue(app.staticTexts["Pages"].waitForExistence(timeout: 5), "CAR-05 : volet des pages")
        let close = app.buttons["Fermer le volet des pages"]
        XCTAssertTrue(close.waitForExistence(timeout: 5))
        // Le bouton de fermeture est inset dans l'en-tête du volet.
        // Mesurer sa position par rapport au bouton de la barre fixe,
        // indépendamment de la safe area ou de la barre flottante.
        func checkAlignment() {
            let gap = close.frame.minY - pages.frame.maxY
            XCTAssertGreaterThanOrEqual(gap, -2, "RG-30 : volet sous la barre fixe")
            XCTAssertLessThan(gap, 32, "RG-30 : pas de réservation de la barre flottante")
        }
        checkAlignment()
        shot("volet-pages")
        // RG-164 : la page affichée et une page cochée ont deux repères distincts.
        let shown = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH 'pages.thumbnail.' AND value == 'Page affichée'")).firstMatch
        XCTAssertTrue(shown.waitForExistence(timeout: 5), "RG-164 : page affichée repérée")
        let shownThumb = app.descendants(matching: .any)[shown.identifier].firstMatch
        let select = app.buttons["Sélectionner des pages"].firstMatch
        XCTAssertTrue(select.waitForExistence(timeout: 5))
        select.tap()
        shownThumb.tap()
        XCTAssertTrue(waitUntil(5) { (shownThumb.value as? String) == "Sélectionnée" },
                      "RG-164 : page affichée ET cochée → la sélection l'emporte")
        app.buttons["Terminer la sélection"].firstMatch.tap()
        XCTAssertTrue(waitUntil(5) { (shownThumb.value as? String) == "Page affichée" })
        let pen = app.buttons["Stylo"].firstMatch
        if !pen.isSelected { pen.tap() }
        pen.tap()
        Thread.sleep(forTimeInterval: 0.5)
        checkAlignment()
        shot("volet-pages-barre-basculee")
        pen.tap()
        // RG-156 : un toucher simple sur le carnet, hors du volet, le ferme.
        let canvas = app.scrollViews["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 5))
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.86, dy: 0.62)).tap()
        XCTAssertTrue(waitUntilGone(close, timeout: 8), "RG-156 : toucher hors du volet des pages le ferme")
        pages.tap()
        XCTAssertTrue(close.waitForExistence(timeout: 5), "Le volet se rouvre normalement")
        close.tap()
        goHome()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Réglages'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["Données"].waitForExistence(timeout: 8))
        app.buttons["Données"].tap()
        shot("reglages-donnees")
    }
}
