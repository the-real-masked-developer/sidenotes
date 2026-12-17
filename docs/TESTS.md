# Batterie de tests de Sidenotes

> **But** : attester que chaque fonction de l'app marche comme prévu, et repérer tout de suite une régression
> (une fonction qui marchait et ne marche plus).
>
> **Règle** (Claude et ChatGPT) : toute évolution ou correction met à jour ce fichier **dans le même commit** :
> nouveau test pour une nouvelle fonction, test modifié si le comportement change, test « RG » ajouté pour chaque
> régression corrigée. Les tests ne sont jamais supprimés sans le dire dans le journal en bas de page.

## Comment s'en servir

| Quand | Quoi | Durée |
|---|---|---|
| **À chaque compilation** (automatique) | Les tests de calcul (section 0) tournent sur GitHub : si l'un échoue, la version n'est pas fabriquée. | 0 min |
| **À chaque nouvelle version installée** | Le **test rapide** : tous les tests **P1** (liste juste dessous). | ≈ 20 min |
| **Avant un examen, ou tous les mois** | La **campagne complète** : tous les tests. | ≈ 2 h |
| **Après un correctif** | Le test du correctif + les tests de la même section. | 5 à 15 min |

- **P1** = indispensable (perte de données, écriture, ouverture des carnets) ; **P2** = important ; **P3** = confort.
- Matériel noté entre crochets : **[iPad]**, **[iPhone]**, **[2 appareils]**, **[Pencil]**. Sans mention : n'importe quel appareil.
- Un test **réussit** seulement si **tout** le « Résultat attendu » est observé. Sinon : noter l'ID, ce qui s'est passé,
  et si possible une capture d'écran, puis l'indiquer dans le **Journal des campagnes** (fin du fichier).
- Préparer une fois un **carnet « Tests »** (dans un dossier « Tests ») et un **PDF d'essai** de quelques pages
  (avec du texte), plus un **PDF scanné** (photo de document en PDF).

### Test rapide (tous les P1)
ACC-01, ACC-02, ACC-03, DEM-03, CAR-01, CAR-05, CAR-15, STY-01, STY-02, STY-03, STY-04, STY-05, STY-12, STY-14, SUR-01,
OBJ-01, OBJ-08, OBJ-12, OBJ-13, OBJ-14, TXT-05, CLA-01, CLA-02, CLA-05, PHO-01, PHO-04, PHO-09, PHO-10, ANN-01, ANN-03,
SYN-01, SYN-02, SYN-05, PDF-01, COURS-01, COURS-05, RG-01 à RG-08, RG-13 à RG-16.

---

## 0. Tests automatiques (à chaque compilation)

Fichier `tests/QualityChecks/main.swift`, sur le code partagé `Sidenotes/Services/QualitySupport.swift`
(utilisé tel quel par l'app). Étape GitHub « Tester les fonctions Swift de fiabilité » (compilée en `-O`, comme l'app, depuis le 13/12/2026).

| ID | Ce qui est vérifié |
|---|---|
| AUTO-01 | Découpage de longs textes pour l'IA sans perdre un seul caractère (Unicode, limites, fins de ligne). |
| AUTO-02 | Dossier des sauvegardes : jamais mélangé avec la bibliothèque (sous-dossier « Sauvegardes » si besoin). |
| AUTO-03 | Curseur d'épaisseur : 0,1 au début, 60 au bout, toujours croissant, aller-retour exact. |
| AUTO-04 | Lissage du stylo : le trait déjà écrit ne bouge plus quand on continue ; début et pointe fixes ; 0 % = brut. |
| AUTO-05 | « Gribouiller pour effacer » : vrais allers-retours reconnus ; écriture liée, rapide, « mmm », « lll », cercle, trait droit jamais. |
| AUTO-06 | Réorganiser les couleurs en glissant : rien ne bouge sans glisser ; positions justes ; bornes. |
| AUTO-07 | Mode cours à 1 Hz : bruit, exposition, bandes de moniteur, petit curseur et léger déplacement ignorés ; texte local sur thème constant reconnu ; deux observations cohérentes, reset et anti-doublon. Depuis RG-152 : détails fins insensibles au décalage ligne par ligne d'une bande (amplitude 40 : aucun faux changement), un mot effacé de 10 px reste détecté. |
| AUTO-23 | Moteur de prise automatique (`SlideCaptureEngine`, RG-152/153), scénarios simulés au format réel des empreintes : 3 diapos → 3 photos (4 tirages) ; prof qui passe ou reste devant une diapo déjà prise → aucune photo ; nouvelle diapo masquée → secours immédiat puis remplacé quand la vue se dégage (≤ 3 photos) ; prof qui ne part jamais → une seule photo, secours livré au changement suivant ; prof agité → budget de tentatives respecté ; bandes mobiles fortes (8 tirages) → aucune photo ; bandes sur la photo → reprises 3/7/15 s ; ligne ajoutée → prise ; écran noir → jamais pris ; diapo de 2 s prise, retour arrière sans doublon ; masque indisponible → aucun doublon livré ; jamais de photo avant stabilité, une seule prise en vol, échec = rien marqué comme pris. Cadence capteur (veille 5/4 i/s, recherche 10, chaleur 4/2, plages du format) et repère du masque Vision. |
| AUTO-25 | Mesure d'énergie (`EnergyTraceReport`, NRJ-01) : moyenne du processeur au premier plan seulement, pic sans intervalle trop court, perte de batterie et perte par heure (pas d'extrapolation sous 5 min, rien en charge), activité graphique par seconde, avertissements (charge, arrêt anticipé, moteur ou luminosité changés) sans faux positif, rapport en français, tableau à 13 colonnes, nom de fichier sans accent. |
| AUTO-24 | Interface sobre (`InterfaceEnergy`, RG-151) : halos du fond pré-calculés fidèles au flou gaussien (pic, décroissance, bord), animations d'ambiance coupées en économie d'énergie / Réduire les animations / pendant un geste, pulsation d'attente bornée en profil sobre ; cadence Metal plafonnée à 60 i/s en profil Endurance (`RenderingChecks`). |
| AUTO-26 | Photos en attente d'un carnet supprimé (`DirectCaptureQueuePolicy`, RG-169) : demande sans doublon et bornée (64), l'iPad ne classe que les carnets demandés (corbeille / introuvable), fusion côté iPhone (ancien iPad sans réponse : rien ne change ; réponse incohérente ignorée ; carnet restauré redevenu normal), état effacé avec sa file, extension du fichier exporté d'après le contenu (JPEG, PNG, HEIC), nom de dossier sûr dans Fichiers, nom de fichier chronologique. |
| AUTO-27 | Markdown des réponses IA (`AIMarkdown`, RG-170) : titres, puces et sous-puces, listes numérotées, citation, séparateur, tableau (ligne de séparation retirée), bloc de code intact (même non refermé) ; aucun marqueur de bloc affiché ; texte brut sans gras ni italique et sans aucun mot perdu ; « a*b*c », « snake_case », « 5$ », « #include », étoile isolée conservés ; formules simples (fraction, exposant, indice, racine, lettres grecques, ions) en Unicode ; échappements et balise <br>. |
| AUTO-28 | Volet ouvert ou fermé (`PageLayoutIndex`, RG-171) : zoom ajusté reste ajusté, zoom personnel garde son rapport (borné), même point de page sous la barre et au centre, haut du carnet conservé, décalage borné aux limites, valeurs invalides sans déplacement. |
| AUTO-29 | Taille du texte des zones (`TextBoxSizing`, RG-173) : bornes 6–72 pt au demi-point, valeurs invalides → 12 pt, pas A− / A+ (1 pt sous 12, 2 pt au-dessus, retour exact sur 12), A+ monotone, aller-retour, coin = rapport identique à 1 % près, côté/déplacement ≠ coin, remontée minimale près du bas. XCTest `testRG173…` : coin ×1,5 → 18 pt, côté et déplacement sans changement, A+ près du bas affiché à la taille choisie et dans la page, A− garde le haut. |
| AUTO-30 | Paume posée pendant l'écriture (`PencilPalmGuard`, RG-175) : sans Pencil, l'appui long au doigt reste permis ; Pencil sur l'écran ou relevé depuis moins de 0,8 s → refusé ; au-delà → permis ; horloge incohérente → refusé jusqu'au prochain relevé ; valeur invalide → aucun blocage durable. |
| AUTO-31 | Rappels système hors fil principal (`scripts/test_source_guards.py`, RG-174, CI IPA et tests UI) : aucun `CGDataProvider` à rappel de libération en dehors de `RetainedImageProvider`, dont le rappel est formé dans une fonction `nonisolated` (jamais dans du code `@MainActor`). |
| AUTO-39 | Icônes de dossier homogènes (`GlyphFit`, `FolderGeometry`, `ScienceGlyphs.visualBounds`) : référence = taille moyenne des pictogrammes de sciences (carré à 74 % du cadre, plus grand côté ≤ 92 %), symbole allongé de même surface apparente sans dépasser, proportions invalides ; centre du dessin au centre du cadre ; centrage optique à mi-chemin vers la masse, borné à 6 % ; les 50 pictogrammes de sciences dans leur cadre, centrés, à l'encombrement commun ou limités par le cadre ; cadres d'icône d'origine (rien n'est agrandi) ; emprise réelle dans l'emprise prudente, trous sans effet, ellipse tournée et courbe exactes ; douze formes, chacune remplissant le cadre 100 × 80 ; couvercle dépassant de 3 de chaque côté ; cadre d'icône commun (30) sur toutes les formes, centré horizontalement, dans la partie libre (sous le rabat, le bouton, le fermoir ou la poignée, sur le tiroir du haut, sans toucher dos ni élastique) ; poignée du porte-documents en anneau ; élastiques dans le cadre. |
| AUTO-40 | Bandeau des couleurs rapides (`QuickColorMath`, `ReorderMath`) : identités stables (couleur + rang parmi les identiques, inchangées après un déplacement), voisines décalées d'une case vers la place visée, aperçu du retrait, retrait seulement au-delà du seuil vers le bas et jamais pour la dernière couleur, couleur choisie conservée après un retrait, ajout sans doublon (casse ignorée), coche lisible (couleur claire ou sombre), RG-183 (glissé de deux cases dans le bandeau de 44 pt). |
| AUTO-38 | Mesure d'énergie automatique (`EnergyBench`) : ordre Normal → Metal → Metal → Normal, durées (5/10/15 min, phases de test bornées 3–60 s), page d'écriture reproductible (graine), dans la page, 240 échantillons/s, vitesse d'une main (100–190 pt/s), pression et pauses plausibles, totaux par moteur (processeur, GPU, images, batterie, en charge non interprétée), écart relatif, verdict, résumé, tableau du rapport, relevés par phase, interruption, nom de fichier. |
| AUTO-37 | Autotest du rendu (`RenderSelfTest`) : vérifications (absent, faux, égalité, premier écart d'un tableau de pixels, tolérance, NaN refusé), résumé et verdict, temps (médiane, 95 %, dépassement du budget), rapport en français sans donnée personnelle, nom de fichier, demi-flottants sans `Float16`, référence processeur du trait en direct (centre, bord à moitié couvert, bout arrondi, point isolé, grand disque englobant, segments identiques à `LiveStrokePlan`, tuile décalée identique). |
| AUTO-36 | Diapo cachée à plus de la moitié (RG-182) : même diapo reconnue, nouvelle diapo détectée, deux vues successives concordantes, cours simulé avec une personne qui cache 59 % de la diapo pendant un changement (secours puis vue dégagée). |
| AUTO-35 | Rafales de clichés (RG-181) : détection de rafale (3 prises en 2 min), cours simulé avec un prof qui marche devant la diapo, en partie non couvert par la silhouette (bras, tête ou ombre ; au plus 6 clichés en 90 s, une seule diapo livrée), aucune diapo ratée quand le prof bouge sans arrêt devant (stabilité jugée loin de lui), diapos de 12 s prises même frein actif, comportement inchangé sans personne. |
| AUTO-34 | Sensibilité de capture (RG-180) : mesure continue fidèle à la règle d'origine (4 000 régions aléatoires par détecteur), décisions d'origine inchangées sur les empreintes RG-143 et les scènes simulées, petit curseur jamais détecté, curseur et jauge sur la même échelle (50 = origine, ÷6 à ×66, une ligne ajoutée reste sous la borne *Peu sensible*), réglage relu sans risque, décision monotone, moteur (seuil gardé, jauge exacte, diapo trop cachée), cours simulés au plus sensible sans photo pour un prof devant ou des bandes, réglage d'origine identique au comportement d'avant. |
| AUTO-33 | Écriture GPen T (RG-179) : points anticipés bornés (temps croissant, 25 ms, 48 pt, 4 au plus), rayon de stabilisation à l'écran, interpolation le long du trait, tremblement réduit (≥ 40 % à 45 %, ≥ 75 % à 100 %), 0 % brut, début et pointe exacts, déplacement ≤ ½ rayon, angle droit et rebroussement nets, petite boucle ≥ 85 % de son rayon, point figé stable quand le trait continue, direction de plume stable sur un bruit de capteur. RenderingChecks : cadence de l'aperçu natif (120 i/s, 60 en Autonomie ou page composée). |
| AUTO-32 | Marges des zones de texte (`TextPlacementMargins`, RG-177) : page ordinaire et anciennes zones inchangées (20 pt autour, 40 pt en bas, largeur max page − 52, hauteur max page − 40) ; page de cours : 4 pt (largeur page − 20, hauteur page − 8), plus près du bord que les diapos (12 pt) ; marge enregistrée invalide bornée et jamais plus grande qu'avant ; page minuscule → tailles minimales ; zone posée contre le bord gauche gardée à 4 pt (cours) ou 20 pt (ordinaire). | `tests/QualityChecks` |
| AUTO-14 | Photo demandée par le Mac : proposée à l'iPhone / l'iPad, jamais à l'appareil qui la demande, oubliée après 3 min ou une fois traitée, horloges un peu décalées tolérées. |
| AUTO-15 | Trousseau indisponible (Mac sans compte développeur) : un secret (clé, jeton) reste en mémoire, jamais dans les préférences ; seul le signet du dossier de la bibliothèque va dans les préférences. Trousseau disponible : tout reste dans le trousseau. |
| AUTO-16 | Partage avec le PC, côté Apple (`tests/ShareChecks`, CI macOS) : clés P-256, engagement, code à 6 chiffres, clé de jumelage, preuves, clé de session et trames AES-GCM identiques aux vecteurs communs ; rejeu, mauvais sens, trame modifiée et clé invalide refusés. |
| AUTO-17 | Sidenotes pour PC (`pc/Sidenotes.Core.Checks`, CI Windows) : mêmes vecteurs côté C#, messages mDNS (accents, point dans le nom, message tronqué, pointeur en boucle), noms de fichiers Windows, 5 versions gardées ; de bout en bout avec un faux iPad : découverte, rien sans jumelage, jumelage refusé, même code des deux côtés, jumelage retrouvé au redémarrage, PDF en plusieurs morceaux identique, carnets inchangés non recopiés, ancienne version gardée, titre changé, carnet supprimé gardé, « jumelage à refaire », oublier garde les copies. Découverte réelle (CI Linux) : un faux iPad annoncé par Avahi, vrai service Bonjour indépendant, est trouvé avec son nom accentué, son type et son port. Test réel (CI macOS) : l'app Mac compilée ↔ client PC (jumelage, liste, PDF, `.sidenotes`, intrus refusés). |
| AUTO-18 | Mode cours, pages à cadres (`LectureGrid`) : portrait et paysage, 1 à 4 diapos, 16:9 / 4:3 / portrait, grande ou compacte : cadres dans la page, sans chevauchement, notes alignées (à droite en portrait, dessous en paysage), marges réduites dès 2 diapos, colonne ou rangée remplie, une grande diapo dans la moitié haute ; photo d'un autre format ajustée et centrée ; diapo lâchée sur un cadre ou dans les notes ; cadre suivant après le dernier rempli ; placement de la diapo suivante à la suite de la dernière diapo même après l'ajout de pages (RG-157) ; objet libre lâché au centre d'un cadre libre, jamais sur un bord ni un cadre plein (RG-162). |
| AUTO-19 | Garde de version des carnets (`NotebookFormat`) : carnet ancien ou du même format modifiable ; carnet d'une version plus récente en lecture seule (aucune écriture). |
| AUTO-20 | Nouvelle page comme la précédente (`NewPageRule`) : clavier Nuit → clavier Nuit avec sa marge ; quadrillé paysage → quadrillé paysage ; page de cours → mêmes cadres ; papier hérité → papier du carnet ; après une couverture, une page de PDF ou rien : réglages du carnet. |
| AUTO-21 | Collection Horizons 2026 (`Collection2026`, `HexColor`) : 5 familles de 8 couleurs de couverture sans doublon (ni de teinte ni de nom, 12 historiques comprises), 6 palettes d'encres à 8 teintes distinctes au contraste ≥ 4,5:1 sur blanc **et** ivoire, encres de nuit ≥ 7:1 sur papier Nuit, 10 surligneurs ; titre des styles Aurore, Topographie et Onde lisible (≥ 3:1) sur les 52 couleurs ; styles papier en encre foncée ; Auto = sans étiquette ; Studio inchangé et à sa place, 6 styles et 6 étiquettes ajoutés en fin de liste ; icône de dossier blanche sur les 12 couleurs historiques ; forme de dossier inconnue = classique ; mélange, rotation de teinte et contraste exacts. |
| AUTO-22 | 90 pictogrammes maison (`ScienceGlyphs` : 50 de sciences + 40 d'autres matières) : identifiants « sci. » et noms uniques, onze groupes dans l'ordre (8 icônes par nouveau groupe, aucun nom de symbole Apple repris) (chaque icône une seule fois), les 50 dessins lisibles par l'analyseur, chacun dessine quelque chose, reste dans son carré 24 × 24 et occupe au moins 14 unités ; H et V depuis le point courant, couples après M en lignes, dessin mal écrit refusé, effacement « X » et épaisseur de trait lus. |
| AUTO-13 | Yoga du compagnon : mains jointes quand il tient le tapis, en prière et bras vers le soleil ; mains au-dessus de la tête bras levés, vers le sol en pince avant ; étapes bornées ; aucune main ne saute d'une pose à l'autre. |
| AUTO-12 | Compagnon qui se déplie : fil du trombone de la bonne longueur, de A à B ; au départ exactement le trombone, à la fin tout à plat sur le sol (140 de long, la tête à droite) ; toujours posé sur le sol, sans saut. |
| AUTO-11 | Compagnon en chenille : à plat au départ, 3 pas en avant, demi-tour, revenu exactement à sa place ; corps jamais étiré ni écrasé, aucun saut. |
| AUTO-10 | Couverture : étiquette « Auto » = celle du style (anciens carnets inchangés), toute combinaison style × étiquette possible, valeur inconnue sans plantage, jamais de texte noir sur papier Nuit. |
| AUTO-09 | Détection des diapos : une diapo 16:9 l'emporte sur un carré, un grand écran sur un petit rectangle, l'écran sur le cadre de la photo ; une diapo vue de côté reste bien notée, une forme très déformée moins bien. |
| AUTO-08 | Métadonnées de distribution (Sideloadly / mises à jour) : version, bundle, lien, empreintes SHA-256, absence de catalogue. (`scripts/test_*.py`) |

---

### Tests de l'interface sur iPad simulé (automatiques)

Fichier `UITests/SidenotesUITests.swift`, workflow « Tests de l'interface (iPad simulé) » (à chaque envoi de code ; ne bloque
pas la fabrication de l'IPA). Un robot utilise l'app sur un iPad simulé, comme toi, et garde des **captures d'écran**
(artefact « tests-interface »). Impossible en simulé : Apple Pencil (pression, inclinaison), caméra, iCloud entre deux
appareils, batterie, installation Sideloadly : ces tests restent à faire sur tes appareils.

| Test automatique | Tests couverts |
|---|---|
| testTapOpensNotebook | ACC-01, ACC-02, RG-01 |
| testLongPressSelects | ACC-07, RG-166 à RG-168 |
| testItemMenuAndFavorite | ACC-03, ACC-04, RG-02 |
| testNewNotebookSheetDarkMode | ACC-11, RG-09 (capture en mode sombre) |
| testPersistenceAfterRelaunch | SYN-01 (sans forcer l'arrêt) |
| testKeyboardPageTitleStyle | CLA-01, CLA-02, RG-05, RG-14 |
| testKeyboardFastTypingNoRollback | CLA-01, RG-13 |
| testKeyboardOverflowKeepsEverything | CLA-05, RG-13, RG-19 (égalité exacte du texte, ordre et espaces) |
| testDrawUndoRedo | ANN-01 (au doigt), STY-16, RG-18 |
| testPasteTextFromOtherApp | OBJ-11 (texte) ; CI-09 : collage prouvé par le texte retrouvé après réouverture (le message transitoire est observé quand c'est possible, capture sinon) |
| testHorizonsCollectionGallery | PAG-07, PAG-08, ACC-14, ACC-15 (collection Horizons 2026 : captures des six couvertures, des six étiquettes, d'une couverture créée et des formes de dossier) |
| testCompanionMenu | COMP-01, COMP-02, COMP-06 |
| testCompanionDance | COMP-09, COMP-10 (captures disco, yoga : tapis / soleil / pince, chenille dépliée / qui rampe / qui se réenroule) |
| testCoverLabelChoice | PAG-04, PAG-05, RG-17 |
| testFloatingBarToggle | BAR-01, BAR-02 |
| testHighlighterInFloatingBar | SUR-08, COU-05 (bandeau de la fenêtre « Couleurs » : déplacer, retirer en glissant vers le bas, ajouter depuis une palette), RG-183 |
| testLectureModeAndAIPanel | COURS-20, COURS-21, COURS-23 (rôles, page à cadres, diapos d'exemple dans les cadres), IA-05, IA-08, RG-155 (volet IA fermé au démarrage) |
| testLectureNotebookAtCreation | COURS-32 (＋ › Nouveau cours avec diapos, première page à cadres, modèle repris, diapos d'exemple), COURS-33 (Mode photo depuis l'accueil) |
| testNewPageLikePrevious | CAR-16 (Comme cette page), COURS-34 (Page de cours proposée, nouvelle page à cadres identique), COURS-35 (encadré des notes désactivé) |
| testPagesPanelAndSettingsScreens | CAR-05, RG-156, RG-164, captures des Réglages |
| testEnergyMeasurementReport | NRJ-01 (lancer, arrêter, rapport partageable, moteur Normal sur simulateur ; captures) puis AUTO-37 : autotest du rendu lancé, rapport partageable, « 1 réussi · 0 échec · 1 ignoré » sur simulateur (repos vérifié, carte graphique ignorée), puis AUTO-38 : mesure automatique (phases de 4 s via `-SidenotesBenchSeconds`) : bandeau, carnet de test ouvert et écrit seul, fin automatique, carnet supprimé, rapport partageable « Metal 4 indisponible » sur simulateur |

## 1. Installation et mise à jour (INS)

| ID | P | Étapes | Résultat attendu |
|---|---|---|---|
| INS-01 | P1 | Installer le nouvel `Sidenotes.ipa` avec Sideloadly **par-dessus** la version actuelle, ouvrir l'app. | L'app s'ouvre ; tous les carnets, dossiers, réglages et clés IA sont là. |
| INS-02 | P2 | Réglages › App : vérifier la version. | Le numéro correspond à la version installée. |
| INS-03 | P2 | Réglages › App › Mises à jour (si une version plus récente existe) ; préparer la mise à jour. | Version proposée ; copie externe avant partage du lien versionné de l’IPA vers le PC. |
| INS-04 | P1 | Préparer avec un carnet ouvert ou sans sauvegarde externe distincte. | Erreur explicite ; aucun lien préparé n'est proposé. |
| INS-05 | P1 | Partager le lien au PC, installer le nouvel IPA par-dessus dans Sideloadly avec même compte et identifiant, puis rouvrir l'app. | La version change ; contrôle après installation, carnets et accès vérifiés. |
| INS-06 | P2 | Activer le renouvellement automatique Sideloadly ; renouveler via Wi-Fi ou USB. | Signature renouvelée sans changer la version ni effacer les données. |
| INS-07 | P2 | Couper le réseau puis vérifier les mises à jour ; rétablir le réseau. | Erreur claire, dernier manifeste connu conservé ; nouvelle vérification possible. |

## 2. Premier lancement et dossiers (DEM)

| ID | P | Étapes | Résultat attendu |
|---|---|---|---|
| DEM-01 | P1 | Appareil sans données : ouvrir l'app. | Écran « Où ranger tes carnets ? » avec deux lignes : Bibliothèque et Sauvegardes, chacune avec « Choisir… ». |
| DEM-02 | P1 | Bibliothèque › Choisir… › Sur mon iPad › entrer dans un dossier « Sidenotes/Bibliothèque » › Ouvrir. | L'explorateur ne plante pas (iPad en paysage compris) ; le chemin « Sidenotes › Bibliothèque » s'affiche en vert. |
| DEM-03 | P1 | Faire de même pour Sauvegardes (« Sidenotes/Sauvegardes »), puis Terminer. | Chemin affiché en vert ; l'accueil s'ouvre. Dans l'app Fichiers, les carnets sont **directement** dans « Bibliothèque » (pas de sous-dossier caché). |
| DEM-04 | P2 | Réglages › Données › changer le dossier de bibliothèque. | L'explorateur s'ouvre par-dessus les Réglages, sans plantage ; message vert ; les carnets sont copiés, aucun n'est perdu. |
| DEM-05 | P2 | Choisir le dossier de sauvegarde juste après celui de la bibliothèque (sauvegarde en cours). | Pas d'erreur : l'app attend la fin de la sauvegarde puis applique le choix. |
| DEM-06 | P2 | Bibliothèque dans iCloud Drive ; supprimer l'app, la réinstaller. | « Retrouve ta bibliothèque » ; en rechoisissant le dossier, tout revient (réglages compris, clés IA à ressaisir). |

## 3. Accueil / bibliothèque (ACC)

| ID | P | Étapes | Résultat attendu |
|---|---|---|---|
| ACC-01 | P1 | Toucher **une fois** un carnet. | Le carnet s'ouvre (pas de sélection multiple). |
| ACC-02 | P1 | Toucher une fois un dossier. | Le dossier s'ouvre. |
| ACC-03 | P1 | Toucher le **⋯** d'un carnet (en haut à droite de sa couverture), maintenir le doigt dessus. | Le menu s'ouvre et **reste ouvert** ; pas de sélection multiple. |
| ACC-04 | P2 | ⋯ › Ajouter aux favoris. | Petit **cœur rose** en haut à gauche ; le carnet apparaît dans « Favoris » en haut de l'accueil. |
| ACC-05 | P2 | ⋯ › Renommer. | Le nouveau titre s'affiche partout (accueil, onglet, couverture). |
| ACC-06 | P2 | ⋯ › Personnaliser la couverture… : changer couleur, style, police (toucher les vignettes). | Chaque vignette réagit au toucher ; l'aperçu change ; OK applique. |
| ACC-07 | P1 | **Maintenir** un carnet ~½ s puis relâcher sans bouger. | Sélection multiple, ce carnet coché ; le carnet ne s'ouvre pas. |
| ACC-08 | P2 | En sélection : cocher 2 carnets › Déplacer / Supprimer. | Les deux sont déplacés / mis à la corbeille. |
| ACC-09 | P2 | Maintenir un carnet puis le **glisser sur un dossier**, relâcher. | Le dossier s'entoure pendant le survol ; le carnet y est rangé. |
| ACC-10 | P3 | Dans un sous-dossier, maintenir puis glisser un carnet sur « Dépose ici pour sortir… ». | Le carnet remonte d'un niveau. |
| ACC-11 | P2 | Nouveau carnet : titre, vignettes de couleur, style, police, papier, ton, portrait/paysage, défilement. Créer. | Grande fenêtre lisible (mode sombre compris : texte foncé sur fond clair) ; toutes les vignettes réagissent ; le carnet créé respecte les choix. |
| ACC-12 | P2 | Corbeille : supprimer un carnet, ouvrir la corbeille, le restaurer. | Le carnet revient intact. |
| ACC-13 | P3 | Tirer l'accueil vers le bas. | Rafraîchissement sans erreur. |
| ACC-14 | P2 | *(Horizons 2026)* Modifier un dossier › **Forme** : Classique, Pochette, Onglets, Classeur, Galet, Boîte ; couleurs de chaque famille, dont *Nuage* et *Glacier* ; icône symbole, pictogramme vétérinaire, emoji, groupe *Matières et passions*. OK. | La forme choisie s'affiche à l'accueil, dans *Déplacer vers…* et dans la fiche ; l'icône est centrée et lisible (foncée sur couleur claire, sur l'étiquette pour la Boîte) ; *Classique* reste identique à avant. Sur un appareil plus ancien (synchro), le dossier s'affiche en classique sans erreur. |
| ACC-15 | P2 | *(Horizons 2026)* Fiche d'un dossier : descendre jusqu'aux groupes **Biologie, Anatomie, Chimie, Physique, Terre et univers, Mathématiques**, puis **Animaux, Lettres et langues, Histoire et société, Vie étudiante, Arts et sport** ; choisir une icône de chaque groupe, sur chaque forme de dossier, avec une couleur foncée puis claire (*Nuage*). | 90 icônes nettes et reconnaissables, identiques à la planche ; trous visibles (yeux du crâne, fenêtre de la fusée…) ; blanches sur couleur foncée, foncées sur couleur claire ; VoiceOver lit leur nom. |

## 4. Carnet : navigation, onglets, volet des pages (CAR)

| ID | P | Étapes | Résultat attendu |
|---|---|---|---|
| CAR-01 | P1 | Ouvrir un carnet, faire défiler, zoomer à deux doigts. | Fluide ; l'encre, le texte et les PDF restent nets au zoom. |
| CAR-02 | P2 | ＋ des onglets : parcourir dossiers et sous-dossiers, ouvrir un carnet. | Nouvel onglet ; l'onglet actif a la couleur de la barre. |
| CAR-03 | P2 | ＋ des onglets › Importer un PDF depuis Fichiers. | Progression affichée ; le PDF s'ouvre dans un nouvel onglet. |
| CAR-04 | P1 | Écrire, puis **✕** de l'onglet (sans attendre). | L'onglet se ferme sans confirmation ; en rouvrant, le dernier trait est là. |
| CAR-05 | P1 | Volet des pages ▤ : toucher une page. | La page s'affiche. |
| CAR-06 | P2 | Volet : **maintenir** une page puis la glisser entre deux autres. | Un **trait vertical** montre l'emplacement ; la page y est déplacée. Toucher simple : pas de déplacement. |
| CAR-07 | P3 | Volet : ruban 🔖 d'une page, puis filtre 🔖. | Seules les pages marquées s'affichent. |
| CAR-08 | P2 | Volet : ⌄ sous une page › ajouter avant/après, dupliquer, pivoter, copier puis coller après, effacer, corbeille. | Chaque action fait ce qu'elle dit ; « Annuler » revient en arrière. |
| CAR-09 | P3 | Volet : sélection ✓ de plusieurs pages › Exporter / Pivoter. | Appliqué aux pages cochées. |
| CAR-10 | P2 | Tirer au-delà de la dernière page jusqu'à remplir l'icône. | Une page du type courant est ajoutée. |
| CAR-11 | P2 | 📄＋ › « Comme cette page ». | Une page du même type est ajoutée **juste après** la page affichée. |
| CAR-12 | P3 | ⋯ › Défilement horizontal, puis vertical. | Les pages se placent côte à côte, puis à la suite. |
| CAR-13 | P3 | Pincer ou glisser depuis le bord. | On ne quitte pas le carnet par erreur (seulement par 🏠). |
| CAR-14 | P2 | Pincer fort pour dézoomer. | On voit plusieurs pages à la fois (jusqu'à ≈ 1/5 de la largeur) ; zoomer à nouveau revient net. |
| CAR-15 | P1 | Coller une grande image (ou un très long texte), agrandir une photo jusqu'au bas de la page. | **La page ne s'allonge jamais** : l'objet est réduit ou remonté dans la page ; un long texte réduit sa police ; rien n'est coupé. |
| CAR-16 | P1 | Créer une page clavier en couleur Nuit ; tirer après la dernière page. Puis une page quadrillée en paysage : 📄＋ › Comme cette page. Puis volet des pages › appui long › Ajouter une page avant / après. | Chaque nouvelle page reprend la page d'avant : clavier Nuit → clavier Nuit (le clavier s'ouvre) ; quadrillé paysage → quadrillé paysage ; après la couverture ou une page de PDF : papier et orientation du carnet. Les autres papiers restent au choix dans 📄＋. |

## 5. Écriture au stylet (STY)

Faire ces tests avec **GPen T**. Vérifier la migration de l'ancien choix Natif vers GPen T et la lecture/édition/export des anciennes encres.

| ID | P | Étapes | Résultat attendu |
|---|---|---|---|
| STY-01 | P1 | [Pencil] Écrire 2 minutes en continu (mots liés, rapides, « mmmm », « elle », boucles). | **Aucun trait ne disparaît**, ni pendant ni après. |
| STY-02 | P1 | [Pencil] Écrire vite un long mot. | Aucun retard visible : la pointe du trait reste sous le stylet. |
| STY-03 | P1 | [Pencil] Zoomer fort, écrire. | Trait **net pendant** l'écriture (pas de crénelage), identique après le lever. |
| STY-04 | P1 | Écrire avec chaque pastille d'épaisseur, en bille, plume et pinceau. | Même épaisseur pendant et après le lever ; la pastille 3 (1,2 pt) est une écriture normale ; même échelle pour les 3 stylos. |
| STY-05 | P1 | Curseur d'épaisseur : tout à gauche, tout à droite. | GPen T : 0,6–300 pt (environ demi-page A4), taille optique à vérifier ; natif : plage précédente. |
| STY-06 | P2 | Lissage 0 %, puis 100 % : tracer un cercle à main levée. | 0 % : tracé brut ; 100 % : cercle bien arrondi ; aucun retard dans les deux cas. |
| STY-07 | P2 | Stylo plume : traits horizontaux et verticaux. | Épaisseur différente selon le sens (bec biseauté), début du trait adouci. |
| STY-08 | P2 | Stylo pinceau : appuyer plus ou moins. | S'épaissit en appuyant. |
| STY-09 | P2 | Options › couper Pression, puis Inclinaison. | Trait d'épaisseur constante / forme indépendante de l'angle. |
| STY-10 | P2 | Tracer un trait, garder le stylet immobile ½ s, puis bouger sans lever. | Le trait devient une ligne droite (ou cercle, rectangle, triangle) ; elle suit la pointe, l'origine reste fixe. |
| STY-11 | P3 | Options › Lignes droites ; Pointillés. | Chaque trait est droit / en tirets. |
| STY-12 | P1 | Gribouiller **au moins 4 allers-retours serrés** sur un mot. | Le mot et le gribouillage disparaissent ; message « Effacé par gribouillage » ; Annuler les remet. |
| STY-13 | P2 | Options › couper « Gribouiller pour effacer », gribouiller. | Le gribouillage reste un trait normal. |
| STY-14 | P1 | Gomme partielle puis trait entier. | Efface une partie du trait / le trait entier ; rien d'autre. |
| STY-15 | P3 | [Pencil 2/Pro] Double-tap sur le Pencil. | Passe à la gomme puis revient. |
| STY-16 | P2 | ⋯ › Dessiner avec le doigt : écrire au doigt ; défiler à deux doigts. | Le doigt écrit ; deux doigts font défiler. |
| STY-17 | P1 | Pendant qu'une photo est lue ou que l'IA écrit ses notes, écrire en continu. | Aucun trait interrompu ni disparu. |

## 6. Surligneur (SUR)

| ID | P | Étapes | Résultat attendu |
|---|---|---|---|
| SUR-01 | P1 | Écrire un mot en noir, le surligner en jaune fluo. | Le papier autour devient jaune vif ; le mot reste **noir et net**, sans altération de couleur. |
| SUR-02 | P2 | Surligner un mot écrit en bleu, et le texte d'une diapo photographiée. | Encre manuscrite bleue conservée ; texte de photo toujours lisible. |
| SUR-03 | P1 | Un passage, puis un deuxième passage après levée ; vérifier les bords et la superposition. | Extrémités rondes, passage uniforme, zone commune plus saturée. Repasser sans lever et croiser son propre tracé : opacité uniforme ; uniquement les gestes distincts se cumulent. |
| SUR-04 | P2 | Gomme sur un surlignage. | Il s'efface (pendant la gomme, le surlignage passe sous l'écriture). |
| SUR-05 | P3 | Page papier Nuit : surligner. | Visible, sous l'écriture. |
| SUR-06 | P2 | Exporter la page en PDF. | Même rendu qu'à l'écran. |
| SUR-07 | P3 | Couleurs : 10 fluo ; palette « Surligneurs doux » disponible. | Couleurs vives par défaut ; les pastels sont dans la palette. |
| SUR-08 | P1 | Barre flottante (stylo actif) : toucher le feutre entre le stylo et la gomme ; changer de couleur ; le retoucher ; toucher le stylo. | On surligne ; l'icône prend la couleur choisie, à la même taille que celle du stylo ; 2e toucher = options (stabilisation, lignes droites) ; retour au stylo. Plus de surligneur dans la barre du haut, le stylo y reste allumé. |

## 7. Couleurs et palettes (COU)

| ID | P | Étapes | Résultat attendu |
|---|---|---|---|
| COU-01 | P2 | Toucher une couleur, puis la retoucher. | Choisie ; au 2ᵉ toucher, la fenêtre des couleurs s'ouvre. |
| COU-02 | P2 | Barre flottante : maintenir une couleur, la glisser. | Un **trait vertical** montre où elle ira (pas de « + ») ; elle y est déposée ; un simple toucher ne la déplace jamais. |
| COU-03 | P3 | Fenêtre des couleurs : créer (＋), modifier la couleur choisie, appliquer une palette, enregistrer sa palette ; mode *Modifier* : ⊖ retire. | Chaque action fonctionne ; une palette intégrée modifiée crée « Ma palette ». |
| COU-04 | P2 | *(Horizons 2026)* Fenêtre des couleurs › palettes standards › *Voir toutes* : *Sarcelle 2026*, *Bleu lumineux 2027*, *Terre radiante 2028*, *Chromatique*, *Éditorial*, *Fruits et fleurs*, *Néon doux (nuit)*, *Surligneurs 2026*. Appliquer chacune ; écrire sur papier blanc, crème et Nuit. | 8 couleurs par palette d'encres (10 pour les surligneurs) ; encres bien lisibles sur papier clair, *Néon doux* lisible sur papier Nuit ; une palette standard modifiée crée « Ma palette ». |
| COU-05 | P1 | Fenêtre des couleurs, bandeau du haut : faire défiler ; toucher une couleur ; maintenir une couleur et la glisser de deux cases ; la glisser vers le bas jusqu'à la zone rouge et lâcher ; *Ajouter des couleurs d'une palette* : toucher une couleur, la retoucher, *Tout ajouter*. | Le bandeau défile ; anneau sur la couleur touchée. Pendant le glissé : la couleur grossit, les voisines s'écartent, un **trait vertical** montre la place, **la palette ne bouge jamais** ; au lâcher, la couleur glisse à sa place. Vers le bas : la zone *Glisse ici pour retirer* devient rouge pleine (*Relâche pour retirer*), les suivantes se resserrent, la couleur disparaît ; la dernière couleur ne peut pas être retirée. Ajout : coche sur la couleur, aperçu mis à jour, ajoutée à la fin sans doublon ; retoucher la retire. |
| COU-06 | P3 | Barre flottante : maintenir une couleur, la glisser de trois cases, lâcher. | La couleur déposée glisse jusqu'à sa nouvelle place ; aucune autre couleur ne semble repartir en arrière. |

## 8. Objets, sélection, copier/coller (OBJ)

| ID | P | Étapes | Résultat attendu |
|---|---|---|---|
| OBJ-01 | P1 | Toucher une photo de diapo (n'importe quel outil). | Elle est sélectionnée : cadre, poignées, mini-barre. Toucher ailleurs : retour à l'outil. |
| OBJ-02 | P2 | Glisser, tirer un coin, poignée ronde de rotation. | Déplacée, redimensionnée, pivotée (crans de 15°). |
| OBJ-03 | P2 | Zoomer fort puis dézoomer, avec une photo sélectionnée. | Mini-barre et poignées **gardent la même taille à l'écran**. |
| OBJ-04 | P1 | Lasso libre puis rectangle : mordre une extrémité d'un trait et le coin d'une image ou d'une forme ; laisser un voisin hors contact. | Chaque objet touché est sélectionné en entier, voisin intact ; déplacer, redimensionner, couleur. |
| OBJ-05 | P2 | Mini-barre : Dupliquer, Supprimer, ✓. | Copie décalée ; suppression ; fin de sélection. |
| OBJ-06 | P2 | Toucher un tableau au doigt. | Sélectionné avec ses réglages (en-tête, couleurs, + ligne, + colonne, Écrire). |
| OBJ-07 | P2 | Mini-barre de la photo : Rogner, Modifier le texte, Assistant IA, texte affiché/masqué. | Chaque bouton ouvre le bon outil. |
| OBJ-08 | P1 | Sélectionner une photo › 📄 Copier › ⋯ › Coller sur une autre page. | La photo (avec son texte) arrive sélectionnée ; la glisser à sa place. |
| OBJ-09 | P2 | Couper (✂️) de l'encre au lasso, coller dans **un autre carnet** (autre onglet). | L'encre disparaît de l'origine, apparaît dans l'autre carnet. |
| OBJ-10 | P2 | Copier une zone de texte, coller dans Notes (app Apple). | Notes reçoit le texte (et l'image). |
| OBJ-11 | P3 | Copier une image dans Photos ou Safari, ⋯ › Coller dans un carnet. | L'image est collée, sélectionnée. |
| OBJ-12 | P1 | Sélectionner une photo ; tirer le **milieu du côté droit**, puis le **milieu du bas**. | La photo s'élargit seulement, puis s'allonge seulement (image étirée). Les coins gardent les proportions. |
| OBJ-13 | P1 | Objet sélectionné : glisser un doigt **à côté** de l'objet ; puis glisser un doigt **posé sur** l'objet. | À côté : les pages défilent, l'objet reste sélectionné. Sur l'objet : l'objet se déplace, la page ne défile pas. |
| OBJ-14 | P1 | Sélectionner un objet collé au bord (haut, bas, gauche, droite) de la page, puis toucher la mini-barre, un coin, la poignée de rotation. | Mini-barre et poignées sont dans la page et réagissent toutes au toucher. |
| OBJ-15 | P2 | Glisser un objet en dehors de la page (en bas, sur le côté). | Il revient dans la page (ou passe sur la page voisine s'il est lâché dessus). |

## 9. Zones de texte (TXT)

| ID | P | Étapes | Résultat attendu |
|---|---|---|---|
| TXT-01 | P2 | Outil Texte (ABC) : toucher la page, taper. | Une zone apparaît, le texte s'écrit. |
| TXT-02 | P2 | Poignées ✥ (déplacer), ↔ (élargir), × (supprimer) ; couleur et taille en bas. | Fonctionnent ; poignées à taille constante quel que soit le zoom. |
| TXT-03 | P2 | Zone de notes de l'IA (fond lavande) : la toucher, la déplacer, tirer un coin. | Elle se déplace et s'élargit ; **la taille de police ne change pas** avec la largeur. |
| TXT-04 | P2 | Descendre une zone de l'IA tout en bas de la page. | Sa police se réduit pour tenir dans la page (minimum 6 pt) ; remontée, elle reprend sa taille. |
| TXT-05 | P1 | Zone de texte sélectionnée (au doigt ou au lasso) : tirer le milieu du côté droit, puis le milieu du bas ; outil Texte : poignée ↕. | Plus large : le texte se réorganise. Plus haute : place vide sous le texte. **La taille du texte ne change pas** ; jamais plus petite que son texte. |
| TXT-06 | P2 | Outil Texte : taper un long texte dans une zone en bas de la page. | La police s'ajuste pour que tout reste dans la page. |

## 10. Tableaux (TAB)

| ID | P | Étapes | Résultat attendu |
|---|---|---|---|
| TAB-01 | P2 | ▦ : glisser sur la grille pour choisir la taille, en-tête et couleur. | Le tableau inséré a la bonne taille et le bon en-tête. |
| TAB-02 | P2 | Outil Texte : écrire dans les cases. | Le texte s'écrit ; la ligne s'agrandit. |
| TAB-03 | P3 | Réglages du tableau : bordure, en-tête, + ligne / + colonne, redimensionner, pivoter. | Appliqués. Tableau possible sur la page de couverture. |

## 11. Pages « écriture clavier » (CLA)

| ID | P | Étapes | Résultat attendu |
|---|---|---|---|
| CLA-01 | P1 | Taper vite plusieurs phrases. | Aucun retour en arrière, aucune lettre perdue. |
| CLA-02 | P1 | Écrire une ligne, mettre le curseur au début (sans sélection), Styles › Titre. Répéter 3 fois. | La ligne devient un Titre **une fois** ; elle ne grossit plus aux répétitions ; « Titre » reste affiché. |
| CLA-03 | P2 | Taille : − / +, curseur de la barre, toucher le chiffre › tailles prêtes. | La taille change ; le panneau propose 10 à 64 pt. |
| CLA-04 | P2 | Police, B I U S, couleur, alignement, interligne, marges, puces. | Appliqués au texte sélectionné ou à la frappe ; les icônes B/I/U montrent l'état. |
| CLA-05 | P1 | Taper jusqu'en bas de la page, continuer ; puis effacer. | Le texte continue sur la page suivante (créée) ; en effaçant, la suite remonte. |
| CLA-06 | P2 | Insérer › Saut de page, Saut de section, Table des matières (3 sortes). | Corrects ; la table liste les titres (avec pages / numérotée). |
| CLA-07 | P2 | Annuler / Rétablir après avoir tapé. | Le texte tapé est annulé / rétabli. |
| CLA-08 | P3 | Thèmes d'écriture : changer de thème ; appui long sur un style › Redéfinir. | Les styles suivent le thème ; un thème perso est créé. |
| CLA-09 | P3 | Stylo sur une page clavier. | L'encre se pose par-dessus le texte ; retour au clavier possible. |

## 12. Photos de diapos (PHO)

| ID | P | Étapes | Résultat attendu |
|---|---|---|---|
| PHO-01 | P1 | 📷 : viser une diapo projetée. | Contour suivi ; capture automatique après ≈ 1 s d'immobilité ; la diapo arrive rognée sur la page. |
| PHO-02 | P2 | Toucher l'écran sur une autre diapo ; mode Sélection. | La diapo touchée est suivie ; en Sélection, on entoure soi-même la zone. |
| PHO-03 | P2 | Après la photo : texte lu sous la diapo ; le toucher pour corriger sur place. | Texte dans le bon ordre (titre, colonnes) ; modifiable directement. |
| PHO-04 | P1 | Photo d'une diapo très chargée en texte. | La page ne s'allonge pas démesurément : le texte rétrécit pour tenir (≥ 6 pt), rien n'est coupé. |
| PHO-05 | P2 | Sélectionner la photo, tirer la poignée **Aa** à droite du texte ; puis bouton **Aa** › Automatique. | La taille du texte change seule (taille affichée pendant le geste) ; Automatique revient au réglage auto. |
| PHO-06 | P2 | Redimensionner la photo après avoir choisi une taille de texte. | La taille de texte choisie ne change pas. |
| PHO-07 | P2 | 🖼 Galerie : ajouter une image, la toucher › Lire le texte. | Elle devient une diapo (texte lu) à la même place. |
| PHO-08 | P3 | Réglages › Pages › Texte sous les photos : 8 puis 16 pt. | Le texte des photos suit. |
| PHO-09 | P1 | Réglages par défaut (app neuve) : photographier une diapo depuis la page 3 d'un carnet. | La photo arrive **sur la page 3** (sous le contenu, sinon en haut) ; **pas de texte sous la photo**, **pas de notes de l'IA**. |
| PHO-10 | P1 | Photographier une diapo très colorée (retouche désactivée, par défaut). | Couleurs identiques à la photo prise ; seule la perspective est redressée. Retouche activée : lumière/contraste seulement, couleurs inchangées. |
| PHO-11 | P2 | Réglages › Photos de diapo : « Afficher le texte… » activé ; puis ⋯ › Carnet : désactivé pour ce carnet. | Activé : texte sous les nouvelles photos. Le choix du carnet l'emporte sur le réglage général. |
| PHO-12 | P2 | Diapo avec schéma + texte ; « Garder le texte des schémas » activé puis désactivé (Réglages ou ⋯ › Carnet). | Activé : étiquettes du schéma dans le texte affiché. Désactivé : seulement le texte de la diapo ; tout reste enregistré (recherche, IA). |
| PHO-13 | P2 | Viser une diapo de loin (fond d'amphi), de côté, puis avec un cadre (tableau, fenêtre) autour. | La diapo est trouvée et suivie, plutôt que le cadre ou un objet carré. |
| PHO-14 | P3 | Réglages › Placement : « Une par page », puis « Sous le contenu, sinon nouvelle page ». | Chaque choix place la photo comme décrit. Sur la couverture, la photo va sur une autre page. |

## 13. IA : notes, assistant, volet (IA)

Nécessite une clé IA (Réglages › IA).

| ID | P | Étapes | Résultat attendu |
|---|---|---|---|
| IA-01 | P2 | Photo d'une diapo (notes « sur la page »). | Les notes arrivent dans une **zone de texte** sous la photo (gras, fond lavande). |
| IA-02 | P2 | Bouton 📝 de la mini-barre de la photo. | Retire puis remet la zone de notes. |
| IA-03 | P2 | ⋯ › Carnet › couper « Notes de l'IA après chaque photo », prendre une photo. | Aucune note générée dans ce carnet ; les autres carnets ne changent pas. |
| IA-04 | P2 | Assistant IA d'une photo › ajouter une réponse à la page. | Elle arrive dans une zone de texte de l'IA, déplaçable. |
| IA-05 | P2 | Mode cours › Notes de l'IA « Dans le volet » ; prendre une photo ; bouton ✨. | Le volet s'ouvre à droite avec les notes ; **rien** n'est ajouté sur la page. |
| IA-06 | P2 | Dans le volet : poser une question. | Réponse en français, sur la diapo ; la conversation est gardée en rouvrant le carnet (et sur l'autre appareil). |
| IA-07 | P3 | Volet › ⋯ : Copier tout, Exporter, Poser les notes dans la page, Effacer ; appui long sur une réponse › Poser dans la page. | Chaque action fonctionne. |
| IA-08 | P3 | Volet fermé / ouvert avec ✨ ; changer de page. | Le volet suit la page affichée. |

## 14. Mode cours (COURS)

| ID | P | Étapes | Résultat attendu |
|---|---|---|---|
| COURS-01 | P1 | [2 appareils] Bibliothèque iCloud sur les deux. iPhone : ⋯ › Mode cours… › Cet appareil filme, **Continu**. iPad : même carnet ouvert. Faire défiler 5 diapos (ou des pages à l'écran d'un ordinateur). | Chaque nouvelle diapo est prise une fois ; elle arrive sur l'iPad en quelques secondes, avec « Nouvelle diapo reçue · Voir ». |
| COURS-02 | P1 | Laisser la même diapo 1 minute. | **Aucun doublon.** |
| COURS-03 | P2 | Ne pas toucher l'iPhone 20 s. | Écran assombri, la capture continue ; un toucher rallume. L'iPhone ne se verrouille pas. |
| COURS-04 | P2 | Pause, changer de diapo, Reprendre. | Rien n'est pris pendant la pause. |
| COURS-05 | P1 | [iPhone] « Quand je veux » : déclencher 2 photos. | Chacune part aussitôt dans le carnet (et sur l'iPad). |
| COURS-06 | P2 | « Rogner » désactivé, prendre une photo. | La photo entière est gardée. |
| COURS-07 | — | *Remplacé par COURS-20 à 31 (pages à cadres).* Ancien carnet en « Photo au-dessus » : ses fiches restent telles quelles. | Rien ne bouge. |
| COURS-08 | — | *Remplacé par COURS-20 à 31.* Ancien carnet en « Photo à gauche » : idem. | Rien ne bouge. |
| COURS-09 | P2 | [iPad] Écrire pendant qu'une diapo arrive. | Le trait en cours n'est pas interrompu ; « Voir » emmène à la nouvelle fiche quand on veut. |
| COURS-10 | P3 | iPad seul : Mode cours › Cet appareil filme. | Même fonctionnement sur l'iPad. |
| COURS-11 | P3 | Mode cours › J'ai le PDF du prof. | Import du PDF ; le volet IA marche sur ces pages. |
| COURS-12 | P2 | Mode cours continu pendant 2 h (vrai cours), iPhone posé, sans le toucher. | L'écran s'assombrit après 20 s et reste assombri ; l'iPhone ne se verrouille jamais ; toutes les diapos arrivent. Batterie : noter le % perdu (branché et non branché) ; pas de chauffe excessive (message « appareil trop chaud » absent). |
| COURS-38 | P1 | Continu, une diapo déjà prise : passer devant l'écran, s'arrêter 30 s devant, repartir ; recommencer en se plaçant dans le faisceau du projecteur. | **Aucune nouvelle photo** pour une personne seule devant la diapo. Avec l'ombre portée du projecteur : noter si une photo supplémentaire apparaît (limite connue RG-152). |
| COURS-39 | P1 | Rester devant l'écran, faire changer la diapo, rester 10 s, puis s'écarter. | Une photo de secours est prise tout de suite (marquée à vérifier) ; dès que la vue se dégage, elle est **remplacée** par une photo sans personne ; une seule diapo dans le carnet. |
| COURS-40 | P1 | Rester devant la diapo masquée jusqu'au changement suivant. | Pas de rafale de photos pendant l'attente ; le secours est envoyé quand la diapo suivante arrive. |
| COURS-41 | P2 | Écran LCD/OLED avec bandes visibles à l'aperçu ; écran noir ou transition entre deux diapos. | Bandes : aucune photo en double. Écran noir : jamais photographié. |
| COURS-42 | P2 | Écran assombri : vérifier que l'aperçu est figé derrière le voile, puis toucher pour rallumer. | Rallumage immédiat, aperçu fluide ; les diapos changées pendant la veille ont bien été prises. |
| COURS-43 | P2 | Pendant le cours : ouvrir une autre app qui filme (FaceTime) ou passer en Split View, puis revenir. | Message « Caméra en pause… » puis reprise automatique ; aucune photo perdue, aucun doublon. |
| COURS-20 | P1 | ⋯ › Carnet › Mode cours… | Trois rôles : « Je photographie seulement », « Je photographie et j'écris », « J'écris, les diapos arrivent » (sur Mac : seulement le dernier). « Je photographie seulement » grise la page (elle se règle sur l'appareil qui écrit). |
| COURS-21 | P1 | Changer Portrait / Paysage, 1 à 4 diapos, 16:9 / 4:3 / Portrait, Stylet / Clavier. Commencer le cours. | L'aperçu change à chaque choix. Nouvelle page : diapos à gauche (portrait) ou en haut (paysage), notes alignées à droite ou dessous, marges réduites ; « Diapo suivante » sur le premier cadre. |
| COURS-22 | P1 | Une diapo : Grande, puis Compacte. | Grande : la diapo dans la moitié haute, les notes dessous. Compacte : cadre en haut à gauche, notes à côté puis sur toute la largeur. |
| COURS-23 | P1 | « Je photographie et j'écris » : 📷 cinq fois (3 diapos par page) ; puis galerie › 2 photos comme diapos. | Chaque photo va dans le cadre suivant ; page pleine → nouvelle page à cadres. Les photos de la galerie aussi. Le texte de la diapo n'est pas affiché dessous (lu quand même, pour l'IA et la recherche). |
| COURS-24 | P1 | [2 appareils] iPhone « Je photographie seulement », iPad « J'écris, les diapos arrivent », même carnet. | Les diapos de l'iPhone remplissent les cadres de l'iPad dans l'ordre, sans doublon ni cadre sauté. |
| COURS-25 | P1 | Toucher une diapo, la glisser sur un autre cadre ; puis la lâcher dans les notes ; puis tirer une poignée. | Elles s'échangent. Lâchée hors d'un cadre : elle revient dans le sien. Poignées : elle garde ses proportions et reste ajustée au cadre. |
| COURS-26 | P2 | Toucher une diapo › « Sortir du cadre » ; puis « Mettre dans un cadre ». | Photo libre, décalée (déplaçable, redimensionnable) ; puis de nouveau dans le premier cadre libre de la page. |
| COURS-27 | P2 | Rogner une diapo encadrée ; écrire et surligner dessus. | La nouvelle image se réajuste au cadre ; l'encre et le surlignage restent par-dessus. |
| COURS-28 | P2 | Paysage, 4 diapos : zoomer au maximum sur une diapo. | Image nette (photo en pleine résolution). |
| COURS-29 | P2 | Notes Clavier : outil Texte, toucher la zone de notes de la 2e diapo, taper. | La zone de texte se cale dans la zone de notes (sa largeur), alignée sur la diapo. |
| COURS-30 | P2 | Mode cours… › Arrêter le mode cours, puis 📷. | Les photos sont de nouveau libres (placement habituel). Les pages à cadres restent. |
| COURS-31 | P2 | Exporter en PDF un carnet avec des pages à cadres. | Zones de notes légères visibles, pas de pointillés ni « Diapo suivante ». |
| COURS-32 | P1 | Bibliothèque › **＋ › Nouveau cours avec diapos** (aussi : appui long sur un dossier › *Nouveau cours avec diapos dans ce dossier* ; bibliothèque vide › *Nouveau cours avec diapos* ; ou Nouveau carnet › Type : **Cours avec diapos**) : paysage, 2 diapos ; Créer. Puis Mode cours… | Même rôle, aperçu, options de page et IA dans la création et le carnet. Le carnet s'ouvre sur une page à cadres vide. Le mode Diapos et notes reprend ce choix (2 diapos, paysage) et ne demande que le rôle. |
| COURS-33 | P1 | Accueil › Caméra déportée ; appui long sur l'icône Sidenotes › Caméra déportée ; puis menu d'un carnet › Photographier dans ce carnet. | Les deux raccourcis déportés ouvrent directement le jumelage sans carnet local. La capture locale explicite ouvre la caméra du carnet, Terminer revient au carnet. |
| COURS-36 | P1 | iPad : ouvrir un carnet local › Diapos et notes › J'écris, les diapos arrivent. iPhone : bibliothèque vide ou indépendante › Caméra déportée. Désactiver Internet et déconnecter les deux appareils de tout point d'accès commun, garder Wi-Fi actif. | Appareil détecté, comparaison des codes sur les deux écrans, confirmation du carnet. Envoyer plusieurs photos manuelles/automatiques, cadres ordonnés et photos originales conservées, aucune interruption du Pencil ni changement de page forcé. Aucun iCloud/carnet miroir. Reconnexion au même carnet sans nouveau code. |
| COURS-37 | P1 | Couper la connexion pendant plusieurs captures, fermer/réouvrir l'iPhone, reconnecter ; interrompre la connexion après réception avant ACK ; changer de carnet récepteur, refuser le code, ouvrir deux récepteurs, provoquer échec de sauvegarde. | File durable jusqu'à ACK de sauvegarde, reprise ordonnée, UUID stable sans doublon, aucune redirection vers un autre carnet, refus/erreurs visibles, dernier cliché non enregistré gardé en mémoire et capture mise en pause. Aucun droit de partage du carnet. |
| COURS-34 | P1 | Carnet en mode cours (paysage, 4 diapos) : sur une page de cours, tirer après la dernière page ; puis, depuis une page ordinaire, 📄＋ › **Page de cours**. | La nouvelle page a les mêmes cadres (4 en paysage). « Page de cours » ajoute une page à cadres après la page affichée, même si celle-ci n'en est pas une ; absent si le carnet n'a jamais eu le mode cours. |
| COURS-35 | P2 | Options de la page de cours (création ou Mode cours…) : désactiver **Encadré violet autour des zones de notes**. | L'aperçu et toutes les pages de cours n'ont plus la teinte ni le bord violets sur la partie écriture (les lignes du papier restent). Réactiver : ils reviennent. Préférence de l'appareil (l'iPad et le Mac peuvent différer). |

## 15. PDF (PDF)

| ID | P | Étapes | Résultat attendu |
|---|---|---|---|
| PDF-01 | P1 | Accueil › ⬇︎📄 : importer un PDF de cours (10 à 50 pages). | Progression « Import des pages » ; toutes les pages, dans l'ordre ; on écrit dessus. |
| PDF-02 | P1 | Zoomer fort sur une page PDF. | Texte du PDF **net**. |
| PDF-03 | P2 | Importer un PDF **scanné**. | « Lecture du texte » s'affiche ; la recherche retrouve ensuite des mots de ce PDF. |
| PDF-04 | P2 | Importer un PDF d'iCloud Drive pas encore téléchargé. | Il est rapatrié et importé. |
| PDF-05 | P2 | Importer un PDF protégé par mot de passe. | Message clair (pas d'échec silencieux). |
| PDF-06 | P3 | PDF avec des pages pivotées. | Pages à l'endroit. |
| PDF-07 | P2 | Dans un carnet : 📄＋ › Importer un PDF ; écrire pendant l'import. | Pages ajoutées après la page affichée ; l'écriture n'est pas bloquée. |

## 16. Pages, papier, couverture (PAG)

| ID | P | Étapes | Résultat attendu |
|---|---|---|---|
| PAG-01 | P2 | 📄＋ : chaque type (vierge, ligné, quadrillé, pointillé, clavier) et chaque ton (blanc, granuleux, crème, nuit). | Aperçus fidèles ; la page ajoutée correspond. |
| PAG-02 | P3 | ⋯ › Passer la page en paysage / portrait. | La page change d'orientation ; les nouvelles pages suivent. |
| PAG-03 | P3 | ⋯ › Page de couverture ; styles ; image ou tableau sur la couverture. | Appliqués ; image et tableau possibles. |
| PAG-04 | P1 | Nouveau carnet avec couverture : « Étiquette du titre » › Auto, Carte, Pastille, Étiquette, Ruban, Cadre, Aucune (avec chaque style). | Chaque vignette montre la couverture telle qu'elle sera ; l'aperçu en haut suit le choix ; le carnet créé a cette étiquette. Auto = la couverture d'avant, inchangée. |
| PAG-05 | P2 | Carnet ouvert : ⋯ › Carnet › Étiquette du titre ; et accueil › ⋯ › Personnaliser la couverture. | La couverture change tout de suite ; même choix sur l'autre appareil (synchro). |
| PAG-06 | P1 | Zoomer fort sur la couverture (titre, date, étiquette). | Le titre reste **net** à tous les zooms (plus pixellisé). |
| PAG-07 | P1 | *(Horizons 2026)* Nouveau carnet avec couverture : styles **Aurore, Bauhaus, Topographie, Arche, Onde, Risographie**, avec une couleur de chaque famille (profonde et claire, ex. *Sarcelle profonde*, *Nuage*, *Citron vert*), titre court puis long (4 lignes). | Aperçu fidèle à la planche `docs/design/proposals/collection-2026.html` ; titre toujours lisible (clair sur fond foncé, foncé sur fond clair ou papier) et jamais coupé (il rétrécit) ; aucune vignette vide. |
| PAG-08 | P1 | *(Horizons 2026)* Étiquettes **Onglet, Tampon, Ticket, Post-it, Givre, Trait** sur un style historique (Classique, Bandeau), un style Studio (Édition) et un style Horizons (Onde, Bauhaus), papier blanc puis Nuit. | Chaque étiquette s'affiche entière et à sa place ; Tampon et Trait prennent la couleur du texte de la couverture ; les étiquettes pleines restent lisibles (texte clair sur papier Nuit). |
| PAG-09 | P2 | *(Horizons 2026)* Exporter en PDF un carnet à couverture Topographie puis Risographie ; zoomer fort sur la couverture dans l'app. | Courbes, vagues et trame nettes (vectorielles) ; le grain reste discret ; titre net. |

## 17. Annuler / rétablir (ANN)

| ID | P | Étapes | Résultat attendu |
|---|---|---|---|
| ANN-01 | P1 | Écrire 3 traits, Annuler 3 fois, Rétablir 3 fois. | Chaque trait part puis revient. Boutons grisés quand il n'y a plus rien à annuler / rétablir. |
| ANN-02 | P2 | Annuler après : déplacement d'objet, suppression, collage, effacement par gribouillage. | Chaque action est annulée. |
| ANN-03 | P1 | **Deux tapes rapides à deux doigts** ; puis **à trois doigts**. | Annulé (« ↶ Annulé ») ; rétabli (« ↷ Rétabli »). |
| ANN-04 | P3 | ⋯ › Carnet › couper l'option, refaire ANN-03. | Plus d'effet. |

## 18. Export (EXP)

| ID | P | Étapes | Résultat attendu |
|---|---|---|---|
| EXP-01 | P2 | ⤴ ou ⋯ › PDF ; parcourir et zoomer dans l’aperçu puis partager ; refaire et fermer. | Le fichier PDF réel est prévisualisé, partage explicite et fermeture sans envoi ; pages conformes. |
| EXP-02 | P3 | ⋯ › PNG ; ⋯ › .sidenotes. | Fichiers créés ; le .sidenotes se réimporte (Accueil › ＋ › Importer). |
| EXP-03 | P3 | ⋯ › Exporter ; consulter les pages et réglages. | Goodnotes (bêta), PDF, PNG et Sidenotes ; aucun envoi automatique de nouvelles pages, aucun indicateur d’envoi obsolète. La sélection manuelle reste disponible. |
| EXP-04 | P2 | ⋯ › Goodnotes (bêta) ; importer comme un nouveau carnet. | Toutes les pages, dimensions, orientation et ordre conservés ; l'original reste intact, statut d'envoi inchangé. |
| EXP-05 | P2 | Dans Goodnotes, déplacer et effacer les traits et le surligneur, modifier une zone de texte, déplacer une photo/image. | Objets compatibles éditables indépendamment, pas de duplicata incrusté. |
| EXP-06 | P2 | Papier quadrillé, ligné, pointillé, Nuit ; pages PDF, tableau et objets pivotés. | Fond fidèle aux dimensions, lignes horizontales jusqu'aux bords ; objets complexes visibles (non éditables), aucune page perdue. |
| EXP-07 | P2 | Dessiner une courbe, effacer partiellement, exporter ; essayer une photo manquante. | L'encre effacée ne revient pas ; un média manquant entraîne un message d'erreur, pas un export incomplet. |
| EXP-08 | P2 | Exporter un carnet avec texte Unicode, notes IA et images, comparer au PDF classique. | Texte visible conservé ; limitations de largeur/alpha/styles connues et annoncées. |

## 19. Synchro et sauvegardes (SYN)

| ID | P | Étapes | Résultat attendu |
|---|---|---|---|
| SYN-01 | P1 | Écrire, attendre 20 min après le premier changement et finir le geste, puis forcer la fermeture de l'app (balayer), rouvrir. | Les changements enregistrés sont présents ; ne pas supposer qu'un arrêt forcé laisse exécuter un callback. |
| SYN-02 | P1 | [2 appareils] Écrire sur l'iPad, ouvrir le carnet sur l'iPhone. | Le contenu arrive ; « Aussi ouvert sur… » s'affiche. |
| SYN-03 | P2 | [2 appareils] Écrire sur la **même page** des deux côtés en même temps. | Les traits des deux appareils sont gardés (« Fusionné… »). |
| SYN-04 | P2 | Réglages › Données › Sauvegarder maintenant ; regarder le dossier dans Fichiers. | Un fichier `.sidenotes` par carnet (+ version précédente). |
| SYN-05 | P1 | Restaurer : Accueil › ＋ › Importer un carnet › un `.sidenotes` de sauvegarde. | Carnet complet (pages, encre, photos, textes). |
| SYN-06 | P1 | [2 appareils, versions différentes] Mac resté sur une version plus ancienne (au moins celle-ci), iPad à jour : créer un carnet « Cours avec diapos » sur l'iPad, puis l'ouvrir sur le Mac et essayer d'écrire. | Mac : bandeau « Lecture seule : ce carnet vient d'une version plus récente… » ; rien n'est enregistré. Sur l'iPad, le carnet garde ses cadres et ses diapos. Après mise à jour du Mac : modifiable. |

## 20. Réglages, apparence, recherche, flashcards (REG)

| ID | P | Étapes | Résultat attendu |
|---|---|---|---|
| REG-01 | P3 | Réglages › App › Apparence : thème clair / sombre / système ; icône Lavande / Prune / Porcelaine. | Appliqués ; fenêtres claires toujours lisibles en mode sombre. |
| REG-02 | P3 | Réglages › Pages › Écriture au clavier (police, taille). | Les nouvelles pages clavier les utilisent. |
| REG-03 | P2 | Recherche (🔍) d'un mot écrit au clavier, d'un mot de diapo, d'un mot de PDF. | Les pages correspondantes sont trouvées. |
| REG-04 | P2 | ⋯ › Flashcards › Générer, réviser, quitter, revenir. | Cartes sur tout le carnet ; progression gardée. |
| REG-05 | P3 | Accueil › 🃏 : choisir un carnet et réviser. | Flashcards sans ouvrir le carnet. |
| NRJ-01 | P3 | Réglages › Pages › Mesure d'énergie : 5 min, Lancer, écrire, laisser finir (ou Arrêter). Partager le dernier rapport. | Bandeau de fin ; rapport texte français (batterie, processeur, mémoire, température, activité Metal, relevés toutes les 10 s) ; avertissements si iPad en charge, luminosité ou moteur changés. |
| NRJ-02 | P3 | Même mesure de 15 min en Normal puis en Metal (même page, luminosité fixe, mode Avion, débranché). | Deux rapports comparables ; en Normal « activité graphique Metal : aucune ». |
| NRJ-04 | P2 | Réglages › Pages › Mesure automatique : 5 min par moteur, Lancer, ne rien toucher (~12 min). Puis Partager la mesure automatique. | Réglages fermés ; carnet de test ouvert et écrit seul (même page à chaque phase, page vidée au début de chaque phase) ; bandeau avec phase 1/4 → 4/4, moteur et temps restant ; écran sans veille ; à la fin carnet supprimé, moteur d'origine remis, bandeau « terminée » ; rapport Normal / Metal / écart. **Arrêter** : arrêt propre, rapport « interrompue ». |
| NRJ-03 | P1 | Réglages › Pages › Autotest du rendu › Lancer l'autotest, app ouverte ~30 s. Partager le rapport. | Barre de progression avec la vérification en cours ; résumé « N réussis · 0 échec » ; rapport : 22 vérifications (REPOS, GPU-01, RTI-02 à RTI-07, RG-140, M02 à M06) et 3 temps (trait en direct, page surlignée Metal et processeur). Tout échec est à envoyer à l'assistant (vérification + ligne). Bouton grisé pendant une mesure d'énergie. |

## 21. Régressions déjà corrigées (RG) — toujours à repasser

| ID | P | Corrigé en | Étapes | Résultat attendu |
|---|---|---|---|---|
| RG-01 | P1 | v1.0.68+ | Toucher une fois un carnet à l'accueil. | Il s'ouvre (et non la sélection multiple). |
| RG-02 | P1 | v1.0.68+ | ⋯ d'un carnet › Ajouter aux favoris. | Le menu reste ouvert ; pas de sélection. |
| RG-03 | P1 | v1.0.68+ | Écrire « elle », « mmmm », mots liés vite. | Aucun mot effacé (faux gribouillage). |
| RG-04 | P1 | v1.0.68+ | Écrire pendant la lecture d'une photo / l'arrivée de notes IA. | Aucun trait interrompu. |
| RG-05 | P1 | v1.0.64 | Styles › Titre répété sur une ligne. | La taille ne double pas. |
| RG-06 | P1 | v1.0.64 | Photo d'une diapo très chargée. | La page ne s'allonge pas (taille fixe) ; le texte rétrécit, la photo se réduit au besoin. |
| RG-07 | P1 | v1.0.58 | Premier lancement / Réglages › choisir un dossier (iPad paysage). | Pas de plantage. |
| RG-08 | P1 | v1.0.58 | Écrire en zoomant (moteur maison). | Pas de crénelage pendant l'écriture. |
| RG-09 | P2 | v1.0.58 | Fenêtre Nouveau carnet en mode sombre. | Texte lisible (foncé sur clair). |
| RG-10 | P2 | v1.0.58 | Vignettes de couverture (Nouveau carnet, Personnaliser). | Elles réagissent au toucher. |
| RG-11 | P2 | v1.0.66 | Import d'un PDF d'iCloud pas téléchargé. | Import réussi ou message clair (jamais « rien ne se passe »). |
| RG-12 | P2 | v1.0.53 | Photo prise sur une page. | La page ne grandit pas énormément (photo ajustée à la page). |
| RG-13 | P1 | v1.0.70+ | Page clavier : taper par rafales avec des pauses (1 à 4 s), puis jusqu'à déborder en grande taille. | Aucun retour en arrière, aucune lettre effacée ; la suite passe sur la page suivante. |
| RG-14 | P1 | v1.0.70+ | Nouveau carnet, type « Écriture clavier », sans couverture ; outil Abc ; toucher la page. | La zone d'écriture au clavier s'ouvre sur la **première** page (avant : rien ne se passait). |
| RG-15 | P1 | v1.0.70+ | Coller une image très haute ou un long texte. | La page ne s'allonge pas ; l'objet tient dans la page. |
| RG-16 | P1 | v1.0.70+ | Objet sélectionné en haut de la page : toucher sa mini-barre. | Les boutons réagissent (la barre n'est plus hors de la page). |
| RG-18 | P1 | Livraison groupée | Fermer les options en touchant la page, avec GPen T et dessin au doigt ; tracer ensuite un seul trait. | Aucun trait ni historique à la fermeture ; annuler le seul trait vide la page, rétablir le restitue. |
| RG-19 | P1 | Livraison groupée | Taper par rafales, traverser une page en grande taille, modifier avec accents/suggestion, puis annuler/rétablir et rouvrir le carnet. | Aucun changement de focus obsolète, texte exact (ordre et espaces), composition non interrompue ; annuler/rétablir conserve toutes les pages. |
| RG-17 | P1 | v1.0.83+ | Zoomer sur le titre de la couverture ; changer d'étiquette, de style, de titre. | Titre net ; la couverture se met à jour à chaque changement, sans plantage ni page blanche. |

## 22. Compagnon (COMP)

| ID | P | Étapes | Résultat attendu |
|---|---|---|---|
| COMP-01 | P2 | Ouvrir un carnet (app neuve), en portrait puis en paysage. | Le trombone, **sans fond**, est à gauche, dans le vide à côté de la page s'il y en a (sinon contre le bord) ; ses yeux clignent de temps en temps. |
| COMP-02 | P2 | Le toucher sans diapo récente. | Options : *Photographier une diapo*, bulles, masquer. *Photographier* ouvre l'appareil photo. |
| COMP-03 | P1 | Photographier une diapo (notes de l'IA coupées). | Une bulle « Tu veux décrire cette diapo ? :) » apparaît, puis disparaît seule (≈ 8 s). Une 2e diapo moins de 2 min après : pas de bulle. |
| COMP-04 | P1 | Toucher la bulle (ou le trombone) après une diapo : essayer chaque option. | Décrire (notes de l'IA), texte lu affiché/masqué, Corriger, Rogner, Question à l'IA, Aller à la diapo (page affichée, diapo sélectionnée) : chacune fait ce qu'elle dit. |
| COMP-05 | P1 | Glisser le trombone n'importe où ; fermer et rouvrir le carnet, puis un autre carnet. | Il reste exactement là où on l'a lâché (retenu partout). |
| COMP-06 | P1 | Réglages › App › Compagnon (en haut) : Afficher le compagnon off/on ; ⋯ › Carnet › Compagnon off/on ; options du trombone › Masquer. | Il disparaît et revient ; les trois réglages n'en font qu'un. |
| COMP-07 | P3 | Ouvrir le volet des pages, puis le volet IA. | Le trombone se cache, puis revient à la fermeture. |
| COMP-08 | P3 | iPhone (mode cours) prend une diapo, l'iPad reçoit. | Sur l'iPad : bandeau « Nouvelle diapo reçue » et, au plus toutes les 2 min, la bulle du compagnon. |
| COMP-09 | P2 | Laisser un carnet ouvert 15 minutes (figures activées). | De temps en temps (pas plus d'une fois toutes les 4 minutes environ), une figure de quelques secondes : danse, yoga ou chenille. Jamais pendant une bulle ou son menu. Il revient toujours à sa place. |
| COMP-10 | P2 | Le toucher › « Fais une figure ! » trois fois. | **Disco** : la boule descend au-dessus de lui sur son fil et tourne (facettes, reflets, étincelles, taches de lumière au sol), ses petits bras pointent le ciel puis le sol en rythme. **Yoga** : il tient son tapis roulé, se penche pour le poser, le pousse : il se déroule ; il saute dessus ; salut au soleil (mains jointes, bras vers le ciel pendant que le soleil se lève, pince avant, dos plat, pince, bras levés, mains jointes, petit salut) ; il redescend, le tapis se réenroule. **Chenille** : il bascule, son fil se déroule à plat sur le sol, rampe 3 pas vers le milieu de l'écran, demi-tour, 3 pas, puis se réenroule en trombone exactement à sa place. Pareil, en miroir, quand il est à droite de l'écran. |
| COMP-11 | P2 | Options › « Petites figures » off ; puis Réglages › App › Compagnon ; puis « Réduire les animations » (iPad). | Off : plus aucune figure (le bouton reste). Réduire les animations : aucune figure, bouton masqué. |

## 23. Galerie (GAL)

| ID | P | Étapes | Résultat attendu |
|---|---|---|---|
| DOS-21 | P2 | Fiche d'un dossier : essayer les douze formes (dont Suspendu, Accordéon, Tiroirs, Porte-documents, Élastiques, Carnet) avec un symbole Apple carré (étoile), un allongé (`</>`), un pictogramme de sciences (pipette) et un vétérinaire (virus). | Même taille de forme pour les douze ; icône de même taille sur toutes les formes et quel que soit son type, sans aucun fond clair derrière, centrée (sous le rabat, au milieu du classeur, sous la poignée de la boîte, sur le tiroir du haut) ; couvercle de la boîte à peine plus large que la boîte ; virus d'une seule couleur, ses trois taches seules évidées. |
| GAL-01 | P1 | App neuve : 🖼 (barre des outils). | Écran « Ta galerie dans Sidenotes » : *Donner l'accès à toute la galerie* (iOS demande), ou *Utiliser le sélecteur d'iOS*. |
| GAL-02 | P1 | Donner l'accès complet ; 🖼 ; choisir 3 photos (numéros 1, 2, 3) ; « Diapos (texte lu) » › Ajouter. | Les 3 diapos arrivent sur la page affichée, rognées, texte lu. |
| GAL-03 | P2 | 🖼 › « Images » › 2 photos › Ajouter. | Deux images posées en cascade (décalées), pas l'une sur l'autre. |
| GAL-04 | P2 | Prendre une photo avec l'appareil photo d'iOS, puis 🖼 › Aujourd'hui. | Seules les photos du jour, la nouvelle en premier ; la grille se met à jour toute seule. |
| GAL-05 | P2 | Accès limité (choisi dans iOS) : 🖼. | Bandeau « ne voit que les photos choisies » ; *Choisir d'autres photos* et *Tout autoriser* fonctionnent. |
| GAL-06 | P2 | Réglages › Photo › Galerie : état affiché ; bouton d'accès ; « Galerie dans Sidenotes » off. | Off : 🖼 ouvre le sélecteur d'iOS. Accès refusé : bouton vers les Réglages de l'iPad. |
| GAL-07 | P3 | Photo iCloud (pas sur l'appareil). | Téléchargée puis ajoutée, sans blocage. |

## 24. Barre flottante et icônes (BAR)

| ID | P | Étapes | Résultat attendu |
|---|---|---|---|
| BAR-01 | P1 | Stylo actif : toucher ✒️ dans la barre du haut, puis encore. | La barre flottante remonte et disparaît (animation), puis redescend. Les pages ne bougent pas. |
| BAR-02 | P2 | Barre masquée : choisir la gomme, le lasso, le texte. | La barre de l'outil choisi s'affiche ; toucher à nouveau l'outil la masque. |
| BAR-03 | P1 | Changer de type (bille, plume, pinceau) et de couleur ; passer au surligneur et changer sa couleur. | L'icône dessinée correspond au type ; ses parties colorées prennent la couleur choisie (pointe / virole en plus pâle) ; les 4 icônes ont la même taille. |
| BAR-04 | P2 | Toucher l'icône du stylo dans la barre flottante. | Les options du stylo s'ouvrent (type d'écriture avec les mêmes icônes, stabilisation). |

---

| RG-20 | P1 | GPen T #36 | Quatre mines, balayage du curseur, dessiner et lever à pression stable, plusieurs zooms, points et traits longs. | Taille minimale visible, aucune réduction globale à la levée ; comparaison raster automatisée avant/après sérialisation, validation visuelle et latence sur iPad. |

| RG-21 | P1 | GPen T, lissage | Écrire courbes lentes, lettres anguleuses, accents et traits rapides à différents niveaux de stabilisation ; varier l'appui et relever. | Courbes stables, angles préservés, pas de saut de pression ni modification du préfixe ; tests purs 60/240 Hz et raster de préfixe. |

| RG-22 | P1 | GPen T, calibration et aperçu | Changer type, zoom et largeur ; déplacer rapidement le curseur ; écrire un trait long puis relever entre deux rafraîchissements. | Aperçu nominal à l'échelle (réduction indiquée), trait continu et largeur calibrée ; dernier point préservé, pas de changement global à la levée. Tests purs inversion et raster 2x/4x, latence sur iPad. |

| RG-23 | P1 | Retrait moteur historique #40 | Installer sur préférences anciennes ; choisir Natif puis fonctions personnalisées ; ouvrir le panneau surligneur et déplacer le Pencil sur la page. | Ancien choix migré vers GPen T ; anciens dessins intacts ; aucun défilement Pencil ni trait parasite quand le panneau bloque l'encre. Reprise immédiate à vérifier séparément. |

| RG-24 | P1 | #40, surligneur et formes | Repasser/croiser sans lever, puis lever et repasser ; régler opacité, tracer triangle, carré et plume large ; ouvrir volet et toucher une autre page en mode objet. | Un geste uniforme, plusieurs gestes cumulés, largeur stable, opacité conservée, coins nets, pas de pâté, barre accessible, sélection quittée. Tests purs et raster sur simulateur, appareil requis. |

| RG-25 | P1 | #40, mines et palettes | Installer sur préférences 5 mines, changer type, balayer jusqu'à 300 pt, ouvrir collections et déplacer une couleur. | 4 mines, sélection et extrêmes conservés, grandes largeurs optiques, palettes personnelles intactes, animation des voisins. Tests purs migration et raster grandes tailles. |

| RG-26 | P1 | #40, interactions | Ouvrir options puis écrire au Pencil ; sélectionner objet puis écrire ; photo page clavier ; tableau actif et maintien ; appui long doigt sur page et déplacer pages. | Options fermées sans scroll/trait doigt, reprise GPen T, photo accessible, sélection texte intacte, coller au point/lien ouvrable, voisins animés. Vérification physique requise. |

| RG-150 | P1 | 13/12/2026 | Mode cours avec vue complémentaire ou révision d'une photo, enregistrer, fermer et rouvrir le carnet. | L'avertissement de la diapo et ses fichiers de révision sont toujours là (test auto `testRG150CaptureMetadataSurvivesSaveAndOldFilesStayReadable`). |
| RG-151 | P2 | 13/12/2026 | Fond de l'app, flou derrière la photo, clignement du compagnon, sablier de lecture en mode Metal + profil Endurance. | Même apparence qu'avant ; compagnon immobile en économie d'énergie ; écriture Metal à 60 i/s en Endurance, 120 sinon. |
| RG-152 | P1 | 13/12/2026 | COURS-38 à 41. | Personne devant la diapo, bandes et écran noir ne déclenchent pas de photo ; une diapo masquée est remplacée dès qu'elle se dégage. |
| RG-153 | P1 | 13/12/2026 | COURS-12, 42, 43. | Veille sans minuterie, aperçu figé, capteur ralenti ; reprise après interruption ; jamais de verrouillage. |
| RG-154 | P1 | 13/12/2026 | RG-27 avec des photos de diapo : mettre une photo au premier plan, fermer et rouvrir. | L'ordre de superposition des photos est conservé (avant : perdu à la réouverture). |
| RG-155 | P1 | 14/12/2026 | Commencer le cours (mode diapo) dans un carnet à cadres. | Le volet IA est **fermé** ; le bouton IA l'ouvre et le referme (UI : testLectureModeAndAIPanel). |
| RG-156 | P1 | 14/12/2026 | Ouvrir le volet des pages, puis toucher (sans glisser) le carnet à côté du volet ; recommencer avec le volet des options d'outil. | Le volet se ferme ; un défilement ne le ferme pas (UI : testPagesPanelAndSettingsScreens). |
| RG-157 | P1 | 14/12/2026 | Cours à 2 cadres : 1 diapo, ajouter 2 pages (tirer, menu), photographier la diapo suivante. | Elle va dans le cadre libre **après la dernière diapo**, pas sur la nouvelle page ; page pleine → page à cadres suivante ; sinon nouvelle page à la fin (AUTO-18). |
| RG-158 | P1 | 14/12/2026 | Caméra déportée : prendre des photos pour le carnet A, iPad hors ligne ; changer de carnet sur l'iPad (B) ; puis Oublier d'un seul côté et reconnecter. | Plus de blocage « Le carnet de destination a changé » : photos A gardées à part (envoyer dans B ou supprimer) ; « Carnet non choisi » propose Reconnecter ; un oubli d'un seul côté se rejumelle (XCTest RG-158). |
| RG-159 | P1 | 14/12/2026 | Prendre plusieurs photos de cours (iPad et caméra déportée), y compris en tournant l'appareil. | Aucun plantage ; en cas de plantage, un rapport « Plantage … » apparaît dans Fichiers › Sidenotes › Diagnostics (souvent le lendemain). |
| RG-160 | P1 | 14/12/2026 | Metal 4 : surligner une diapo, faire défiler loin puis revenir, effacer le fluo à la gomme. | Aucun rectangle blanc autour des surlignages pendant ou après la gomme (XCTest RG-160). |
| RG-161 | P2 | 14/12/2026 | Apple Pencil avec survol : gomme, stylo et fluo ; tracer puis relever lentement. | Le cercle de survol réapparaît sous la pointe, jamais un instant à l'endroit où le trait a commencé. |
| RG-162 | P1 | 14/12/2026 | Couper une diapo encadrée, la coller, la lâcher au centre d'un cadre libre ; idem avec une image collée ; puis la lâcher sur le bord d'un cadre. | Au centre : elle prend le cadre (l'image devient une diapo, texte lu) ; sur le bord ou dans un cadre plein : elle reste libre (AUTO-18). |
| RG-163 | P1 | 14/12/2026 | Maintenir une diapo d'un doigt, faire défiler d'un autre doigt jusqu'à une autre page, lâcher. | Le carnet défile sans zoomer, la diapo suit le doigt et se pose sur la page visée (cadre libre ou suite). |
| RG-164 | P2 | 14/12/2026 | Volet des pages, sélection multiple : cocher la page affichée puis une autre. | Page affichée = cadre violet ; page cochée = cadre bleu ; les deux à la fois = bleu (UI). |
| RG-165 | P2 | 14/12/2026 | Volet des pages › sélection › Plus ; menus ⋯ de la bibliothèque, y compris en bas de l'écran. | « Supprimer » / « Mettre à la corbeille » toujours **en bas**, séparé. |
| RG-166 | P1 | 14/12/2026 | Accueil : maintenir un dossier, relâcher ; maintenir puis glisser sur un autre dossier. | Pas de sélection multiple ; le dossier se soulève puis se range (UI : testLongPressSelects). Maintenir un carnet = sélection (ACC-07 inchangé). |
| RG-167 | P1 | 14/12/2026 | Sélection multiple à l'accueil (iPad et iPhone), un seul dossier puis plusieurs éléments. | Barre centrée : nombre, Tout, Déplacer, Options (un seul dossier), Supprimer, Terminer ; icônes seules si étroit. |
| RG-168 | P2 | 14/12/2026 | Ouvrir un dossier, puis un sous-dossier. | L'icône ⚙️ Réglages reste en haut à droite et ouvre les réglages. |
| RG-169 | P1 | 14/12/2026 | Caméra déportée : photos en attente pour le carnet A (iPad hors ligne). Supprimer A (1) sur l'iPad, (2) sur l'iPhone avec la synchronisation, (3) des deux côtés ; mettre A à la corbeille pendant une réception ; ouvrir B en réception et reconnecter. Essayer « Garder dans Fichiers ». | L'iPhone marque A « Carnet supprimé sur l'iPad » ou « dans la corbeille » ; propose d'envoyer les photos dans B, de les garder dans Fichiers (*Sidenotes › Photos en attente › A*, octets d'origine) ou de les supprimer (confirmation) ; A restauré redevient normal ; aucune photo perdue ; carnet supprimé pendant la réception : l'iPad arrête de recevoir, l'iPhone garde la photo. Ancienne version d'un côté : comportement précédent (AUTO-26, XCTest RG-169). |
| RG-170 | P2 | 14/12/2026 | Volet IA (4 onglets), notes en marge, zones IA, discussion : réponse avec titres, puces, gras, tableau, code, formule ($H_2O$, $x^2$). Copier/exporter le texte d'une page, compiler les notes en fin de carnet. | Aucun « ## », « ** », « \| », « $ » visible : titres en gras, puces « • », tableau en colonnes « │ », formules en Unicode ; « a*b », « snake_case », « 5$ », « #include » restent tels quels ; aucun mot perdu ; texte copié et pages compilées sans symboles (AUTO-27). |
| RG-171 | P1 | 14/12/2026 | Lire au milieu d'un long carnet, zoom ajusté puis zoomé ; ouvrir/fermer le volet IA, le volet des pages (iPad large, volet IA ouvert), tourner l'iPad. | La même ligne reste sous la barre du haut, le zoom garde son rapport à la largeur ; aucun saut ni défilement (AUTO-28). |
| RG-172 | P1 | 14/12/2026 | Volet des pages avec beaucoup de pages : faire défiler en posant le doigt **sur un aperçu** ; puis maintenir un aperçu ~0,5 s et le glisser ailleurs. | Le volet défile normalement depuis un aperçu ; le maintien puis glissé réordonne toujours les pages (UI testRG121). |
| RG-173 | P1 | 14/12/2026 | Mode diapo, photo avec notes : volet IA › ⋯ › *Poser les notes dans la page*. Glisser la zone plus bas puis toucher ailleurs ; tirer un coin ; tirer le milieu d'un côté ; A− / A+ de la mini-barre ; outil Texte : A+ sur une zone près du bas. | La zone arrive sélectionnée ; elle reste où on l'a lâchée (texte réduit seulement s'il ne tient pas) ; coin = zone et texte grandissent ensemble (comme l'aperçu) ; côté = texte de même taille, réorganisé ; A− / A+ changent la taille affichée ; A+ près du bas remonte la zone et garde la taille (AUTO-29). |
| RG-174 | P1 | 14/12/2026 | Moteur Metal 4 (Réglages › Pages › Moteur graphique) : surligner plusieurs diapos, prendre des photos du cours, faire défiler loin puis revenir, ouvrir et fermer le volet IA, zoomer pendant 10 min. | Aucun plantage. Avant : arrêt brutal (EXC_BREAKPOINT dans `MarkerSharedSurface.image()`) quand le système libérait une image du fluo hors du fil principal (rapport v1.0.353). XCTest `testRG174ImageReleasedOffMainThreadFreesItsOwner`, AUTO-31. |
| RG-175 | P1 | 14/12/2026 | Apple Pencil, main posée sur une diapo (libre ou encadrée) : surligner puis gommer en gardant la paume immobile plus d'une seconde ; puis lever le Pencil, attendre 1 s, maintenir la diapo au doigt et la glisser. | Pendant l'écriture : la diapo ne bouge jamais (ni menu Coller) ; si le Pencil touche pendant qu'une diapo est tenue, elle reprend sa place exacte. Ensuite, le doigt seul la déplace normalement (RG-163 inchangé). AUTO-30. |
| RG-176 | P1 | 15/12/2026 | Photo avec notes de l'IA : volet IA › ⋯ › *Poser les notes dans la page* ; outil Texte, toucher la zone, corriger un mot, en ajouter, en effacer. Même chose avec *Poser dans la page* d'une réponse de la conversation. Puis *Générer les notes* à nouveau pour cette photo. Ouvrir un carnet d'avant le 15/12/2026 avec une ancienne zone de notes et la toucher avec l'outil Texte. | Texte normal : aucun `**`, pas de fond coloré, modifiable comme toute zone ; le texte de l'IA reste exclu du contexte envoyé à l'IA. Régénération : zone modifiée gardée telle quelle (message), zone intacte mise à jour à sa place. Ancienne zone : devient du texte normal au toucher, sans perdre un mot ; le bouton 📝 la retrouve et la retire. XCTest RG-176. |
| RG-177 | P1 | 15/12/2026 | Mode diapo (page de cours) : outil Texte, poser une zone tout près du bord gauche, puis du bas de la page ; la déplacer (✥) contre chaque bord ; l'élargir (↔) au maximum ; A+ près du bas. Refaire la même chose sur une page ordinaire. Rouvrir un carnet ancien contenant des zones près du bas. | Page de cours : la zone va jusqu'à 4 pt du bord, comme les diapos, sans sauter au relâcher ; son texte ne rapetisse qu'à 4 pt du bas. Page ordinaire : marges d'avant (20 pt, police réduite à 40 pt du bas). Les zones anciennes non touchées gardent exactement leur mise en page. XCTest RG-177 + AUTO-32. |
| RG-178 | P0 | 15/12/2026 | Mode diapo en portrait avec notes au clavier (4 diapos par page) : outil Texte, toucher la zone de notes à droite d'une diapo, taper une très longue phrase sans retour à la ligne (plus large que la zone), puis une deuxième ligne ; fermer le clavier ; changer d'outil ; rouvrir le carnet. | Le texte reste dans la zone en L : à droite de la diapo puis dessous, jamais par-dessus ; le bloc ne glisse pas pendant la frappe ; un toucher sur la diapo ne place pas le curseur dans les notes. XCTest RG-178 (éditeur hébergé, texte long). |
| RG-179 | P0 | 16/12/2026 | Stylo plume, Équilibré, iPad ProMotion, modes Normal puis Metal : écrire vite puis lentement une ligne de cursive, des « o », des « n », un zigzag et une longue spirale ; lissage 0, 45 et 100 % ; recommencer sur une page surlignée et en Autonomie maximale. | Pointe sous le stylet, trait qui suit sans saccade ; à 45 % le tremblement disparaît, à 100 % courbes très rondes ; angles et retours nets, « o » de la même taille ; épaisseur de la plume régulière ; aucun petit crochet qui reste après la levée ; trait identique avant et après la levée (hors les 25 ms anticipées). |
| RG-180 | P1 | 16/12/2026 | Mode cours, capture automatique : 🎛 *Sensibilité de la capture*. Regarder la jauge sur la même diapo (puis en passant devant), puis à une nouvelle diapo ; déplacer le curseur aux deux bouts ; *Réglage d'origine* ; fermer, rouvrir l'app ; passer en « Quand je veux ». | Jauge basse sur la même diapo et quand quelqu'un passe devant, haute à une nouvelle diapo ; *Très sensible* prend une ligne ajoutée, *Peu sensible* ignore les petites modifications ; *Réglage d'origine* remet le seuil 50 et le bouton redevient blanc ; réglage gardé après relance ; écran non assombri tant que le réglage est ouvert ; en « Quand je veux », jauge en pause et bouton masqué. |
| RG-181 | P0 | 16/12/2026 | iPhone en caméra déportée, capture automatique : une diapo fixe, quelqu'un marche devant l'écran en bougeant les bras, s'arrête quelques secondes à différents endroits (avec ou sans ombre), pendant 2 min ; puis faire changer la diapo pendant qu'il reste devant 15 s ; puis qu'il s'écarte. | Plus de cliché toutes les secondes : au plus quelques photos de la diapo fixe, aucune nouvelle diapo en double dans le carnet ; la nouvelle diapo arrive (photo de secours, remplacée par la vue dégagée quand il s'écarte) ; sans personne devant, même rapidité qu'avant. |
| RG-182 | P1 | 16/12/2026 | Capture automatique : se placer devant l'écran en cachant environ les deux tiers de la diapo ; faire changer la diapo ; rester 10 s ; s'écarter. | Photo de secours de la nouvelle diapo malgré la grande partie cachée, remplacée par la vue dégagée ; aucune photo en plus de la même diapo pendant qu'on reste devant. |
| RG-183 | P1 | 17/12/2026 | Fenêtre des couleurs (après avoir choisi une palette) : maintenir une couleur puis la glisser pour la réorganiser. | La couleur seule se déplace (trait d'insertion, voisines qui s'écartent) ; avant, l'appui long soulevait toute la ligne de la palette et le dépôt ne faisait rien. |
| RG-27 | P1 | #40, calques | Superposer tableau, photo, image et texte ; chaque action d'ordre, sélectionner/désélectionner, annuler/rétablir, fermer et rouvrir ; exporter. | Ordre cohérent au repos et PDF/PNG, objet supérieur sélectionné, pas de réordre à la simple sélection. Goodnotes garde le visuel en fond, encre éditable. Tests purs des 4 actions. |

## 25. Mac (MAC)

| ID | P | Étapes | Résultat attendu |
|---|---|---|---|
| MAC-01 | P1 | Page des versions, release « Sidenotes pour Mac » : `Sidenotes-Mac.zip` présent ; le décompresser, glisser dans Applications, clic droit › Ouvrir. | L'app s'ouvre (après la confirmation de macOS). |
| MAC-02 | P1 | Choisir le dossier de bibliothèque iCloud Drive de l'iPad. | Les mêmes carnets que sur l'iPad ; une modification sur le Mac apparaît sur l'iPad (et l'inverse). |
| MAC-03 | P2 | Premier carnet sur le Mac : écrire à la souris / au trackpad sans rien régler, défiler à la molette, taper sur une page clavier, coller une image. | La souris écrit directement (*Dessiner avec le doigt* activé d'office sur Mac) ; la molette défile ; le reste comme sur l'iPad. |
| MAC-04 | P1 | Mac et iPad (ou iPhone) ouverts sur le même carnet. Sur le Mac, page 3 affichée : 📷. | Mac : fenêtre « Prends la photo avec ton iPhone ou ton iPad », « En attente… », appareils où le carnet est ouvert. iPad : bandeau « Ton Mac attend une photo · Prendre la photo » en quelques secondes ; photo prise → elle arrive sur la **page 3 du Mac**, la fenêtre du Mac se ferme (« Photo reçue ✓ »). La caméra du Mac n'est jamais ouverte. |
| MAC-06 | P2 | Bandeau de l'iPad : ✕ (plus tard) ; puis fermer la fenêtre du Mac sans photo ; puis attendre 3 min sans répondre. | ✕ : le bandeau disparaît. Fenêtre fermée : la demande est annulée (plus de bandeau). Après 3 min : la demande est oubliée. |
| MAC-07 | P2 | Mac : Mode cours. | Pas de « Cet appareil filme les diapos » sur le Mac ; « J'écris, les diapos arrivent » explique de filmer avec l'iPhone ; les diapos de l'iPhone arrivent sur le Mac. |
| MAC-05 | P3 | Exporter en PDF, compagnon, figures. | Comme sur l'iPad. |
| MAC-08 | P1 | Mac : choisir le dossier iCloud Drive de la bibliothèque, quitter l'app (⌘Q), la relancer. | Les carnets sont là tout de suite, sans « Retrouve ta bibliothèque ». Si macOS demande l'accès à iCloud Drive : Autoriser, puis plus rien. |
| MAC-09 | P2 | Mac : Réglages › Assistant IA. Saisir une clé Gemini, tester ; quitter et relancer l'app. | Bandeau « Sur ce Mac, tes clés restent en mémoire… » ; la clé fonctionne pendant la session ; après relance, elle est à ressaisir (jamais écrite sur le disque). Sur iPad : pas de bandeau, la clé reste. |
| MAC-10 | P2 | Mac : Réglages › Sauvegardes › choisir un dossier, puis sauvegarder un carnet. | Le dossier est accepté et la sauvegarde y apparaît (pas de « Choisis à nouveau le dossier »). |

## 26. Partage avec le PC (PC)

Matériel : un PC Windows 10/11 et un iPad (ou iPhone, Mac) sur le **même Wi-Fi de maison**.

| ID | P | Étapes | Résultat attendu |
|---|---|---|---|
| PC-01 | P1 | Page des versions, release « Sidenotes pour PC » : `Sidenotes-PC.zip` ; extraire, lancer `Sidenotes.exe` (SmartScreen : Informations complémentaires › Exécuter quand même). | La fenêtre « Sidenotes pour PC » s'ouvre avec le logo, « Tes appareils » (aide en 3 étapes), « Tes carnets copiés » vide, le dossier `Documents\Sidenotes`, « Lancer avec Windows » coché. |
| PC-02 | P1 | iPad : Réglages › Données › Partage avec ton PC : activer. | Demande d'accès au réseau local (Autoriser) ; « Visible sur ton Wi-Fi sous le nom « iPad » » en vert. Sur le PC, en 10 s : « iPad · En ligne · pas encore jumelé » + **Jumeler**. |
| PC-03 | P1 | PC : Jumeler. iPad : vérifier le code, « Le code est le même ». | Même code à 6 chiffres sur les deux écrans. PC : « Jumelé ✓ », puis la copie démarre ; iPad : le PC apparaît dans la liste (« Jumelé le … »). |
| PC-04 | P1 | Après la copie : ouvrir le dossier, double-cliquer un carnet. | Un sous-dossier « iPad » avec un `.pdf` et un `.sidenotes` par carnet (hors corbeille) ; le PDF s'ouvre et ressemble à l'export PDF de l'iPad ; le `.sidenotes` se réimporte sur l'iPad (Mes carnets › Importer). |
| PC-05 | P1 | iPad : modifier un carnet, attendre 1 min (ou « Copier maintenant »). | Seul ce carnet est recopié ; l'ancienne version est dans `.versions`. |
| PC-06 | P1 | Refuser un jumelage sur l'iPad ; fermer la fenêtre de jumelage du PC pendant que l'iPad demande. | Refus : « Jumelage refusé sur l'appareil », rien n'est copié. Fenêtre fermée : la demande disparaît de l'iPad. |
| PC-07 | P1 | Option coupée sur l'iPad ; puis Sidenotes en arrière-plan. | L'iPad disparaît du PC (« Hors ligne » s'il est jumelé) ; aucune copie. |
| PC-08 | P2 | iPad : Oublier le PC, puis sur le PC attendre la copie suivante. | PC : « jumelage à refaire » + **Jumeler** ; les carnets déjà copiés restent. |
| PC-09 | P2 | Supprimer un carnet sur l'iPad ; renommer un autre. | Le carnet supprimé reste sur le PC ; le renommé arrive sous son nouveau nom (l'ancien fichier dans `.versions`). |
| PC-10 | P2 | Ouvrir un PDF copié dans un lecteur PDF, modifier ce carnet sur l'iPad, attendre la copie. | « 1 à recopier (fichier ouvert sur le PC ?) » ; recopié après fermeture du lecteur. Aucun fichier `.part` qui traîne. |
| PC-11 | P2 | Redémarrer le PC. | Sidenotes pour PC démarre réduit ; le jumelage est gardé ; la copie reprend quand l'iPad est ouvert. Décocher « Lancer avec Windows » : plus de démarrage automatique. |
| PC-12 | P2 | Mac (app Sidenotes) : activer le partage, jumeler, quitter l'app Mac, la relancer. | Copie depuis le Mac ; après relance : « jumelage à refaire » (Mac sans trousseau). |
| PC-13 | P3 | Wi-Fi d'école ou public. | Aucun appareil trouvé ; l'aide du PC explique pourquoi. |

## Journal des campagnes

Une ligne par campagne (test rapide ou complète). Indiquer les **ID en échec** et ce qui s'est passé.

| Date | Version | Appareils | Type | Résultat | Échecs (ID : constat) |
|---|---|---|---|---|---|
| _à remplir_ | | | | | |

## Journal des modifications de ce fichier

Échec CI groupée 47167577273 : 12/15 (annuler/rétablir, frappe rapide, débordement). Correctifs RG-18/19 : blocage de l'encre sous les options, pagination après pause, demande de focus consommée, historique conservé et assertion intégrale du texte. Nouveau contrôle CI requis ; tests de composition et d'historique multi-page sur appareil à faire.

| Date | Modification |
|---|---|
| 15/12/2026 | RG-178 (capture reçue) : zones clavier en L du mode diapo, éditeur toujours à la taille du bloc (`sizeThatFits`, taille naturelle neutralisée) ; avant, un texte plus long qu'une ligne du bloc élargissait l'éditeur centré et le texte passait sur la diapo. XCTest RG-178, contrôle `editorSize` dans QualityChecks. |
| 15/12/2026 | RG-176 et RG-177 : texte de l'IA posé dans la page en texte normal modifiable (champ `fromAI`, anciennes zones converties au toucher, zone modifiée jamais écrasée à la régénération, XCTest RG-176) ; pages de cours : marges des zones de texte réduites à 4 pt (champ `fitBottom` pour les zones touchées, pages ordinaires inchangées, AUTO-32, XCTest RG-177). |
| 14/12/2026 | RG-174 et RG-175 (rapport de plantage et capture reçus) : rappel de libération des images Metal formé hors acteur (XCTest RG-174, AUTO-31, garde de sources en CI) ; paume posée pendant l'écriture au Pencil : pas de déplacement de diapo, objet tenu rendu à sa place au contact du Pencil (AUTO-30). |
| 14/12/2026 | RG-169 à RG-171 : photos en attente d'un carnet supprimé (états corbeille/introuvable, « Garder dans Fichiers », secours exportés, XCTest RG-169, AUTO-26), markdown de l'IA mis en forme (AUTO-27), volet ouvert/fermé sans défilement (AUTO-28). |
| 14/12/2026 | RG-172 et RG-173 : défilement du volet des pages depuis un aperçu (geste simultané) ; zones de texte et notes de l'IA : placement conservé à la désélection, coin = texte compris, A− / A+ (mini-barre et outil Texte), *Poser les notes dans la page* sélectionne la zone (AUTO-29, XCTest RG-173). |
| 14/12/2026 | XCTest RG-169 rendu indépendant de l'horloge : le nom exporté suit la seconde de la prise, un même cliché repris dans la même seconde réutilise le fichier identique (attendu : ensemble des noms, pas un nombre fixe). Échec constaté sur la CI de main, aucun changement de l'app. |
| 14/12/2026 | RG-155 à RG-168 (retours utilisateur du 14/12) : AUTO-18 étendu (placement des diapos à la suite, cadre visé au centre), XCTest RG-158 (file de l'iPhone par carnet, jumelage d'un seul côté) et RG-160 (repli du fluo toujours fusionné), UI : volet IA fermé au démarrage, toucher hors du volet des pages, repères page affichée/cochée, dossier maintenu sans sélection, barre de sélection, Réglages dans un dossier. ACC-07 : la sélection par appui long ne concerne plus que les carnets. |
| 13/12/2026 | RG-150 à RG-154 : AUTO-07 étendu, AUTO-23 (scénarios du moteur de prise), AUTO-24 (interface sobre), COURS-12 précisé, COURS-38 à 43, lignes RG-150 à 154, XCTest RG-150/154. Retrait des assertions de la sonde de visibilité RG-147 (sonde remplacée par le masque personne en direct). |
| 09/12/2026 | 50 icônes de sciences (Horizons 2026) : ACC-15, AUTO-22 ; capture « horizons-icones-sciences » ajoutée à testHorizonsCollectionGallery. |
| 09/12/2026 | Collection Horizons 2026 (validée par l'utilisateur le 09/12) : ACC-14 (formes de dossier), COU-04 (palettes), PAG-07 à PAG-09 (couvertures, étiquettes, PDF), AUTO-21 ; AUTO-10 adapté (Studio vérifié à sa place, ajouts Horizons en fin de liste). Audit énergétique du rendu : `docs/AUDIT_ENERGIE_RENDU.md` (mesures à mener selon son § 6, aucun test modifié). |
| 07/12/2026 | RG-111–116 : mutations, encre, focus, durée de vie, catalogue incrémental et benchmark. |
| 07/12/2026 | RG-104 : observation locale des objets par page. |
| 07/12/2026 | RG-103 : index de bibliothèque dérivé en mémoire. |
| 07/12/2026 | RG-102 : identité du carnet à la reprise et diagnostic du test Annuler/Rétablir. |
| 07/12/2026 | RG-100/101 : réessai pendant un geste et tests de conflits de reprise. |
| 07/12/2026 | RG-100/101 : consolidation de la reprise et des protections de maintenance. |
| 07/12/2026 | RG-101 : rétention des anciennes révisions et éviction iCloud non destructive. |
| 07/12/2026 | RG-100 : lots de sauvegarde asynchrones et reprise locale. |
| 07/12/2026 | RG-99 : sauvegarde d’encre asynchrone et reçus de publication. |
| 07/12/2026 | RG-98 : révisions immuables d’encre et cohérence des exports. |
| 07/12/2026 | RG-95 : cohérence de l’empreinte lors des conflits d’encre iCloud. |
| 07/12/2026 | RG-97 : reçus d’écriture ciblés et suivi des modifications distantes. |
| 07/12/2026 | RG-95 : journal de reprise binaire et protection en lecture seule. |
| 07/12/2026 | RG-97 : persistance ciblée jusqu’au store et réconciliation d’ordre linéaire. |
| 07/12/2026 | RG-96 : I/O série des captures et sondage de synchronisation hors fil principal. |
| 07/12/2026 | RG-95 : journal local de reprise de l’encre et des métadonnées de page. |
| 07/12/2026 | RG-94 : journal de mutations par page, confirmation par génération et repli complet. |
| 07/12/2026 | RG-93 : correction Codable du ratio optionnel de cadre ; test aller-retour JSON conservé et cas invalide/libre ajoutés. |
| 07/12/2026 | RG-93 : cadres de diapos fixes, ratios source conservés, anciens carnets et exports. |
| 07/12/2026 | RG-92 : validation avant retrait du masque, préparation de la toile native et correction de compilation RG-91. |
| 07/12/2026 | RG-91 : effacements successifs, maintien de la composition jusqu’au changement d’outil. |
| 07/12/2026 | RG-82 : préparation des médias de l'ancien éditeur, publication après écriture, confirmation et reprise sur le même UUID. |
| 06/12/2026 | RG-81 : validation des fichiers des clips, copie complète avant coupe, duplication/collage préparés avant mutation. |
| 06/12/2026 | RG-80 : validation des deux médias d'une capture, échec du second fichier, conservation de la source, contrôle du cadre réservé et du rognage. |
| 06/12/2026 | RG-79 : écriture coordonnée des images libres avant insertion/collage ou lot de notes IA ; test d'échec disque et conservation des octets. |
| 06/12/2026 | RG-78 : distinguer dessin vierge, fichier valide, fichier absent/décalé et fichier corrompu ; protéger l’éditeur et les sauvegardes. |
| 06/12/2026 | RG-76 : contrôle des octets d’encre avant archive ou fusion distante ; tests du fichier valide, vide réel, ancien sans empreinte, tronqué et décalé. |
| 07/12/2026 | RG-89 : égalité du contenu PencilKit, test de pages vierges et effacement réel. |
| 07/12/2026 | RG-89 : deltas réversibles, sauvegarde différentielle et reprise, observation par page, réutilisation des rasters. |
| 07/12/2026 | RG-88 : contrats entre domaines, dix XCTest indépendants et garde automatique des frontières dans la CI. |
| 07/12/2026 | RG-87 : six contrôleurs de domaine, six XCTest de caractérisation et régression. |
| 07/12/2026 | RG-86 : échantillonnage explicite des cadres AX, préparation contrôlée du dessin, assertions historiques conservées. |
| 07/12/2026 | RG-85 : composants autonomes, cache par page et écritures de préférences idempotentes. |
| 07/12/2026 | RG-84 : découpage structurel des six fichiers centraux, compilation de tous les modules de calcul et contrôle des comportements conservés. |
| 07/12/2026 | RG-83 : index de pages et fenêtre visible, retrait du chemin de saisie natif inaccessible, miniatures ciblées. |
| 06/12/2026 | RG-77 : attendre la visibilité centrale et la stabilité du cadre de chaque option de création avant le toucher ; conserver les assertions de sélection et de persistance. |
| 06/12/2026 | RG-75 : test de réouverture du cours renforcé (deux boutons distincts, touchables et sans chevauchement, ouverture des réglages puis persistance OFF). |
| 05/12/2026 | CI-03 : quatre groupes UI équilibrés (encre incluse), attentes sur l'état réel au lieu de pauses fixes hors scénario ; aucun test ni assertion retiré. Essai « Coller » via l'écran abandonné (l'app ne répondait plus au test), toucher d'origine rétabli. |
| 05/12/2026 | Nouvelle page comme la précédente : CAR-16, COURS-34, AUTO-20, testNewPageLikePrevious ; encadré des notes optionnel : COURS-35. |
| 04/12/2026 | COURS-32 : défaut trouvé par le test automatique avant livraison (« Nouveau cours avec diapos » pouvait ouvrir la fenêtre réglée en « Carnet libre ») ; la fenêtre s'ouvre maintenant avec son réglage. |
| 04/12/2026 | Garde de version : SYN-06, AUTO-19. |
| 04/12/2026 | Mode cours à cadres : COURS-20 à 33 (dont Mode photo) (COURS-07/08 remplacés), AUTO-18, testLectureNotebookAtCreation ; testLectureModeAndAIPanel revu (rôles, page à cadres, diapos d'exemple). |
| 04/12/2026 | Compilations séparées : MAC-01 et PC-01 pointent vers les releases « Sidenotes pour Mac » et « Sidenotes pour PC ». À chaque version iPad, vérifier qu'elle reste la release « latest » (mise à jour de l'app). |
| 04/12/2026 | Section 26 « Partage avec le PC » (PC-01 à PC-13), AUTO-16 (Swift) et AUTO-17 (C#, faux iPad de bout en bout). |
| 04/12/2026 | Mac : trousseau indisponible sans compte développeur (MAC-08 à MAC-10, AUTO-15) ; MAC-03 revu (la souris écrit d'office) ; la compilation lance l'app Mac (auto-test + 25 s d'ouverture). |
| 04/12/2026 | Mac : photo prise avec l'iPhone / l'iPad (MAC-04 revu, MAC-06, MAC-07), AUTO-14 ; la caméra du Mac n'est plus utilisée. |
| 04/12/2026 | Section 25 « Mac » (MAC-01 à MAC-05) : la même app compilée pour Mac (Mac Catalyst). |
| 04/12/2026 | Yoga élaboré (tapis déroulé, salut au soleil) : COMP-10 revu, AUTO-13, captures yoga dans testCompanionDance. |
| 04/12/2026 | Figures élaborées : COMP-10 revu (disco, dépliage réel), AUTO-12 (dépliage du fil), captures supplémentaires dans testCompanionDance. |
| 04/12/2026 | Compagnon : figures (COMP-09 à COMP-11), AUTO-11 (marche en chenille), test testCompanionDance. |
| 03/12/2026 | Section 24 « Barre flottante et icônes » (BAR-01 à BAR-04), SUR-08 revu ; test testFloatingBarToggle. |
| 03/12/2026 | Export natif Goodnotes : EXP-01 et EXP-03 adaptés, EXP-04 à EXP-08 ; ouverture du fichier Swift confirmée par l’utilisateur, tests de l’app à faire. |
| 03/12/2026 | Distribution Sideloadly : AUTO-08, INS-03 à INS-07 (sauvegarde, partage, installation, renouvellement, réseau). |
| 03/12/2026 | GPen T : tests purs de stabilisation, mines, formes et intersections ; STY/SUR/OBJ adaptés aux trois moteurs. |
| 03/12/2026 | Retours v1.0.82 : PAG-04 à PAG-06 (étiquette de couverture, titre net), section 23 Galerie (GAL-01 à GAL-07), COMP-01/05/06 revus (sans fond, à gauche, position libre retenue, réglage), AUTO-10, RG-17, test testCoverLabelChoice. |
| 03/12/2026 | SUR-08 (surligneur dans la barre flottante, icône à sa couleur) ; test de l'interface testHighlighterInFloatingBar. |
| 03/12/2026 | Section 22 « Compagnon » : COMP-01 à COMP-08 ; test de l'interface testCompanionMenu. |
| 03/12/2026 | Tests de l'interface (run du 03/12) : 12/13 réussis, dont frappe rapide (RG-13) et annuler/rétablir ; le test de débordement visait la mauvaise zone de texte (identifiant `keyboard.editor` ajouté). |
| 03/12/2026 | Pages de taille fixe, étirer, défiler avec un objet sélectionné, réglages par défaut des photos : CAR-14, CAR-15, OBJ-12 à OBJ-15, TXT-05, TXT-06, PHO-09 à PHO-14, AUTO-09, RG-13 à RG-16. RG-06 et PHO-04 : la page ne s'allonge plus du tout. Tests de l'interface : 12 scénarios (frappe rapide, débordement). |
| 03/12/2026 | Tests de l'interface automatiques sur iPad simulé (10 scénarios, captures d'écran). |
| 03/12/2026 | Création : 21 sections, ≈ 170 tests, test rapide P1, tests automatiques AUTO-01 à AUTO-08, régressions RG-01 à RG-12. |

| 03/12/2026 | RG-20 : tests purs des bornes, pression terminale et monotonie ; test raster PencilKit sur simulateur (avant/après sérialisation). |

| 03/12/2026 | RG-21 : fenêtre adaptative, pression temporelle et raster du préfixe variable. |

| 03/12/2026 | RG-22 : calibration optique multi-tailles, aperçu et coalescence du rendu, tests raster 2x/4x. |

| #40 | RG-23 : migration moteur, fallback GPen T et blocage du défilement Pencil pendant les options. |

| #40 | RG-24 : règle de composition inversée selon retour utilisateur, tests raster alpha et stockage, polygones, attaque plume, volet et sortie objet. |

| #40 | RG-25 : migration quatre mines, max 300 pt, palettes et animation couleur, tests de grandes largeurs. |

| #40 | RG-26 : panneau non modal, reprise objet, presse-papiers/lien, tableau et photo clavier, animation volet. |

| #40 | RG-27 : rangs d'objets optionnels, quatre actions, historique et rendu partagé. |

### RG-28 — Marges de page clavier
- [ ] Régler la marge sur une page vide puis écrire, quitter et rouvrir ; la marge doit rester identique. Vérifier deux pages avec des valeurs différentes, paragraphes de citation/listes, débordement sans perte de texte, annuler/rétablir, export PDF/PNG et fusion de synchronisation.
- Automatique : `KeyboardPageMarginTests` (largeur, hauteur, bornes et valeurs non finies).


- 04/12/2026 — RG-24 : run 47230673355 en échec (alpha central nul pour un et deux gestes). Mesure sur raster RGBA complet plutôt que contexte 1×1 translaté ; assertions supplémentaires sur le type canonique, alpha et couverture géométrique. Seuils de visibilité et cumul inchangés. Nouveau résultat CI requis.

- 04/12/2026 — CI : modifications des suites InkTests déclenchent désormais compilation et tests iPad ; vérifier les deux résultats sur la tête courante avant livraison.

- RG-24 (04/12/2026) : échec du prédicat supports sur trait canonique, alpha nul au raster ; traiter les masques comme découpe de la surface au lieu d'exclure systématiquement les traits masqués. Test de réouverture, alpha 0,50 / 0,75, masque partiel conservé, stylo opaque et marqueur natif non concernés. Diagnostics explicites type/masque/ranges. Campagne InkTests avant UITests, deux suites obligatoires.

- RG-24 (04/12/2026, CI 47241823838) : le trait canonique est `com.apple.ink.pen`, alpha 0,5, masque nil, plage complète 0...40. Cause confirmée : conversion `.monoline` → `.pen`, pas le masque. Classification commune testée avant/après stockage aux opacités 10/50/85 %, distinction des stylos opaques, ordre sous encre et maintien de l'effacement. Seuils raster 0,50/0,75 inchangés. Nouveau build et suites obligatoires.

- **RG-29 (04/12/2026, #42)** : tester 29 puis 30 opérations validées, écriture continue >10 s (échéance non repoussée), geste en cours (ne pas interrompre), inactivité → background sans double archive, carnet intact sans archive, deux carnets, modification pendant l'archivage, erreur de dossier, fermeture forcée avant archive puis reprise, sauvegarde manuelle et avant mise à jour, restauration des deux générations. Clavier/tableaux conservent leurs délais 1 s/0,8 s. Calculs purs SaveBatch et BackupRevisions dans QualityChecks. Aucun gain énergétique mesuré.

- 04/12/2026 : extrait des deux politiques Foundation compilé/testé avec Swift 6.2.1 Linux, assertions RG-29 réussies ; la suite QualityChecks complète et les tests iOS doivent encore être exécutés sur CI. Vérifier aussi l'entrée arrière-plan pendant un backup manuel/pré-mise à jour et reprise après expiration.

- **RG-30 (04/12/2026, #44)** : volet Pages sans intervalle sous barre fixe (barre flottante ouverte/fermée, rotation, Split View, safe area) ; pas de recouvrement du bouton Pages ni de régression sélection/déplacement. Plume 2/9/12 pt : V aigus, zigzags, retours dans les deux sens, courbes, droite, pression/inclinaison, avant/après levée et réouverture ; contrôle des autres stylos et export. Survol compatible : bille/plume/pinceau/surligneur/gomme bitmap et objet, largeur au zoom 0,5/1/2/5, papier clair/sombre, disparition au contact/fin survol, hors page, menu, scroll/zoom et scène inactive ; aucun trait, historique, écriture disque ni minuterie. Tests purs jonction/diamètre et raster angle, validation physique requise.

- **RG-31 (#44)** : depuis la couverture, pincer jusqu'au zoom minimum (~0,22× de la taille ajustée), agrandir jusqu'au maximum (5×), répéter 5 fois, dézoomer jusqu'à voir plusieurs pages et revenir à la couverture. Le titre, les quatre bords et les objets restent alignés sur le papier sans rognage ni changement de format. Tester aussi PDF importé, page annotée, navigation horizontale et rotation. Test PDFZoomTests : géométries distinctes 100→22→500→100, couleurs des deux bords au raster, ancienne génération non réutilisée. Le compositeur et les pincements physiques restent à valider.

- Test UI CAR-05/RG-30 renforcé : mesure de la distance entre bouton Pages de la barre fixe et bouton de fermeture du volet, avant/après bascule de la barre flottante, captures associées. RG-31 vérifie séparément le chemin raster ; le pincement réel du compositeur reste manuel.

- RG-30 complément : curseur plein sans bordure, couleur active immédiatement mise à jour, gomme gris translucide, surligneur d'opacité visuelle min. 35 % sans changer l'encre. PencilHoverCursorTests vérifie calque unique, couleur, géométrie, absence de contour et interaction passive.

- Validation commune #45 : COMP-09/10/11 et AUTO-11 de Claude conservés en plus de RG-30/31. Rejouer les deux suites sur le commit intégré.

- Validation groupée #43/#45 : exécuter QualityChecks, InkTests, UITests et vérification IPA sur la même tête intégrée ; RG-29, RG-30, RG-31 et COMP-09/10/11, AUTO-11 restent exigés. CI #43 isolée réussie (47252644747/47252644823), ne vaut pas validation intégrée.


- RG-30 — Conserver les assertions UI existantes ; vérifier aussi portrait, paysage et Split View : jonction exacte, sans espace ni chevauchement. CI précédente : -10,5 pt, échec ; nouvelle CI requise.


- **RG-32 (#46)** : carnet 1/2 pages, pincer à fond et relâcher dix fois (portrait/paysage/horizontal), aucun ajout ni vibration ; un véritable tirage au-delà du bord ajoute une seule page ; tirage incomplet, diagonal, annulé, inertie : aucun ajout. Tester aussi carnet long. Calcul pur testé dans QualityChecks ; geste UIKit à vérifier sur appareil.

- **RG-33 (#46)** : sélectionner plusieurs miniatures contiguës et non contiguës, maintenir puis glisser vers début/fin/milieu ; conserver ordre relatif, contenu, identifiants, marques, et sélection ; filtre marque-pages, appui sans déplacement, simple tap et glisser seul hors sélection. Calcul d'ordre testé ; validation iPad nécessaire.

- **RG-34 (#46)** : sur iPad portrait/paysage et iPhone, ouvrir Fichiers depuis le choix bibliothèque, le choix sauvegardes, l'accueil (PDF, carnet, restauration), l'onglet et l'ajout PDF dans un carnet. Vérifier les emplacements système disponibles, navigation, sélection, annulation et réouverture ; sélectionner un dossier de test non productif et un PDF de test. Vérifier conservation des accès existants et absence de modification sur annulation. Comparer à l'app Fichiers et au sélecteur d'une autre app si le volet reste vide. Tester l'IPA signée Sideloadly ; ne pas changer de bundle ID. Validation physique obligatoire.

- **RG-35 (#46)** : réglage neuf surligneur 40 %, préférences personnalisées conservées, accès au pourcentage depuis barre flottante, persistance, anciens traits inchangés.
- **RG-36 (#46)** : lasso Pencil libre/rectangle, doigt défile sur papier et clavier par défaut ; exception doigt uniquement sur pages clavier du carnet activé, y compris carnet mixte, deux doigts zoom, poignées et mini-barre indépendantes, relance et sync iPhone/iPad. Test appareil indispensable.
- **RG-37 (#46)** : largeur curseur GPen T au début (bille/plume/pinceau, pression et inclinaison activées/coupées, 0,5/1/2/5×), gomme bitmap largeur fixe, objet repère, pas de réapparition pendant contact. Mesurer raster/vidéo sur Apple Pencil ; moteur natif et force avant contact restent estimatifs.
- **RG-38 (#46, ancien mode de surlignage remplacé par RG-45)** : calques papier/surligneur/texte clavier/objets/encre/images premier plan ; PNG opaque, semi-transparent et trous transparents, 40 % et passages distincts, texte coloré préservé ; image tournée, derrière/entre/devant les écritures, undo/redo et réouverture ; test raster source-atop et migration PageImage. Vérifier GPen T vivant/posé, moteur natif, gomme, miniatures, PDF/PNG/Goodnotes et sélection. L'aperçu natif peut différer avant validation du trait ; ancienne page OCR en mise en page historique conserve son comportement.
- **RG-39 (#46)** : mini-barre et poignées au-dessus du UITextView et de toutes les images, à tous les zooms ; toucher et déplacer, menus de calques, aucune sélection parasite.
- **RG-40 (#46)** : couverture au zoom extrême répété, changement de titre/style/couleur, rendu PDF net ; aperçu de secours stable, pas de nouvelle génération pendant le pincement. PDF importé inchangé.
- **RG-41 (#46)** : catalogue des polices de l'appareil, recherche et choix dans texte libre, clavier et titre, mesure/édition/export, ancien JSON et police absente repli ; conserver contenu exact.
- **RG-42 (#46)** : uniquement les quatre couvertures approuvées Édition, Silence, Colophon, Intervalle et les deux étiquettes Cartouche (rayon 5 px sur référence HTML 190 px) et Pastille fine. Vérifier choix et rendu fidèle, les 10 styles × 8 étiquettes explicites/Auto, titres longs, couleurs claires et sombres, polices, PDF et miniatures, relecture JSON des valeurs historiques, portrait/paysage, zoom. Les modèles refusés ne figurent pas dans les sélecteurs. Maquette approuvée ; rendu natif et appareil non vérifiés.

- **CI-01 (04/12/2026)** : quatre groupes indépendants à partir d'une compilation `build-for-testing` commune. À la tête a1683a5, 13 tests d'encre + 17 UI (4 clavier/collage, 5 compagnon/couvertures, 8 navigation/outils). `scripts/test_ui_test_shards.py` vérifie la partition et le refus des résultats manquants, dupliqués, ignorés ou erronés. Le plan échoue si un nouveau test UI n'est pas attribué. Chaque groupe doit produire un xcresult complet et les identifiants réussis attendus. La validation globale échoue en cas d'échec, annulation ou groupe non exécuté. Vérifier transfert des binaires, compatibilité Xcode/architecture, logs, captures, relance d'un groupe, temps total et minutes de runner. Aucun test retiré ; aucun assouplissement des assertions existantes. Exécution macOS à confirmer.

- **RG-43 (réconciliation v1.0.156)** : vérifier l'ouverture des formats 1 et 2, sauvegarde/lecture format 3 des plans d'image, police libre, lasso par carnet et champs cours/capture ; version 2 : lecture seule après écriture 3. Avec un carnet de cours à cadres, remplir les cadres puis passer en édition clavier : aucun cadre occupé ne doit redevenir un emplacement vide. Glisser les diapos pour échanger leurs cadres, déplacer les images libres entre plans sans déplacer les diapos, vérifier PDF/Goodnotes et synchro Mac/iPad. CI-01 : 31 scénarios après ajout du test création cours (13 + 18) ; expression de construction des points du test raster décomposée, même géométrie/assertions.

- **RG-44 (05/12/2026, #46, ancien comportement remplacé par RG-45)** : run 47438915114, 30/31 scénarios réussis ; seul `testTransparentImageMarkerPreservesAlphaAndText` échoue sur le canal vert du fond `Color.blue` (0,5333 vs < 0,03). L'alpha du trou, la bande semi-transparente et la bande opaque réussissent. Hypothèse : le bleu système iOS n'est pas le bleu sRGB pur. Utiliser un bleu sRGB explicite, conserver toutes les assertions et seuils ; ajouter une comparaison RVBA avec le fond bleu système non surligné, en clair et sombre, à 0,02 près. Aucun changement du rendu applicatif et aucune assertion assouplie. Confirmer l'hypothèse par une nouvelle CI ; le rendu UIKit en direct sur appareil reste à vérifier.

- **CI-02 (05/12/2026, audit redondance)** : `build-ipa` exécute les 6 tests de distribution, `ui-tests/plan` les 3 tests de partition (au lieu de 3 tests de partition exécutés deux fois). Changements exclusivement XCTest/partition : pas de nouvelle IPA identique ; changements QualityChecks/ShareChecks/vecteurs : contrôles IPA conservés, pas de simulateur inutile ; scripts PC : PC seulement. Le script de génération d'icônes et son JSON de palettes déclenchent IPA et simulateur, car XcodeGen les utilise. `passSetup` attend configuration ou accueil réellement accessible plutôt qu'une attente systématique de 6 s pour un bouton souvent absent ; premier lancement et relance restent testés. Les 31 XCTest, assertions, captures, contrôles d'intégrité et tests Swift/C# restent intacts. Comparer durées et vérifier les nouveaux filtres sur les prochains changements ciblés. Aucun gain mesuré à ce stade.

- **CI-03 (05/12/2026, vitesse sans perte de couverture)** : mesures CI (runs 78, 80, 83) : le groupe navigation/outils (9 tests) durait 7,5 à 18 min quand les trois autres finissaient en 2 à 12 min, et le groupe encre occupait une machine macOS (démarrage du simulateur ≈ 1 à 2 min) pour ≈ 10 s de tests. Nouvelle partition en quatre groupes de durées voisines (médianes des runs 78, 80, 83 : ≈ 260 à 285 s de tests par groupe, contre ≈ 545 s pour l'ancien navigation/outils) : compagnon-couvertures (6), dessin-barre-encre (4 UI + 13 encre), mode-cours (4), clavier-volets (5). Dans un groupe, XCTest joue les tests par ordre alphabétique (danse du compagnon avant le menu qui le masque). `scripts/test_ui_test_shards.py` vérifie en plus que l'encre est jouée une seule fois et refuse un test d'encre homonyme d'un test UI. Tests : apparence claire réglée au premier test (attente que le simulateur soit prêt) puis seulement si besoin (sinon XCTest attend jusqu'à 20 s le repos de l'app précédente) ; pauses fixes remplacées par l'attente de l'état réel quand elles ne font pas partie du scénario (texte reporté complet, boutons Annuler/Rétablir, compagnon masqué, volet IA fermé). Pauses conservées : frappe par rafales (RG-13), figures du compagnon, diapos d'exemple, rendu avant capture. Compilation des tests sans index (`COMPILER_INDEX_STORE_ENABLE=NO`). Mêmes 32 scénarios, mêmes assertions, mêmes captures. Run 47459193461 : 31/32 ; `testPasteTextFromOtherApp` échouait avec « Coller » touché via l'écran (SpringBoard) pour éviter les ≈ 60 s d'attente derrière l'alerte « Autoriser le collage » : après « Autoriser », l'app ne répondait plus aux requêtes du test (3 × 30 s). Toucher d'origine rétabli (les 60 s restent). Run 47461562880 : collage vert ; dans dessin-barre-encre, le 1er test n'a pas pu lancer l'app (« Failed to launch … Timed out », puis « background assertion pid 0 » au 2e) : l'apparence n'était plus réglée au premier test, réglage qui attendait que SpringBoard soit au repos. Rétabli pour le premier test de chaque groupe. Run 47463795802 : dessin vert ; `testKeyboardPageTitleStyle` en échec (« Neither element nor any descendant has keyboard focus ») : le toucher sur « Page de couverture » n'avait pas basculé l'interrupteur, le carnet avait une couverture et la zone clavier était hors écran (fragilité antérieure). Tous les interrupteurs passent par `setSwitch` : toucher habituel, puis, s'il n'a pas basculé, toucher du bouton lui-même ; état vérifié par une assertion, 3 essais au plus (création sans/avec couverture, dessin au doigt, encadré des notes). Run 47466546106 : un premier essai « toucher à 95 % de la largeur » ratait la couverture de la fenêtre de cours et fermait le panneau du dessin au doigt — abandonné. Les durées varient d'un facteur 2 à 4 d'une machine GitHub à l'autre (testDrawUndoRedo 38 à 141 s) : l'équilibrage réduit le chemin critique en moyenne, pas sur chaque run. Vérifier la durée de chaque groupe et le chemin critique sur plusieurs runs.

- **RG-45 (#52, 05/12/2026)** : remplacer le test source-atop par `testTransparentImageMarkerPreservesAlphaAndText` avec témoin de page opaque composée, PNG transparent/alpha 50 %/opaque, glyphes noirs/blancs, Multiply et Screen, un et deux gestes. `testMarkerErasurePreviewRestoresUnderlyingPage` vérifie le retour au papier pendant l'effacement. Tous les tests de géométrie, opacité, masque et sérialisation des anciens traits restent. L'export natif Goodnotes simple conserve ses objets éditables mais son rendu peut différer ; composition complexe dans fond PDF. Valider PDF/PNG à fort zoom, lisibilité, latence/mémoire iPad et Mac, avant livraison.
- **RG-46 (#52)** : `testEraserDiameterMasksAndConcurrentMerge`, `testNativePenErasureKeepsStrokeGeometry`, extension du test curseur : comparer diamètre extérieur de l'anneau vide à la zone géométrique, effacement répété, conservation des points/graine/transform, relecture et fusion des masques. Vérifier physiquement contact continu, absence d'offset en mode cours, changements de page et rotation, undo/redo et synchronisation réelle. CI-03 : 35 XCTest (19 UI + 16 encre). Pas de validation physique ni performance mesurée.

- **RG-45 / COMP-06 (#53)** : vérifier la commande de masquage accessible, la disparition et la persistance dans un autre carnet ; masquage synchrone via l'état du compagnon, autres actions toujours différées. CI bcc005f : seul COMP-06 rouge, 34/35 ; cause exacte non reproduite. Contrôler aussi les trois accès au réglage sur iPad.

- **CI-04 (05/12/2026, reprise ChatGPT, #53)** : retour ciblé à la partition verte CI-02 et à l'apparence réglée à chaque test. Conserver 19 UI + 16 encre, les contrôles de noms/couverture/compteurs, les attentes conditionnelles et le toucher sémantique corrigé par Claude (8e7cec3). CI 1782e7f : 31/35, 16/16 encre et COMP-06 vert ; quatre échecs UI (lancement, dessin doigt, deux couvertures de cours). Comparer la nouvelle campagne avant publication ; aucune assertion applicative retirée, aucune durée garantie.

- **Résultat CI-04 / #53 (05/12/2026)** : 47470700672 (64f3de7), partition, compilation et quatre groupes verts, 35/35 XCTest, aucun ignoré. IPA 47468087993 verte sur base applicative identique ; pas de gain de durée affirmé. Validation physique à faire.

- **RG-46 (#55, E01)** : remplace les seuils RG-29 de 10 s/30 par 600 s/500. Horloge simulée : 499/500, lot multiple, saturation, échéance non repoussée, brouillon, batterie inconnue/charge/5 %. Sur appareil : fermeture onglet actif/inactif, changement de scène, verrouillage, retour au carnet, batterie critique et arrêt normal si notification reçue ; réessai après échec, synchro, restauration des archives courante/précédente. Un crash/arrêt brutal peut perdre le lot ; clavier/tableaux inchangés. Archive à 600 s après persistance dirty et arrière-plan. Aucun test XCTest supprimé. CI à exécuter, autonomie à mesurer.

- **RG-47 (#55 A01–A03/A05)** : texte ABC en bordure, paysage/portrait, zoom et transfert par Objet : vérifier taille et contenu après enregistrement/réouverture ; options de sélection accessibles aux bords ; tableau éditable par ABC sans déplacement, lasso/objet toujours déplaçable. Déplacer plusieurs miniatures sans disparition. Calculs purs de containment ; CI et appareil requis, aucun résultat encore vérifié.

- **RG-48 (#55 B01–B02/C03/C05–C06/D01)** : arrêt cours sur une page entre deux autres : mêmes IDs, encre, textes, photos et ordre des autres pages ; seule la courante perd les cadres, nouvelles pages normales ; réactiver le cours. Caméra simple sans OK, sélection validée sur photo ; Terminer en continu/manuelle/pendant capture et retour sans photo tardive ; croix titre ne renomme pas avant OK. Calculs purs NewPageRule ; CI et appareil requis, aucun résultat encore vérifié.

- **RG-49 (#55 C01/C06)** : calcul pur du cadre normalisé (zoom, inversion du glissé, bornes). Sur iPad : Pencil seul trace ; doigt seul ne trace jamais, pincement et panoramique gardent le même recadrage, rotation/zoom ne déplacent pas la sélection sur la photo ; OK et Toute la photo. Fermer puis rouvrir chaque caméra pendant une demande d'autorisation, une capture et un résultat tardif : aucune photo de la session précédente n'est remise. Vérifier la dernière photo au clic Terminer, flash, caméra distante et retour de revue. CI/appareil requis.

- **RG-50 (#55 A04)** : insertion dans les deux sens, cadres vides, même cadre et cibles invalides (QualityChecks). Sur appareil : quatre diapos sur plusieurs pages, déplacer la dernière entre les deux premières, contrôler ordre/IDs/photos/originaux et notes/encre inchangés ; annuler/rétablir, sauvegarde et synchro, sortie explicite de cadre, réservation en cours, sélection mixte et copie. Tester aussi portrait/paysage. Aucune réorganisation globale des notes ; pas de suppression de données. CI à vérifier.

- **RG-51 (#55 A06)** : calcul pur des jonctions de 14 à 300 pt, voisins, segments inchangés, préfixe figé. Test raster existant étendu jusqu'à 100 pt, stockage/relecture. Sur Pencil : angles aigus, droits, zigzags, tailles 14/20/40/100/300, zoom, levée et export PDF. Aucun gain de rendu réel affirmé avant CI/appareil.

- **RG-52 (#55)** — Bibliothèque : corbeille visible vide/pleine en bas, annuler puis confirmer le vidage (seulement les carnets toujours dans la corbeille) ; sauvegardes externes intactes. Sélection multiple par bouton et appui long, infobulles, ouvrir/annuler/rouvrir PDF après choix du dossier de sauvegardes ; vérifier iPhone compact, iPad, Mac et accès direct au mode cours. Tests physiques à faire.

- **RG-53 (#55)** — Courbe du carnet et défaut des nouveaux carnets, points monotones, annulation, presets, import/export et fusion des métadonnées. Anciens traits inchangés ; tester au Pencil et après réouverture sur iPad. Tests de calcul intégrés.

- **RG-54 (#55)** — Cours : capture multiple, ordre des images après OK, suppression avant validation, annulation au singulier/pluriel, échec disque et reprise sans réinsérer les photos validées. Galerie des photos déjà envoyées : retrait de la seule photo et conservation des notes ; terminer pendant une capture/traitement. Test iPad physique et caméra nécessaire.

- RG-53 complément : interpolation cubique monotone, 4097 échantillons par courbe, continuité de pente, points exacts, plateaux et extrêmes, identité usine ; vérifier reset carnet/global, Appliquer/Annuler, persistance et Pencil physique. CI à vérifier.

- **RG-55 (#55 B03, fondation)** : calculs purs `lectureNoteRegionChecks` : portrait 1–4 cadres, 3 formats, grande/compacte, nombre de régions, limites de rangées, absence de chevauchement avec diapos et autres zones, espace droit/sous la diapo et jonction continue, paysage identique. Rendu, édition clavier, visibilité, export et persistance à compléter et tester ; CI non encore exécutée.

- **RG-56 (#55 D07)** : calcul pur du défaut OFF et priorité des choix explicites appareil/carnet ON et OFF. Sur iPad : nouvelle installation, mise à jour avec choix explicite, réactiver les étiquettes, vérifier recherche/OCR/IA. D04 : vérifier la clarification de l'onglet Pages et compléter les aperçus. B03 : vérifier le contour en L continu dans l'aperçu, les pages, les miniatures et PDF ; paysage et cadres de diapo inchangés, interrupteur historique conserve son comportement. Édition clavier en L et personnalisation B05 non encore implémentées. CI et appareil requis.

- **RG-57 (#55 E01/E02, candidat)** : remplace les seuils RG-46. Horloge simulée 10 000 changements sans déclenchement anticipé, échéance 1200 s, réarmement après succès ; seuils 5 %/1 %, charge et inconnue. Vérifier un seul échéancier par carnet même avec clavier/tableaux, enregistrement sans archive auto, changements pendant archivage, erreurs de stockage, réouverture, fermeture onglet actif/inactif, scènes, bouton à côté de Pages et copie manuelle de tous les carnets même auto OFF. Copies manuelles indépendantes des deux versions automatiques, restaurables après renommage ; vérifier absence d'écrasement. CI et appareil requis. Rétention snapshot et métadonnées bibliothèque à compléter.

- **RG-58 (#55 E03/D04/D06, candidat)** : tests purs des cadences et conservation de pression/angle/inclinaison ; sur iPad, vérifier premier/dernier point, contact rapide/lent, tracé maintenu, pression et rotation, zoom, formes, moteur natif intact, changement manuel de profil sans mutation des anciens traits. Comparer Instruments CPU/GPU/énergie/latence ; pas de gain affirmé. Vérifier aperçu papier/couleur et police/taille ; réinitialisation avec carnets et archives existants, clés et signets conservés. Réinitialisation des autres réglages et choix Prune à compléter.

- **RG-59 (#55 B05/A04)** : tests purs masque général réversible, héritage, fusion indépendante, encodage, format 4 lisible/écriture bloquée sur ancien client. Sur appareil : deux carnets avec styles distincts, ON/OFF et fond/bordure, maintenir bloc vide pour override puis héritage, fermer/rouvrir et synchro/export, déplacement de diapo sans déplacement des notes. A04 : tap, maintien léger haptique, glisser libre ou insertion, annulation et maintien immobile sans ordre modifié ; zoom, pan, Pencil, lasso, sélection classique, édition tableau, texte et poignées inchangés. Tester les deux orientations, plusieurs pages, réduire animations. Tests physiques indispensables.

- **RG-60 (#55 B03)** : layout clavier sérialisé par emplacement, angle exclu, texte à droite puis sous diapo sans propagation. Sur iPad : saisir et coller texte multiligne, focus dans partie basse/haute, accents/clavier IME, texte long et accès texte complet, supprimer/annuler, notes historiques (une zone simple, plusieurs, liens/IA), déplacement de diapos, fermeture/rouverture, synchro, restauration, PDF/PNG/Goodnotes (L dans fond PDF), paysage inchangé. Vérifier aucune perte de chaîne ni chevauchement avec diapos et contrôles, y compris au zoom. CI et appareil requis.

- #55 : vérifier sauvegarde bibliothèque complète + restauration dossiers/réglages, rotation automatique après copie manuelle, destination imbriquée rejetée explicitement, archive v1/v2, dernière copie valide ; première installation vide → Prune (si iOS autorise), ancienne installation → icône inchangée, réinitialisation → Prune sans perte de clés, signets, palettes ni dépenses ; tester TextKit en L et export réel.

- #55 : vérifier la zone L vide → ouvrir l’éditeur complet → saisir → fermer et relancer sans perte ; vérifier barre des outils en portrait, paysage et Split View : aucun bouton ne se recouvre, Pages et Sauvegarder restent adjacents. Tests purs supplémentaires : destination de snapshot source/enfant/alias refusée, dossier distinct accepté.

- **RG-61 / CI-03 (#55)** : run 47537465297, seul test en échec `testPasteTextFromOtherApp` : délai de snapshot après Allow Paste, les quatre autres tests du groupe réussissent. Remplacer la lecture synchrone depuis ⋯ par PasteButton et NSItemProvider ; même test, même assertion et même capture. Vérifier OBJ-08/09/11 (objets natifs, encre, photo, image externe, texte externe), contenu réellement collé, refus/absence du contenu, retour au carnet et persistance ; test physique requis. Aucun contournement de la permission.

- **RG-62 / CI-03 (#55)** : sur a24dd2b, IPA verte 47539973148 ; UI 47539973150 rouge sur collage (message absent après 6 s de recherche d’une alerte inexistante) et CompanionDance (premier lancement après setup). Le toast dure 2,5 s. Vérifier immédiatement le message après PasteButton, puis quitter/rouvrir/rechercher le texte exact. Bloquer les interactions derrière l’installation jusqu’au retour de l’API icône ; traiter exclusivement sa confirmation système dans XCTest. Hypothèses à vérifier, pas de test retiré ni assertion assouplie.

- **RG-63 (#55)** : 30d039b IPA verte, UI rouge (5 tests : 3 premiers lancements bloqués, FloatingBarToggle création, PasteTextFromOtherApp). Supprimer tout appel à setAlternateIconName du setup : Prune primaire au build, alias AppIconPrune et Porcelaine conservés, Lavande sélectionnable. Vérifier démarrage neuf et migration ancienne, contrôle natif de collage activé et accessible, remise des fournisseurs, fermeture du volet, toast et recherche du texte après réouverture ; image et objet natif inchangés. Pas de test ni assertion supprimés ; nouveau défaut explicite, ancien choix primaire Lavande non distinguable par iOS. Test physique requis.

- **RG-64 (v1.0.189, signalement iPad réel)** : création impossible pour l'utilisateur malgré CI candidate #57 verte. Le formulaire doit proposer une seule commande d'aspect (ni Fond des notes ni Bordures des notes). `testCreateCourseFromNewNotebook` utilise l'entrée normale, garde la couverture, choisit cours, teste OFF/ON/OFF, crée, ferme, relance, retrouve et ouvre le carnet puis vérifie la préférence. Vérifier aussi carnet libre, dossier, mode photo, clavier, titre vide, paysage/portrait, stockage local et dossier iCloud/externe réel ; erreurs de permission ou stockage plein et réessai même UUID sans doublon. Le code regroupe les réglages dans la première persistance et diffère la navigation jusqu'à onDismiss. Cause exacte appareil non reproduite, ne pas annoncer résolu avant validation réelle.

- RG-64 : exécution ciblée temporaire sur chatgpt/notebook-creation-hotfix, uniquement testCreateCourseFromNewNotebook ; vérifier exactement 1 test réussi, 0 échec/ignoré. Aucun test retiré ; main conserve sa partition complète.

- **RG-65 (parcours exacts demandés)** : testCreateExactPortraitLectureNotebook : lancement, Nouveau carnet, Cours avec diapos, Portrait, 2 diapos/page, titre laissé vide, couverture conservée, Minimal, Carte, New York, Ligné, Blanc, Portrait. testCreateExactLandscapeFreeNotebook : Nouveau carnet, Carnet libre, Sauge, Classique, Pastille, SF Pro, Quadrillé, Blanc, Paysage (titre non saisi, autres choix par défaut). Chaque option touchée et sélection vérifiée ; ouverture effective, une seule nouvelle tuile, même UUID après relance, propriétés réellement persistées exposées au résumé accessible, réouverture et captures. Après RG-64 isolé, campagne uniquement RG-64 et ces deux scénarios ; aucun autre test UI lancé sur cette branche. Appareil réel toujours nécessaire.

- **RG-66 (v1.0.189, crash physique)** : rapport du 05/12 20:08 : EXC_BAD_ACCESS sur Stack Guard, thread principal, récursion du décodeur de types Swift depuis EditorScreen.editorSurface. Réutiliser les trois XCTest ciblés RG-64/65 (ouverture après Créer, fermeture, relance, réouverture, unicité et persistance) et compiler l'IPA Release. Sur iPad réel : ouvrir un carnet existant, créer libre/cours, importer PDF et .sidenotes, vérifier barre fixe/flottante, volet Pages joint au chrome, options, caméra, alertes et retour accueil. Pas de preuve de résolution physique à partir du simulateur.

- **RG-67 (#59)** : sélection de pages non contiguës, déplacement avant/après, toutes les pages, marque-pages filtrés, suppression d'une source/cible et modification de l'ordre pendant sauvegarde ; annulation sans mutation, ordre et page active après réouverture. Tests purs d'identité ajoutés ; crash physique non reproduit.
- **RG-68 (#59)** : étendre `testNativePenErasureKeepsStrokeGeometry` à trois traits déjà sérialisés ; un geste transversal doit supprimer les pixels des trois après sérialisation et conserver les zones intactes. Sur iPad : aperçu, levée, deuxième geste, annuler/rétablir, réouverture et export ; cause non établie, pas de correction de gomme dans cette étape.
- **RG-69 (#59)** : trois allers-retours francs reconnus dans les deux orientations ; quatre balayages, écriture liée, mmm, lll, cercle et trait droit restent négatifs. Vérifier fausses détections et couverture du trait réel au Pencil. Anciennes préférences Natif → GPen T, réglages par type de stylo et lecture anciennes encres ; insertion tableau depuis chaque outil sans changement ni autofocus ; palette générique absente sur image/tableau uniquement, commandes de couleur du tableau conservées. Déplacement direct du tableau reste à réaliser.

- RG-70 (#59) : géométrie barre V2 en portrait/paysage/compact : gauche Pages/disquette/loupe ; centre outils/tableau/galerie/IA éventuelle ; droite Cours/Photo ; seuls les outils centraux défilent. Volet joint au chrome. Collage : test existant migre du menu ⋯ au maintien sur page, même assertion de texte retrouvé après réouverture ; permission iOS conservée.

- RG-71 (#59) : changer police et taille sans sélection, écrire, changer de taille immédiatement, saisir accents/IME, changer de page, fermer/réouvrir ; le choix explicite prime sur les réglages globaux sans reformater le contenu. Changer les valeurs dans un autre carnet ne modifie pas le premier. Vérifier format 5/lecture des anciens carnets, sauvegarde et sync. Maintenir un tableau hors mode Texte, déplacer, annuler, sauvegarder en cours de geste ; aucun tableau perdu, mode initial inchangé. Vérification physique obligatoire.

- RG-72 (#59) : balayage à deux doigts sur carnets/dossiers et pages, non contigus, dans les deux orientations ; gestes à un doigt, appui long, menus, défilement, annulation et reprise préservés. Tests purs d'intersection de segment et ancêtres. Sur iPad : geste à deux doigts rapide/lent et boutons proches ; vérifier navigation et sélection.
- RG-73 (#59) : dépôt individuel/groupe dans corbeille, retour hors cible sans suppression, couvercle/agrandissement et réduction des animations, dossier imbriqué avec carnet déjà en corbeille, restauration intégrale sans modifier les liens parents et sans réactiver les carnets supprimés individuellement. Relance, iCloud, sauvegarde, favoris, déplacements. Les carnets seuls gardent 30 jours ; dossiers conservés jusqu'à confirmation explicite de suppression définitive (aucune purge récursive automatique sur contenu iCloud non téléchargé). Tester échec de stockage et restauration. Tests physiques indispensables.

- RG-71/73 : étendre le test de frappe à un changement de taille explicite et le test de décodage aux métadonnées de carnet (merge indépendant police/taille) et tombstone de dossier. Poignée de déplacement en mode Texte, annulation et maintien hors texte, sauvegarde pendant le geste ; tester restauration et absence de suppression en cas d'erreur.

- RG-74 (#59) : après l'échec de compilation SwiftUI de LibraryView:416 sur 645b1e3, compiler l'IPA optimisée et la suite iPad. Rejouer les tests existants d'ouverture, maintien, favoris, création, import et persistance ; sur appareil vérifier aussi les deux nouveaux gestes, l'ancre de la corbeille et les confirmations. Les frontières structurelles ne doivent changer ni l'ordre des modificateurs, ni la navigation, ni les préférences de géométrie.

- RG-75 (#59) : sur da026e7, la CI 47581344260 échoue à la ligne 548 de testCreateCourseFromNewNotebook après le toucher Mode cours ; une permission caméra apparaît. Le carnet existe après relance. Vérifier les zones tactiles Cours/Photo et les libellés, l'ouverture des réglages depuis la barre (pas via le menu), puis lecture du choix OFF d'origine. Sur iPad en portrait et paysage et sur iPhone, défiler les outils centraux puis toucher séparément les extrémités ; Photo doit toujours ouvrir la capture et Cours les réglages. Aucune assertion de persistance retirée. Nouvelle CI obligatoire.

- RG-77 (#59) : sur 7fc8442, RG-75 passe mais testCreateExactLandscapeFreeNotebook échoue sur paperStyle.grid (ligne 578, job 145890403659), parcours précédemment réussi. Hypothèse de toucher pendant animation/défilement : exiger centre visible, cadre stable et toucher central sans retenter le choix ; vérifier isSelected et toutes les propriétés persistées après relance. Les deux parcours exacts restent obligatoires ; la cause applicative n'est pas établie. Si échec répété, inspecter capture et hiérarchie. Aucun test retiré.

- RG-83 (#61 optimisation 1–4) : QualityChecks compare recherche binaire, fenêtres candidates et ancien parcours exhaustif, dans les deux orientations, pour 0/1/10/100/500 pages, limites de l'espace entre pages, UUID absents et ordre inversé. Sur iPad : vérifier ouverture, déplacement, suppression, zoom, défilement horizontal/vertical, pages de frappe épinglées, Pencil/GPen T, gomme, lasso, ancien dessin, export et actualisation des miniatures (encre, texte, sélection, undo/redo et sync). Mesurer sur les mêmes carnets 10/100/500 pages avant/après ; aucune mesure physique revendiquée.

RG-83 complément : QualityChecks vérifie une révision locale de miniature et l'invalidation globale, plus le refus des déplacements de dossiers vers soi-même, un descendant ou une chaîne déjà cyclique. Le chemin des dossiers conserve l'ordre des noms sans insertion au début du tableau.

- RG-84 (#61 modularisation) : compiler les fichiers du répertoire Quality avec les tests existants sans en retirer ; le test composé des politiques de sauvegarde vérifie délai initial, révision obsolète, confirmation de la révision courante et géométrie de tirage. Exécuter tous les groupes UI et XCTest existants (navigation/outils, encre/rendu, clavier/collage, compagnon/couvertures) et compiler l'IPA Release. Sur appareil : vérifier ouverture, onglets, gestes, zoom, corbeille, import/export, Pencil et iCloud. Aucune mesure énergétique ou de vitesse déduite d'un découpage de fichiers.

- RG-85 (#61 autonomie) : QualityChecks couvre historique borné et branche redo, reset, géométrie verticale/horizontale et gap, recherche de visibilité, cache hit, générations et libération par page, échec média retentable, miniatures bornées, écritures idempotentes UserDefaults isolées (tableau/dictionnaire et valeur optionnelle). Sur iPad : vérifier 100 pas undo/redo, frappe et sélection, changement d'orientation, pages épinglées, ouverture/capture/export d'ancien carnet, réglages d'outils sur plusieurs onglets et réouverture après migration. Mesurer cache, CPU, RSS et énergie sur les mêmes carnets 10/100/500 pages ; pas de mesure physique revendiquée.

RG-85 XCTest : EditorDomainTests exerce les contrôleurs réels (historique, ordre/révision/scroll/layout et pages épinglées, révisions de médias, migration des anciens 5 préréglages sur une suite UserDefaults isolée, absence d'écrasement d'une clé modifiée par un second éditeur). La partition encre-rendu découvre automatiquement les tests dans InkTests.

- RG-86 : #68 (47727584488), #69 (47730100437) et #70 (47731790091, groupe compagnon-couvertures) échouent sur la stabilité des options à des endroits variables ; les journaux montrent des lectures AX de plusieurs secondes. Préserver trois échantillons stables, centre dans la zone utile, un seul toucher, sélection confirmée, création réelle et vérification de chaque réglage persisté. Budget monotone borné 45 s et 12 défilements, un cadre lu par échantillon, ne pas défiler si le centre est déjà visible ; capture diagnostique si échec. ANN-01 (#69) : vérifier absence de couverture, fermeture réelle du panneau et stylo actif avant l'unique trait ; attendre l'état Annuler avec budget adapté aux lectures AX (25 s), conserver Annuler/Rétablir et leurs assertions. Cause applicative de l'échec ANN-01 non démontrée ; ne pas présenter cette correction du protocole de test comme correction prouvée du moteur d'encre. Exécuter tous les groupes sans réduire la partition.

- RG-87 : EditorRemainingDomainsTests couvre les six contrôleurs : encre et sélection sans mutation de l'original, rotation et notification de geste sans doublon, cache texte et conservation du texte sale/focus, préparation et confirmation de sauvegarde avec échec simulé, cadence sync/absence de lecture distante durant l'interaction, réservation de cadres et exclusion des questions IA concurrentes par page, image invalide. Tous les XCTest historiques et groupes UI conservés. Appareil : encre PencilKit, lasso/rotation, pagination/clavier, sauvegarde interrompue, sync iCloud, photo libre/cours/distante et IA. Vérifier CPU/RSS/énergie sur 10/100/500 pages avec protocole identique ; pas de benchmark physique revendiqué.

- RG-88 : EditorBoundaryTests exerce les dix propriétaires par leurs contrats, sans instancier NotebookEditorModel ni un vrai carnet : mesures de layout, snapshot paresseux, rendu de miniature seulement sur miss, modes de saisie et configuration encre, lecture des pages non retenues, déplacement avec police intacte, pagination avec échec de création puis récupération du texte intégral, refus de confirmation sur écritures en attente, annulation du polling, transitions de capture et exclusion des notes. Le contrôle Python vérifie les dix fichiers, l'absence de référence directe à un autre propriétaire/NotebookEditorModel/LibraryStore/BackupManager et la confidentialité des tâches et transitions. Il ne remplace ni la compilation ni les tests d'intégration. Conserver tous les groupes UI et les assertions historiques. Vérifier création de plusieurs pages clavier, curseur, annulation, lasso/masques, export, capture distante, iCloud, reprise de sauvegarde sur appareil réel. Aucun benchmark physique revendiqué.

- RG-89 : QualityChecks vérifie un delta de 3 entrées sur 500, insertion/suppression, undo/redo et branche bornée. EditorPerformanceTests vérifie les deltas du snapshot, reprise d'écriture, lot vide sans appel de stockage, sélection non supprimée, observation locale et globale, texte identique, réutilisation du raster. Conserver tous les tests PencilKit (masques, largeur, couleurs, composition alpha/multiply/screen, sérialisation), UI et frontières. Validation physique : carnet de 10/100/500 pages, trait fin et large, gomme partielle, lasso multi-objets, texte et marge, undo/redo, fermeture/réouverture, stockage indisponible et deux appareils iCloud. Mesures CPU/GPU, FPS, RSS, allocations et énergie avant/après sur appareil identique. Aucun résultat de performance physique revendiqué.

- RG-89 correctif CI : groupe encre-rendu 146375054078, quatre tests de persistance en échec, pages vierges indépendantes considérées modifiées. Comparaison commune de l’encre : vide/vide équivalent, nombre de traits différent toujours différent, égalité rapide puis octets complets si nécessaire. Test de suppression réelle et de delta vide ajouté ; toutes les assertions RG-87/88/89 maintenues.


- RG-76 (#61, lot 2a) : testVerifiedInkRejectsCorruptAndMismatchedPayloads couvre les octets valides, le dessin vide authentique, l'ancien format sans empreinte, le fichier vide, corrompu même avec empreinte correspondante et le fichier valide portant une autre empreinte. Test manuel/injection sur copie d'un carnet : empêcher le téléchargement du dessin annoncé, le remplacer par un dessin différent ou par des octets invalides ; l'export natif doit échouer sans produire de nouvelle archive, la fusion distante doit conserver le tracé local en mémoire et signaler l'erreur. Réessayer après restauration du bon fichier. Vérifier également l'archive d'un carnet ancien et l'absence de média obligatoire. La protection de l'ouverture initiale et des écritures de médias reste un lot séparé.

- RG-78 (#61 lot 2b) : testInkReadStateDistinguishesMissingBlankAndCorrupt injecte fichier manquant avec et sans empreinte, marqueur .icloud, mauvais octets, empreinte décalée et restauration d'un fichier valide ; contrôle l'absence de réécriture. Sur copie d'un carnet réel : ouvrir avec une encre annoncée indisponible, constater écran de protection, essayer écriture/sauvegarde/fermeture sans modification des octets ni de l'empreinte ; restaurer le bon fichier, toucher Réessayer, vérifier réouverture et modification normale. Répéter lors d'une actualisation distante et avec Pencil/iCloud. Le test unitaire ne remplace pas l'essai complet de l'éditeur et du fournisseur de fichiers.

- RG-79 (#61 lot 2c) : testMediaWriteRejectsMissingBytesAndPreservesExistingFile contrôle données nil/vides, écriture réussie, chemin parent impossible et octets existants inchangés. Sur copie de carnet, injecter refus d'écriture pour insertion, collage et lot IA ; aucun objet fantôme, pas de message de succès, page et sélection existantes intactes pour insertion/collage d'image. Réessayer avec stockage accessible ; contrôler alpha PNG, JPEG, rendu, export et réouverture. Les écritures de diapos, recadrages, duplications et transferts de clips restent un lot séparé.

- RG-80 (#61 lot 2d) : testPhotoPairPreflightAndSecondWriteFailure injecte original vide, aperçu absent et chemin de second fichier impossible ; aucune écriture avant validation des deux entrées, original récupérable après panne, succès vérifié octet par octet. Sur copie d'un carnet : capture libre, mode cours à cadres et ancien mode cours, conversion image→diapo puis Annuler, rognage ; injecter échec de stockage, vérifier absence de photo fantôme et de callback de succès pour échec média, cadre libéré et octets source préservés. Vérifier qualité et OCR, iCloud, reprise après rétablissement. Une page créée pour un cours peut rester vierge si la capture échoue ; confirmation de persistance des métadonnées et demande distante à traiter avec transactions. Transferts de clips et ancien writeFiles restent séparés.

- RG-81 (#61 lot 2e) : testClipMediaRequiresEveryReferencedFile contrôle chaque fichier obligatoire absent/vide, clip sans médias et lecture de fichier absent. Sur copie de carnet : sélectionner encre, texte, tableau, image et diapo ; injecter original/crop/image manquant, copier/couper/dupliquer/coller, vérifier que la sélection et les données restent intactes, aucun objet fantôme. Réessayer après téléchargement ; vérifier IDs distincts, ordre/position, annulation et copie inter-carnets. Ancien clip incomplet explicitement refusé plutôt que collé partiellement ; format 1 intact. Test physique et stockage réel requis.

- RG-82 (#61 lot 2f) : testReviewMediaCommitPreflightAndPublicationBoundary vérifie données manquantes, destination dupliquée, panne réelle du deuxième fichier, ancien rognage inchangé si une écriture antérieure échoue, publication appelée une seule fois après succès, refus d'une confirmation de métadonnées sur un chemin impossible. Sur copie de carnet : injection d'échec média, puis échec document.json, vérifier éditeur ouvert, encre existante intacte, reprise du même UUID, pas de fermeture sur échec ni de doublon après relance. Vérifier récupération iCloud, réouverture et export ; la transaction globale et les pannes après remplacement d'un rognage restent à traiter.

- RG-90 : intégrer et exécuter sans suppression les tests des deux chaînes, y compris les protections d'encre, médias, presse-papiers, confirmation de persistance et les tests de performance différentielle. Vérifier compilation IPA, groupes UI/XCTest, Pencil et iCloud physique. Les résultats des branches séparées ne valident pas le candidat intégré.

- RG-91 (retour utilisateur) : testRG91ObjectEraserKeepsCorrectPresentationBetweenGestures et testRG91ErasingLastMarkerDoesNotRevealNativeInkEarly. Trois traits séparés, suppression un par un, contrôle du dessin/raster et absence de transition native à chaque levée ; dernier surligneur supprimé ; sortie explicite de la composition. Sur iPad : reproduire au stylet, au doigt, avec/sans surligneur, page PDF, zoom, annulation/rétablissement et gomme partielle, contrôler que chaque trait disparaît avant de reprendre le stylo. Les XCTest vérifient l’état et le raster, pas la réapparition effective des tuiles GPU sur appareil.

- RG-92 : reproduction exacte utilisateur : plume, plusieurs traits, gomme, lever Pencil (trait doit rester absent), reprendre plume, dessiner ailleurs (pas d’effacement tardif). Tester normal et partiel, dernier trait, même page et zoom, annuler/rétablir, sauvegarde et réouverture. Test RG-91 corrigé (expressions Swift trop complexes dans job 146458459420), RG-92 XCTest vérifie maintien de composition après validation partielle, raster renouvelé et absence de masque transitoire. La toile native reste transparente pendant la préparation ; libération seulement au callback PencilKit si dessin du modèle, dessin attendu et source concordent, aucun geste actif. Un callback absent laisse la composition en place. Test physique obligatoire : le simulateur ne prouve pas la fraîcheur des tuiles GPU.

- RG-93 : ouvrir le carnet de cours portrait 4 diapos 4:3 avec ratios 1,3286 / 1,2912 / 1,3293 / 1,3077 ; vérifier les bords des cadres, rognage répété, déplacement, sortie du cadre, annuler/rétablir, réouverture, synchronisation, PDF et Goodnotes. XCTest `testRG93LectureFramesAlignOldPhotosAndKeepSourceAspect` : ancien JSON, dimensions, aspect original, identité, texte, photo libre, idempotence, rognage et aller-retour JSON. QualityChecks : centrage et proportions. Tester aussi 1–4 cadres portrait/paysage. Aucune validation physique à ce stade.

- RG-93 correctif CI : job 146642191134, échec du test existant à l'aller-retour JSON. `SlidePhoto` implémente Codable manuellement : ajouter `slotFrameAspect` aux clés, lecture tolérante et écriture optionnelle uniquement pour un cadre. Conserver l'égalité intégrale du round-trip, ajouter assertions sur cadre/ratio, donnée invalide et photo détachée. Aucun test retiré.

- RG-94 : `testRG94JournalVisitsOnlyChangedPageAndRetainsFailedWrites` vérifie 500 pages initiales, zéro page sans mutation, une page modifiée, échec et reprise, repli complet. QualityChecks : tickets anciens, déduplication et invalidation. Sur appareil : stylo/gomme, lasso inter-pages, annuler/rétablir, rognage, ajout/suppression, reprise iCloud et réouverture.

- RG-95 : `testRG95InterruptedPairRecoversAndRejectsConcurrentBytes`, `testRG95PairRejectsStalePreparationBeforeWriting` : interruption après encre, octets concurrents conservés, reprise et nettoyage seulement après succès, préparation périmée sans publication. Sur deux appareils : iCloud hors ligne, réouverture, arrêt forcé après journal, gomme dernier trait, annulation et copie archive. Ne pas présenter la reprise locale comme transaction distribuée.

- RG-96 : `testRG96StorageWorkerRunsOffMainAndPropagatesFailures`, `testRG96RemoteProbeConservativelyReconcilesMissingDirectory` ; vérifier captures libres/cours/galerie, réservation annulée pendant I/O, fermeture ou changement de stockage, iCloud indisponible, présence et conflit, aucun changement de cadence. JPEG et rendu inchangés. Profilage de l'écriture restante sur iPad.

- RG-97 : QualityChecks ordre de 500 pages, pages distantes non téléchargées, suppressions et ordre utilisateur ; vérifier sauvegarde d'une page, texte multi-pages, tableaux, reprise, déplacement/suppression, ancien carnet et fusion iCloud. Aucun gain chiffré sans profilage.

- RG-95 complément : `testRG95FirstDrawingAndBinaryJournal` injecte une interruption lors du premier trait (fichier d'encre absent), vérifie le journal binaire et la reprise. Vérifier également lecture seule visible sur conflit et restauration après reconnexion.

- RG-97 complément : sauvegarder la page A pendant une modification distante de B, puis vérifier que B reste détectable au sondage ; date indisponible = nouvelle vérification, aucun acquittement optimiste. Validation iCloud physique requise.

- RG-95 complément : `testRG95InkConflictMaintainsMatchingPageHash` vérifie la cohérence du dessin fusionné et de son empreinte, conservation des deux traits et refus du hash vide ambigu. Le système NSFileVersion et les conflits réels nécessitent deux appareils. RG-94 : confirmation périmée réinitialise la référence plutôt que perdre une mutation.

- RG-98 `testRG98ImmutableInkRevisionWithOutOfOrderDelivery` : pointeur de dessin vide reçu avant le miroir, révision manquante refusée, révision valide lue sans modifier le miroir, ordre inverse, empreinte incorrecte et chemin invalide. Essais de deux appareils requis.

- RG-99 `testRG99WriteReceiptSurvivesCancellationAndCanBeJoined`, `testRG99MetadataCompareAndPublishRejectsStaleBytes`. Tester sur iPad trait pendant autosave, annulation de tâche, fermeture/ajout/suppression, reprise après échec des métadonnées, conflit iCloud et sauvegarde manuelle ; mesurer la latence du chemin courant et des barrières.

- RG-100 `testRG100RichGenerationRejectsStaleAcknowledgement` : génération clavier/marge. Vérifier lots de pages, objets, tableaux, redistribution de texte, interruption et reprise, fermeture durant une écriture. Tests d'intégration du lot à compléter.

- RG-100 `testRG100BatchReplaysUnwrittenPageAfterInterruption` : panne injectée avant seconde page, journal conservé, reprise et confirmation des deux pages. RG-101 QualityChecks : durée de rétention, réutilisation, critères d’éviction. Vérifier sur appareils iCloud l’éviction et le retour hors ligne ; tests de collecte locale à compléter.

- RG-101 `testRG101LocalCollectionProtectsReferencesAndRequiresTwoObservations` : deux observations, page orpheline référencée, racine externe, métadonnée inconnue. RG-100 : base complète et conflits de document ; validation iCloud physique requise.

- RG-100/101 : le test d'interruption vérifie également qu'une révision distante empêche la reprise sans écrasement ; le test de collecte vérifie le blocage en présence d'un journal de lot. Réessai via l'échéancier existant lors d'un geste.

- RG-102 `testRG102JournalLocationIgnoresDirectoryMarkerButRejectsOtherNotebook`, `testRG100BatchReplaysUnwrittenPageAfterInterruption` : round-trip plist, URL de répertoire avec/sans slash, autre carnet refusé avec journal intact, conflit distant et reprise. ANN-01 : attente directe de l'état des boutons et assertion avant chacune des deux captures, mêmes délais et geste unique. Vérifier la suite encre-rendu et navigation ; l'origine du timeout screenshot n'est pas confirmée.

- RG-103 `testRG103CatalogPreservesFolderAndTrashSemantics` : regroupement, parent masqué, corbeille et identité. CI/appareil requis.

- RG-104 `testRG104PageObjectsObserveOnlyTheirOwnPage` ; validation sur iPad et profilage requis.

- RG-105 : `testRG105StoredNotebookAndPageObservation` — modification, réordre, suppression/recréation, isolation carnet, couverture et papier.
- RG-106 : `testRG106CaptureMembershipIsLocal` — OCR/IA, début/fin et absence d'invalidation voisine.
- RG-107 : `testRG107CatalogKeysIgnoreOnlyIrrelevantChanges` — métadonnées sans effet sur tri, identité, ordre, date, dossier et corbeille.
- RG-108 : `testRG108ObservationAndCatalogBenchmark` — 10/100/500 pages/carnets, fan-out 1, p50/p95 des opérations, 30 mesures après chauffe, sans seuil temporel fragile ; vérifier les logs `P2-BENCH` et effectuer les mesures physiques décrites dans `docs/PERFORMANCE_P2.md`.

- RG-109 `testRG109SelectionAndLassoInvalidateOnlyAffectedPages` : sélection initiale, transfert, suppression, lasso et absence de notification d'une troisième page.
- RG-110 `testRG110CatalogTimestampChangesPreserveOnlyStableOrder` : mise à jour de dates sans changement de classement, égalités stables, ordre corbeille et restauration.

- RG-111 : `testRG111DirectObjectMutationAndIndividualObservation` — objet connu, présence de liste, propriétaire multiple, suppression/recréation, isolation objet/page et absence d'invalidation sur valeur identique.
- RG-112 : `testRG112InkPageRevisionsAndBulkReplacement` — trait, remplacement global, retrait du dernier trait, révision de la page voisine inchangée. Vérifier également les tests gomme normale/partielle et ANN-01 existants.
- RG-113 : `testRG113ScopedFocusAndObserverLifecycle` — focus transféré, métadonnées indépendantes, suppression, remplacement du propriétaire de session, fermeture et lecture tardive sans recréation de cellules.
- RG-114 : `testRG114IncrementalCatalogMatchesFullRebuild`, `testRG114ReconcileKeysBeforeIncrementalUpdate` — 120 mutations, déplacements, corbeille, ancêtres masqués, ordre stable, clés actualisées après repli historique.
- RG-115 : QualityChecks, libération des caches d'image/miniature des pages retirées, conservation des pages actives.
- RG-116 : `testRG116DirectMutationBenchmark` — 10/100/500 pages/carnets, 30 mesures après deux tours de chauffe, p50/p95, égalité des données/index et une seule page changée. Voir `docs/PERFORMANCE_P2.md`. Aucune comparaison de temps imposée au runner.

- CI-M01/M02 : tests de graphe et clés exactes, ajout des domaines Quality et PageLayoutIndex ; sources Swift identiques au build IPA, contrôles rejoués même cache chaud. CI-M03 : archive XCTest compilée à froid sur main, métadonnées et xctestrun vérifiés, quatre groupes intégraux.
- CI-M04 : `scripts/test_release_gate.py` — SHA/branche/événement exacts, dernière campagne en cours ou annulée bloque la publication ; IPA/intégrité, UI et CI modulaire requises. Contrôles à exécuter sur la tête consolidée.

- CI-M04 : régression de génération du workflow UI, vérifier la commande de contrôle xctestrun complète et l'étape upload distincte dans `test_release_gate.py`.

- 08/12/2026 — COURS-35 / CI-M04 : le job 147078991389 a exécuté cinq tests, quatre verts ; échec de testNewPageLikePrevious à l'attente de lecture AX du toggle (ligne 778). Le contrôle existe dans LectureTemplatePicker. Faire défiler le formulaire avant assertion de présence et d'accessibilité, vérifier les sélections paysage/4 et conserver assertion OFF, création, menu et captures. Diagnostic si inaccessible. Groupe compagnon : job 147056087348, huit tests verts puis annulation ; marge 45 min au lieu de 30, autres groupes inchangés. Nouvelle validation exacte requise.


- 08/12/2026 — RG-117 : `testRG117CompositeObservationOnlyChangesAtTransitions` (entrée/sortie en composition, notification de l'aperçu, stabilité de la présentation pendant ajout/validation de marqueur). RG-118 : `testRG118RasterReuseAtEffectiveResolutionCap`, `testRG118RasterRegeneratedForRealScaleAndInkChanges` (identité du bitmap au plafond, invalidation sur résolution réelle et effacement, page vierge). Exécuter suite encre-rendu intégrale et vérifier physiquement fluidité, énergie, zoom, gomme, marqueur et exports. Aucun test existant retiré ; aucun gain physique présumé.


- 08/12/2026 — RG-119 : `testRG119PaperChangePreservesOtherPagesAndFutureDefault` (quatre pages, papier implicite, conversion troisième seule, préférence future et UUID absent). RG-120 : `testRG120KeyboardPageRestoresPreviousTool` (tous les outils, plusieurs pages clavier). RG-121 : `testRG121ReorderThirdPageWhileFourthIsActive` et `testRG121ReorderPageWithLastPageActive` (UUID, ordre, page active, interaction réelle du volet sur simulateur). RG-122 : `testRG122ViewportUsesFixedToolbarBottomAtZoom` et QualityChecks (centre corrigé et zoom). RG-123 : `testRG123SuccessivePartialErasureOfSameFountainStroke` (trois découpes, raster renouvelé, sérialisation, pixels conservés, répétition sans effet). Tests clavier existants : ne pas désactiver la barre si Texte est déjà sélectionné. Sur iPad : reproduire les cinq scénarios exacts, reouvrir le carnet, annuler/rétablir, réordonner plusieurs pages, vérifier portrait/paysage et zoom avec barre flottante ouverte/fermée. Aucune validation physique ni compilation revendiquée avant résultat.


- 08/12/2026 — #85 / COURS-36–37 : `testDirectCaptureOutboxPersistsOrderAndDestination`, `testDirectCaptureReceiptSurvivesReopeningAndRejectsChangedContent`, `testDirectCaptureAuthenticatedSessionFreshKeysAndReplayRejection`, `testDirectCaptureTargetAndPayloadValidation` (file, ACK, séparation des destinations, identité, chiffrement et anti-rejeu). testLectureNotebookAtCreation couvre l'entrée caméra directe et conserve le parcours local. Les tests UI d'exemple n'activent pas la découverte réseau réelle (évite l'autorisation iOS sur simulateur) ; tests physiques COURS-36/37 obligatoires sur deux appareils Sideloadly, mode local indépendant et sans réseau commun. Correction de compilation RG-123 : le test pixel est rattaché à PageCompositionTests, où le helper pixel est défini ; mêmes assertions.

- 08/12/2026 — #85 : correction du conflit de nom local `direct` dans `testLectureNotebookAtCreation` (build-tests 147190759702). Identifiant AX et assertions inchangés.

- RG-124 — [deux appareils réels] verrouiller iPhone seul, iPad seul, les deux dans les deux ordres ; attendre au-delà de 120 s et changer d'application. Au retour, même carnet et jumelage, compteur conservé, zéro doublon/perte ; réessai explicite sans verrouiller l'autre appareil. Vérifier ACK durable et absence de redirection vers un autre carnet. RG-123 reste ouvert : tester sans sérialisation entre les gestes et sur Apple Pencil réel.

- RG-125 — iPhone/iPad clair/sombre et orientation : Auto/Quand je veux lisibles, confirmation opaque, menu appareils et Reconnecter, validation haute, déclencheur centré ou à droite, Sélection uniquement en cours. COURS-33 : le raccourci accueil et icône ouvre directement la liste des appareils, sans proposer de carnet local ; la capture locale reste dans le carnet. Le test UI testLectureNotebookAtCreation vérifie cette nouvelle entrée et les réglages existants du carnet ; vérifications physiques nécessaires.

- RG-126 — testRG126ConsecutivePartialErasureInLiveModel : quatre gestes sans rechargement intermédiaire (modèle, révision, source/raster, pixels retirés et conservés), réouverture finale. Garder RG-123 avec sérialisation et tests antérieurs. Sur iPad : même trait plume long, gommer première partie puis fragments, lever le Pencil à chaque fois, ne pas reprendre le stylo ; vérifier affichage immédiat, undo/redo et fermeture/réouverture. Cause physique non démontrée.

- RG-127 — création et carnet partagent les mêmes choix de rôle, cadre/aperçu et IA ; à la création sélectionner notes et vérifier réception sans deuxième page ; caméra seule ouvre le jumelage et ne crée pas de carnet ; accueil et action rapide utilisent cette même caméra déportée ; action contextuelle locale reste disponible. COURS-32/33/36 adaptés au nouveau parcours ; les identifiants AX historiques des réglages sont conservés.

- RG-128 — testReconnectRequiresSameAuthenticatedPeer ; test physique supplémentaire : iPhone se reconnecte alors que le canal précédent sur iPad est encore ouvert, réception en cours, second appareil non autorisé, refus et retry, liste hors ligne, changement de destination pendant capture/file ; aucun ACK anticipé ni photo redirigée. Vérifier également l'ancienne session reste utilisable si négociation candidate échoue.

- RG-128 complément : verrouiller pendant déclenchement Auto avant livraison du fichier, rouvrir en visant la même diapo, vérifier nouvelle tentative sans doublon si la photo avait déjà été remise ; vérifier aussi la caméra simple après retour actif. COURS-32/33 : testLectureNotebookAtCreation vérifie que le rôle caméra seul ouvre le jumelage et ne crée aucun carnet.

- 08/12/2026 — RG-128, correction compilation : testReconnectRequiresSameAuthenticatedPeer couvre également le champ de jumelage facultatif absent (nil => refus). IPA et XCTest de b17e450 ont échoué avant exécution sur le type Bool? ; relancer l'intégralité sur la nouvelle tête, sans désactiver de contrôle.


- M01 : compiler IPA et XCTest avec toolchain stable sélectionnée, vérifier version Swift/XcodeGen et .NET, conserver suites et barrière de livraison. Tester Windows/Catalyst et compatibilité iOS 17 ; vérifier diagnostics Swift 6 et ne pas désactiver les erreurs. Aucun résultat présumé.


## M02 — Candidat de rendu incrémental Metal 4 (08/12/2026)
- La toolchain M01 a effectivement sélectionné Xcode 27.2, Apple Swift 6.4.2, XcodeGen 2.49.0 (job 147252292146). PC 47999897124 vert ; CI modulaire 47999897163 verte ; IPA et build XCTest rouges sur diagnostics de concurrence existants. Restaurer les métadonnées xctestrun dans le workflow de migration (correction incluse) ; ne pas masquer les erreurs. Aucune publication.
- Sidenotes/Rendering sépare planification pure (TileRenderPlan), shader précompilé (MarkerFactor), backend Metal 4 (ressources et soumission par lots) et propriétaire de cache Metal4TileRenderer. Le facteur Multiply, ou complément de Screen, est multiplié dans des textures rgba16Float, pas de réencodage de carnet, géométrie canonique inchangée. Un append utilise seulement la base de version exacte et le delta ; une suppression ou éviction exige la reconstruction canonique. Les résultats anciens sont rejetés ; pas de texture affichable si sale, hors écran ou suspendue. La source actuelle réutilise la géométrie des marques strictement ajoutées ; repli complet sur modification.
- Le moteur GPU est un **candidat hors écran**, testé via API et non branché au rendu visible : il manque la génération des facteurs de couverture depuis Paint, l'aperçu transitoire et la présentation sans readback, l'intégration de la visibilité/phase/mémoire dans le canvas, la parité visuelle (notamment gamma et arrondis), le repli en production et mesures iPad. Ne pas activer avant validation. Pas de nouvelle boucle de rendu. Limites initiales choisies pour expérimentation : tuiles de 256 px, 32 Mio cache, 4 tuiles par lot (max 8) ; réglables par API, à profiler, comptabilité des textures possédées et du lot, pas de garantie de RAM totale. Metal 4 disponible iOS 26+ et capacité GPU ; natif iOS 17 maintenu. Aucun gain énergétique mesuré.
- Tests M02 : géométrie régionale, in-flight, versions, arrière-plan et visibilité ; test Metal 4 produit + cache, et préparation incrémentale. Workflow isolé compile Swift 6 et MSL / API indépendamment des erreurs globales de migration. La disponibilité du GPU réel n'est pas présumée. Tests physiques RG-91/92/126, masques, thème, exports, zoom, auto-recouvrement indispensables.


## M03.1 — Correction Swift 6 (08/12/2026, candidat)
- Base e72c5f1dfcfa7d67ba3609e920f4ba829a0d85e5. Diagnostics exacts : IPA 147256163880, build XCTest 147256231234, contrôle isolé 147256163987. CI modulaire 48001111687 verte ; compilation IPA/XCTest et contrôle rendu rouges. L'utilisateur demande de corriger Swift 6 avant la migration/intégration.
- Valeurs par défaut PreferenceKey constantes ; cache miniature sur MainActor avec décodage toujours hors acteur ; cache de mesures OSAllocatedUnfairLock à état Sendable (même politique d'éviction) ; cache PDF d'affichage isolé, lecture d'export indépendante. Export PDF/PNG/Goodnotes : une fonction @concurrent nonisolated avec résultat sending, pas de conformance Sendable forcée, vérifications strictes Goodnotes conservées, annulation entre pages. L'adaptateur UIEditMenuInteractionDelegate conserve l'isolation MainActor via @preconcurrency limitée à cette frontière Objective-C (contrôle dynamique d'isolation, SDK non annoté) ; aucune désactivation globale de la concurrence.
- Vérification attendue : campagne complète IPA/XCTest, contrôle isolé et CI modulaire sur la nouvelle tête ; autres diagnostics Swift 6 possibles une fois les erreurs de niveau module résolues. Vérifier miniatures, cache de mise en page, menus UIKit, export avec pages PDF et médias absents, annulation et conservation des documents. Correctifs Metal de compilation à suivre dans le lot dédié. Aucun essai physique, gain énergétique ou migration achevée présumés. Main et releases inchangés.
Sources : https://www.swift.org/migration/documentation/swift-6-concurrency-migration-guide/commonproblems/ ; https://developer.apple.com/videos/play/wwdc2024/10169/.


## M03.2 — Débloquer la compilation Swift 6 / Metal (08/12/2026, candidat)
- M03.1 fb44bae69796abdf32b361fb107a93e899265def : défauts PreferenceKey immuables, cache miniature et PDF UI MainActor, verrou typé du cache de mesures, export indépendant @concurrent avec résultat sending, adaptateur UIKit @preconcurrency limité à UIEditMenuInteractionDelegate. Aucun passage à Swift 5 ni @unchecked Sendable ajouté. Vérification à poursuivre. La lecture PDF par défaut de LibraryPaths.content est indépendante ; l'éditeur conserve son cache via injection.
- M03.2 : import explicite CoreGraphics pour les contrôles régionaux ; libellé dispatchThreads(threadsPerGrid:threadsPerThreadgroup:) réel du SDK ; Metal 4 conditionné à la compilation hors simulateur. Le test GPU garde ses assertions sur appareil ; sur simulateur seule l'absence de travail au repos est testée et la limitation est journalisée. Le backend reste hors écran ; le workflow de rendu typecheck toujours la cible arm64 iOS.
- Deux nouveaux XCTest : PDF indépendant transféré vers MainActor, géométrie et octets inchangés, cache d'affichage, lecture manquante ; 32 mesures de légende concurrentes, égalité des résultats. Campagne IPA, XCTest, CI modulaire et contrôles Metal à vérifier sur nouvelle tête. Aucune fusion/publication, aucune mesure physique. Ne pas supprimer les assertions GPU pour rendre le simulateur vert. Référence : https://developer.apple.com/forums/thread/802172.


## M03.3 — Caméra et galerie sous Swift 6 (08/12/2026, candidat)
- Base 892e043393390b962313cad8a78d406b85694853 : CI modulaire 48060444237 et contrôle isolé 48060444287 verts (tests de régions/générations et compilation shader + typecheck Metal 4). IPA 147457255335 et XCTest 147456984917 échouent sur CameraService et GalleryObserver (transfert de self, callback KVO). Les anciens diagnostics de caches/export ne figurent plus dans ces journaux ; cela ne prouve pas encore une compilation intégrale.
- Séparer CameraService @MainActor (état, rotation, suivi, résultat, haptique) du propriétaire matériel CameraCapturePipeline (sessionQueue pour session/device/outputs, videoQueue pour Vision et cadence, OSAllocatedUnfairLock pour les seules valeurs d'analyse). Les callbacks UI transmettent UUID, données, quad Sendable et génération/epoch. Photo : UUID logique associé à uniqueID AVFoundation, rejet des retours tardifs après stop ; signature anti-doublon validée seulement sur remise de données. Configuration caméra/qualité, seuils et cadence 4/8/15 analyses/s conservés. Référence session immuable partagée uniquement pour le preview AVFoundation ; config et start/stop jamais sur MainActor. La conformité @unchecked Sendable est une exception locale documentée et auditable pour ce propriétaire Objective-C, pas un contournement global ; vérifier les invariants de file sur appareil. Aucun changement de format ni réseau.
- GalleryObserver isolé UI et callback nonisolated, Quad Sendable vérifié, import Combine explicite et helper UIKit MainActor. Test de cycle de vie, pause/reprise et remise photo à ajouter/exécuter ; validation physique caméra et reconnexion #85/RG-124–128 indispensable. Zoom affiché borné à la dernière plage connue, clamp matériel conservé. Aucune fusion ni publication. Autres diagnostics possibles.

- M03.3 complément : invalidation des observations de rotation lors d'un changement de couche, mise à zéro de la disponibilité caméra au stop, évitement des démarrages obsolètes en file, callbacks d'analyse ordonnés et filtrés avant livraison. Deux XCTest sans démarrage matériel : idempotence pause/epoch/génération et échec de capture avec UUID d'origine. Ces tests ne remplacent pas la capture et la rotation réelles. CI à vérifier.


## M04.1 — Surfaces partagées et index de composition (08/12/2026, candidat)
- Demande : implémentation Metal complète, maintenable, économie d'énergie et fluidité. Branche migration seulement. Base f5dc56e : CI modulaire verte, IPA/XCTest rouges sur référence circulaire CameraService.pipeline ; type explicite ajouté. Contrôle Metal précédent 48060444287 vert.
- Extension du backend Metal 4 existant, pas de deuxième cache GPU : Resource retient éventuellement MarkerSharedSurface, budget global 64 Mio par leases (durée de vie des images comprise), cache par page existant 32 Mio, alignement linéaire selon le GPU, buffers partagés sur GPU à mémoire unifiée. Surfaces immuables après publication ; CGDataProvider retient l'allocation ; pas de getBytes ni readback bloquant sur ce chemin. SwiftUI peut convertir/copier en interne ; les textures linéaires peuvent réduire des optimisations GPU. Repli natif si format/allocation indisponible. Multiply et Screen directs, deux pipelines réutilisables, résidence du buffer sous-jacent et ressources conservées jusqu'au reçu. Aucun gain mesuré.
- Index de tuiles par couverture et ordre de trait (marge AA 2 px), append incrémental, révision de marque indépendante de plume et aperçu, indicateurs événementiels de visibilité/interaction. Canvas accepte des facteurs validés mais garde le chemin natif si absents. Tests purs d'index ajoutés ; tests physiques de parité nécessaires. La prochaine intégration branche l'ordonnanceur de page ; aucun backend visible activé par ce seul commit.
- Sources Apple : https://developer.apple.com/documentation/metal/mtlbuffer/maketexture(descriptor:offset:bytesperrow:) ; https://developer.apple.com/documentation/metal/mtl4computecommandencoder/setargumenttable(_:) ; https://developer.apple.com/documentation/metal/mtlstoragemode/shared.


## M04.2 — Intégration de la composition Metal à l'éditeur (08/12/2026, candidat)
- MarkerMetalPageCache : requête immuable de scène/révision, une tâche événementielle par page, une commande GPU globale en vol, publication atomique seulement après validation de toutes les tuiles. Append : index du suffixe, facteur delta puis Multiply/Screen GPU avec base exacte ; gomme/undo : comparaison exacte des couvertures et ordre par tuile, reconstruction des tuiles modifiées, disparition des anciennes. Les traits et masques originaux restent canoniques. Un facteur complet initial ou non additif est rasterisé localement par CoreGraphics ; Metal compose les ajouts validés, l'aperçu reste natif. Aucun moteur de plume/PDF/texte réécrit.
- La vue de l'éditeur utilise le snapshot validé dans le Canvas d'origine, avec les mêmes plans, masque de gomme et fusion finale. Aucun readback explicite ni drawable continu ; surface mémoire partagée immuable. Toute révision absente, indisponibilité, erreur, budget, couleur non représentable, annulation ou scène partielle garde le rendu natif. Événements : page réellement visible (pas le préchargement +400pt), marque validée, échelle consolidée, thème, phase, pression mémoire, thermique. Préparation suspendue pendant le geste ; repli immédiat sur arrière-plan/pression mémoire/température sérieuse. Aucune relance périodique ni baisse volontaire de qualité.
- Choix réversible : option « Moteur Metal 4 (expérimental) » Réglages > Pages, désactivée par défaut jusqu'à parité/mesure physique ; uniquement appareil compatible à mémoire unifiée. Pas de modification des documents. Candidat 256px/32 Mio par cache/64 Mio de surfaces globales/24 Mio de couverture avant allocation/2 tuiles par lot ; profils à mesurer, pas de garantie sur la mémoire interne SwiftUI ou l'énergie. Toute erreur garde le chemin de référence. Les tests GPU Screen et durée de vie du buffer sont ajoutés (appareil requis), CI complète à confirmer.
- Limites : intégration visible des surlignages seulement ; préparation CoreGraphics et Canvas de présentation restent, pas de remplacement intégral de PencilKit/SwiftUI/PDFKit. L'efficience réelle et la parité colorimétrique (dont antialias et jointures de tuiles) doivent être vérifiées. Aucune activation par défaut/fusion/publication.

- M04.3 : la préférence désactivée utilise directement l'ancien Canvas (aucune création d'ordonnanceur/observateurs Metal), notifications mémoire/thermique remises sur main, libération de la présentation ancienne avant nouvelle allocation. Budget global extrait en composant vérifiable sur simulateur. Tests supplémentaires : révision indépendante de l'aperçu, pause du geste, index append, réutilisation de la tuile non modifiée, reconstruction après effacement et repli. Tests physiques déclarés sur tous les SDK pour conserver la partition XCTest ; vérifications simulateur explicitement limitées aux politiques. CI de 45a09d0 : 48067512078 contrôle isolé et 48067512087 modulaire verts, IPA/UI en file au relevé ; nouveau SHA à vérifier. Aucune mesure énergétique ou parité visuelle acquise.


## M05.1 — Socle global du compositor (08/12/2026, candidat)
- Demande explicite : moteur d'encre, masquage, compositor unifié, présentation Metal directe, gestionnaire central GPU et ordonnanceur énergétique global ; conserver une option expérimentale normal/Metal. Branche de migration uniquement.
- Base 4bea931 : IPA 48068114231, contrôle isolé 48068114330, CI modulaire 48068114358 verts ; XCTest 48068114268 rouge sur keypath XCUIElement.identifier isolée MainActor (corrigée par closure). Pas de validation physique.
- RenderEnergyQueue et RenderEnergyScheduler : admission unique FIFO à priorité interactive, annulation des demandes en attente, permis détenu jusqu'au reçu GPU. Le compute Metal 4 l'utilise ; le compositor direct partagera le même ordonnanceur. Aucun timer/polling. Les snapshots de marques exposent désormais les textures et rectangles directement ; conversion UIImage réservée au chemin de référence/tests. Nouveau shader quad sans buffer. Pas encore de présentation directe branchée dans ce lot.
- Sources Apple : https://developer.apple.com/documentation/metal/drawing-a-triangle-with-metal-4 ; https://developer.apple.com/documentation/metal/mtl4commandqueue ; https://developer.apple.com/documentation/metal/mtl4rendercommandencoder.


## M05.2 — Ressources d'encre/masque et présentation directe (08/12/2026, candidat)
- MetalAnnotationResources centralise l'import des rasters PencilKit (BGRA prémultiplié), réutilisation par identité exacte, textures linéaires mémoire unifiée, masque local à la couverture du CGPath, leases partagées avec les facteurs. Budget supplémentaire estimé de 64 Mio pour deux drawables par surface, plafond 4096/8M pixels, aucune réduction de qualité forcée ; fallback si budget/capacité. Cette réservation ne mesure pas les allocations internes du pilote/CA.
- MetalAnnotationCompositor : pipeline source-over prémultiplié et destination-out, quad sans buffers de sommets, même ordonnanceur global que compute, une passe par plan, drawable demandé uniquement à la demande, rendu direct CAMetalLayer via MTL4CommandQueue wait/commit/signal/present et reçu asynchrone. Les plans sont conservés séparés pour respecter les images au premier plan et Multiply/Screen final de SwiftUI. Typecheck isolé étendu. Aucun usage de GPU continu ; nextDrawable peut toutefois attendre le pilote, à mesurer.
- Ce lot n'active pas encore la vue. La géométrie d'encre reste PencilKit et celle du masque CoreGraphics ; le GPU compose et applique la couverture, pas de réécriture du format/pression/tilt. La présentation exacte doit être validée sur matériel compatible.


## M05.3 — Annotation Metal directe dans l'éditeur (08/12/2026, candidat)
- MetalPlaneRequest/MetalPlanePresentation/MetalPlaneUIView : identités exactes raster/texture/masque + taille/échelle, une demande coalescée par plan, publication uniquement après reçu GPU et callback drawable présenté de la révision exacte. CAMetalLayer sans boucle continue, deux drawables, relâchement sur disparition/pression mémoire/suspension, repli natif sans attente de résultat. Préparation et texture du trait déjà validé réutilisées par identité ; aperçu plume peut passer par ce chemin mais garde le rendu PencilKit de référence immédiatement visible si Metal n'a pas terminé. Les surligneurs actifs restent natifs ; seuls facteurs validés sont présentés directement. Masque GPU destination-out sur les plans encre/facteur, couverture CGPath préparée par CoreGraphics. Même ordre des plans et fusion finale, aucun changement de document.
- Option explicite Réglages > Pages > Moteur graphique : Normal / Metal 4 (expérimental), désactivée par défaut. Le mode est fixé par PageCell ; fermer/réouvrir le carnet applique le choix sans risquer un handoff de toile vide pendant un geste. Appareil iOS26+/Metal4 compatible ; source de composition forcée uniquement dans ce mode pour que même les pages plume seule puissent passer dans l'overlay Metal. En cas d'échec, repli sur la composition native de référence. Le PDF reste dans les plans natifs et peut être plus coûteux dans ce mode ; mesurer.
- Limites : géométrie/raster PencilKit conservés (pas de tessellation de plume GPU), raster de masque CoreGraphics, facteur initial CPU, surligneur actif natif, blend final SwiftUI pour préserver les objets du premier plan. Le direct présente chaque plan dans son propre drawable, pas un rendu intégral de toute la page ; nouvelle présentation à confirmer sur iPad (dont visibilité du calque transparent, couleur/alpha, nextDrawable). Ce candidat ne prouve aucun gain énergétique. Les surfaces trop grandes reviennent au natif plutôt que de baisser la résolution. La compilation et les régressions restent obligatoires avant intégration.

- M05.4 : reçus GPU/drawable séparés dans RenderPresentationGate testable, publication synchronisée avec la mise à jour du repli SwiftUI, détachement du calque invalide la présentation, durée du lease jusqu'à la fin même sur erreur. Tests : reçu obsolète, dernier trait effacé en mode expérimental, identité texture et couverture du masque (appareil). Le simulateur vérifie les politiques et le repli, pas une exécution Metal 4. Campagnes du dernier SHA à confirmer ; aucun benchmark ni test physique effectué.


## M06.1 — Energy First, raster régional de plume (08/12/2026, candidat)
- Demande utilisateur : corriger les huit défauts de la revue #61 (7519929789), conserver Normal/Metal expérimental. Base f1f0de8 : UI build rouge sur isolation XCTest ; IPA/contrôle de rendu en file au relevé. Aucun merge.
- InkRegionIndex repère fixe signé, tuiles 512px, limite 40 tuiles (10,485,760 pixels), marge conservatrice 4pt. RegionalInkRasterCache : append vérifié exactement, index du suffixe ; non additif compare les séquences ordonnées exactes par tuile. Seules tuiles modifiées rasterisées via PencilKit, disparition des tuiles vides, réutilisation UIImage/texture par identité. Repli bitmap historique si scène dépasse la limite/format non supporté ; aucun changement de PKDrawing, géométrie, historique ou format. Normal reste inchangé. Le calcul du préfixe et les mutations non additives parcourent encore des traits ; les tuiles sont générées sur MainActor, coût initial à mesurer, parité AA/jointures et qualité à tester. Pas de promesse de gain.
- Pendant geste plume/surligneur/gomme, rendu interactif natif prioritaire ; aucune soumission directe plume en parallèle. Le plan de présentation GPU reste entier dans ce lot (M06.2 à traiter). Tests purs couverture/limite/append atomique et XCTest réutilisation d'images après ajout/effacement, dernier trait. Aucun test exécuté sur iPad réel.


## M06.2a — Acquisition et annulation Energy First (08/12/2026, candidat)
- nextDrawable transféré vers une file série dédiée (pont Sendable contrôlé, référence immuable, aucune mutation de couche hors UI), revalidation après acquisition et avant encodage ; le permis GPU est encore détenu pendant l'attente, mais pas MainActor. Annulation effective des tâches obsolètes en attente ; les commandes déjà soumises doivent finir et conserver leurs ressources. Redémarrage seulement si demande en attente. Fallback non construit lorsqu'un drawable exact est présenté. Retient les UIImage correspondant aux identités pour éviter réemploi d'adresse. Tests de reçus existants conservés, typecheck isolé étendu ; essais physiques nécessaires. Source : https://developer.apple.com/documentation/metal/creating-a-custom-metal-view ; https://developer.apple.com/library/archive/documentation/3DDrawing/Conceptual/MTLBestPracticesGuide/Drawables.html . Pas de merge/publication ni gain mesuré.


## M06.2b — Présentation régionale stable (08/12/2026, candidat)
- Calques par tuile (512px encre, 256px facteur), coordonnées locales et viewport réel : la clé d'une tuile intacte reste identique après append ; le GPU efface/redessine le drawable de la région, pas la page entière. Les tuiles non visibles ne demandent pas de drawable. Le nombre de calques CA, le coût des drawables, les coutures et l'AA restent à profiler. Préserve l'aperçu natif et la gomme native pendant le geste ; les tuiles stables d'encre restent visibles sous le masque, les facteurs anciens restent masqués et ne redeviennent visibles qu'à révision exacte. Pas de nouveau travail sur un geste. Le masque GPU de M05 reste disponible mais n'est plus utilisé dans le chemin interactif par choix Energy First, à comparer. Repli bitmap normal si index trop grand. Pas de mesure physique ni fusion.


## M06.3 — Pool de buffers et plafonds adaptatifs (08/12/2026, candidat)
- MetalBufferPool réutilise les allocations MTLBuffer partagées de même device/taille, pour facteurs/encre/masque. Un buffer n'entre dans le pool qu'à la disparition du dernier propriétaire (surface, image via provider, ressource en vol). Plafond libre initial 8 Mio/16 entrées, éviction en cas de refus d'allocation. Les buffers libres restent comptés dans le même budget global ; budgets privés de test non poolés. Le verrou protège uniquement la liste libre, sans allocation GPU sous verrou. Pas de purge périodique ni réécriture d'une surface publiée. Conformité unchecked localisée au pool verrouillé, invariants à tester physiquement.
- MarkerSurfaceBudget dynamique : réduction de plafond sans invalider les leases vivantes, refus des nouveaux travaux tant que dépassement ; RenderEnergyProfile plafonds distincts surfaces/drawables, selon mémoire physique, mode économie, thermique, pression, activité ; valeurs 24/40/64 Mio, 0 en arrière-plan/thermique sérieux, pool libre 0/2/8 Mio et lots 1/2. Paramètres initiaux, pas une mesure mémoire totale. Raccordement aux événements système dans lot suivant. Tests purs de réduction de budget/profil ajoutés ; tests physiques de pool nécessaires. Aucune fusion/publication.


## M06.4 — Admission énergétique globale avant préparation (08/12/2026, candidat)
- RenderEnergyEnvironment centralise les notifications thermiques, économie d'énergie, activité et mémoire. Applique les plafonds surface/drawable, taille du pool et lots ; aucun polling. Pression : purge pool, suspension des caches par epoch ; fond/thermique sérieux : plafonds nuls, repli. Maintenance bloquée durant gestes des pages expérimentales (tokens d'interaction et retrait onDisappear), reprise sur événement ; une commande déjà engagée termine. Admission du lot avant rasterisations/allocations, puis permis unique partagé compute/présentation, revalidation et annulation avant encodage. Préparation UI encore MainActor par compatibilité PencilKit/CoreGraphics ; acquisition drawable hors main mais permis occupé durant attente. Le batch varie 1/2, aucune baisse volontaire de qualité. Test pur priorité/reprise sans horloge ; résultats CI et appareil non encore confirmés.

- M06.5 : vérification du permis après acquisition et avant encodage, contact Pencil enregistré immédiatement dans la source (nettoyage visibilité/disparition), profil réduit révoque les caches quand les leases dépassent le nouveau plafond, repli Canvas local si CGImage d'une tuile refusé. Cache d'encre lazy en mode normal. Tests XCTest de réutilisation du buffer sans alias vivant, admission après changement thermique/contact ; simulateur vérifie budget/politique seulement. Correction des diagnostics Swift 6 XCTest (attentes statiques, snapshot dans méthode MainActor, captures conservées). Vérification CI nécessaire. Ne pas considérer les huit axes validés sur matériel, ni les budgets comme une mesure de RAM totale.

- M06.6 : la partition Linux XCTest 48084408827 a détecté que le test RG-13 annoté @MainActor sur la même ligne n'était plus reconnu par le collecteur. Annotation sur une ligne séparée, corps et assertions intacts. Nouveau SHA à vérifier. Les contrôles isolés 48082633419 et 48082878682 étaient verts sur M06.2a/b, IPA 48081790590 verte sur M06.1 ; cela ne valide pas les derniers lots. Aucun test physique ni gain mesuré.

- 08/12/2026 — RG-129 : testRG129CameraPreviewIdentitySurvivesRotation (XCTest) : session inactive, véritable CameraPreview hébergé dans SwiftUI, trois allers-retours portrait/paysage, mêmes UIView, layer et session, largeur de l'aperçu ajustée. Essai physique décrit dans REGRESSION_CHECKLIST.md, requis pour confirmer la disparition du gel. Aucune assertion préexistante modifiée.

- 08/12/2026 — M07 : testM07DrawableWaitDoesNotHoldGlobalGPUAdmission (XCTest) et RenderingChecks vérifient les deux admissions indépendantes, une présentation en cours, la reprise compute et la revalidation avant soumission (Pencil/thermique). testM07RegionalInkSeamMatchesFullRaster compare deux bandes de 8 px de part et d'autre d'une jointure de 512 px à un raster PencilKit monolithique (plume horizontale/diagonale, tolérance initiale 8/255 par canal, vérifier résultat sans assouplissement opportuniste). Ce test ne mesure pas la composition finale GPU sur matériel. Protocole A/B : docs/PERFORMANCE_METAL.md.

- 08/12/2026 — RG-130 : `testRG130EraseRemainingFragmentsInBothRenderers` : découpe sur la frontière 256 pt des tuiles, suppression successive des fragments jusqu'à dessin vide, pixels des rasters de présentation normal et régional, contact objet sur fragment / absence de contact dans le trou, révisions et réouverture, restauration d'état et raster commun. RG-92 vérifie que le composite à masque explicite reste actif tant que la page contient une encre découpée, puis revient au natif sans masque. Tous les tests antérieurs de largeur, couleur, alpha, fusion iCloud et undo restent nécessaires. Validation physique : plume, bille, pinceau et surligneur, plusieurs tailles, appuis et passages courts ou longs, fragments fins/diagonaux, zoom, rotation, page PDF, changement d'outil, sauvegarde/réouverture et undo/redo ; comparer Normal/Metal et mesurer les coûts sur page dense. Pas de validation matérielle présumée.

- M08 (08/12) : testM08SharedStrokePreparationAndActualRasterBudget, testM08HeadroomAndLayerBudget et RenderingChecks : préparation unique entre tuiles, octets CGImage et durée de vie, seuils et quota calques. RG-130/M07 inchangés. Tester repli natif sans trou, mémoire, pression, jointures et gestes sur iPad. Compilation exacte à effectuer.

- M08.2 (08/12) : les tests Metal M02/M04/M05 et M06/M07 restent inchangés ; budget CPU M08 isolé du profil système. Vérifier annulation entre encodage et soumission, refus thermique/Pencil, aucun réemploi du command buffer ou allocator avant feedback, parité visuelle sur appareil. Compilation arm64 Swift 6 et XCTest requis.

- M08.3 : testM08MaskedPreparationRetainsExactFragmentBounds vérifie le masque et les empreintes exactes, préparation partagée entre deux tuiles. Tester retour de visibilité, arrière-plan et réouverture : aucun calque remonté ne doit se déclarer prêt sur la foi d'un ancien reçu. Aucun test historique retiré.

- M09 : RG-123/RG-126 conservent leurs gestes, probes, seuils et vérification de réouverture ; remplacer uniquement le raster natif brut par MaskedInkRaster (contrat RG-130). M02/M04/M06 inchangés. Nouveau test M09 : comparaison des mêmes traits reconstruits, refus de modification transform/couleur/graine/masque. CI exacte requise.

- M10 : RG-13/CLA-05 exigent explicitement le focus natif du champ après un toucher réel (pas d'injection). COURS-35/RG-86 : Terminé ferme le clavier du titre, hit-point natif XCTest après stabilisation, sélection obligatoire. Collage : observer simultanément confirmation et éventuelle permission, conserver intégralement la recherche après réouverture. Captures diagnostiques si échec. Aucun test retiré.

- M10.1 : compilation du test de collage sous Swift 6 strict ; créer un NSPredicate indépendant pour chacune des deux requêtes AX, mêmes libellés, mêmes assertions et même recherche de persistance. Aucun test désactivé. Rejouer la campagne intégrale.

- M10.2 : OBJ-11 exige un presse-papiers externe de type texte avant le geste, accepte le libellé système Coller/Paste selon localisation, conserve confirmation et recherche après réouverture ; capture et hiérarchie en cas d'échec. Vérifier également collage image/sélection interne, menu fermé/rouvert sur autre page, texte natif, annulation et refus de permission sur iPad réel.

- RG-131 : PDFZoomTests conserve les pixels et géométries à quatre zooms. Nouveau test callback draw(_:in:) sur deux workers, mêmes octets, contextes locaux, générations de tailles différentes et assertions couleur. Test CLA-01/RG-05 utilise le même contrôle de focus réel que RG-13, assertions de style et de contenu inchangées. Rejouer création/couvertures/PDF et mode cours. OBJ-11 reste en échec M10.2 ; ne pas publier avant validation intégrale.

### Validation du candidat de migration — 08/12/2026
- SHA 319572d29fdef75fcc28434e37e2a035c3ade9f3, workflow XCTest 48147445336, nouvelle tentative intégralement verte : encre-rendu 147786697122 (120/120, dont RG-131 hors MainActor), clavier-collage 147786697073 (5/5, OBJ-11 compris), compagnon-couvertures 147786697142 (8/8), navigation-outils 147786697157 (10/10), validation globale 147806418119 verte. Total 143/143, zéro échec. IPA/intégrité 48147445342 et modulaire 48147445373 verts. Contrôles Metal isolés M09 48117974096 verts ; fichiers Rendering inchangés depuis ce SHA.
- Intégration par avance rapide avec un seul commit administratif de clôture : aucun changement de code applicatif ou de test. Contrôles Swift/Metal conservés sur main. Nouvelle campagne complète exigée pour le SHA final de main par la barrière officielle avant publication. Contrôles physiques et mesures énergétiques encore à effectuer.

- RG-132 : importer une photo de galerie, toucher/désélectionner à plusieurs zooms en Normal/Metal : centre, taille, page et viewport inchangés, pas de translation animée. Déplacement/rotation volontaires et collage/duplication restent fonctionnels.
- RG-134 : déplacer le trombone à gauche/droite et près des bords ; aucun ressort au lâcher, position persistée cohérente après rotation/réouverture ; figures et bulles intactes. Vérification visuelle sur appareil requise.

- RG-133 : `testRG133CameraLensStopsMatchAvailableHardware` (0,5/1/3, mono-objectif, plage contrainte, limites et valeur non finie). Sur matériel : photo simple/multiple/sélection, cours et caméra déportée, pincement répété/annulé, sélection des objectifs, rotation/verrouillage RG-129, capture au zoom choisi. Progression conforme à la stabilité, pas de capture pendant zoom, pas de cercle pour diapo déjà prise ou pause. File durable et anti-doublon préservés.

- RG-135 : caméra déportée jumelée hors ligne, vérifier « Photographier hors connexion » (identifiant directCapture.openCamera), puis connexion et « Ouvrir la caméra ». Fond lavande foncé Theme.ink et texte/icône blancs, taille et action inchangées ; tester en clair/sombre et avec texte agrandi. Ne pas simuler un jumelage physique ni contourner la file durable. Capture de référence fournie par l'utilisateur ; contrôle visuel iPhone requis.

- 09/12/2026 — RG-136 : testRG136ScrollPreservesRegionalInkImages (XCTest) contrôle identités, clés et modèle canonique lors des changements successifs du viewport puis sortie/retour. Le chemin opaque n'instancie plus de MetalPlanePresentation ; vérifier sur matériel l'absence de nouvelles passes/drawables opaques au scroll et comparer Normal/Metal avec les scénarios RG-130, M06 et M07. Campagne et mesures physiques requises ; aucune assertion précédente retirée.
- Volet IA : critères à implémenter consignés dans REGRESSION_CHECKLIST.md et PRODUCT.md ; maquette proposée, pas de test annoncé comme réussi.

- 09/12/2026 — CI-05 : RG-136 48208143818 tentative 1 : 122/122 encre, clavier vert, navigation 9/10 (testLectureNotebookAtCreation, timeout AX sur newNotebook.create), compagnon 7/8 (testCreateCourseFromNewNotebook, accueil inaccessible). Tentative 2 : navigation 9/10, le test LectureNotebookAtCreation réussit mais testRG121ReorderPageWithLastPageActive expire à la requête AX après sélection 4/4 ; compagnon encore en cours au relevé. IPA/intégrité, contrôles isolés Swift/Metal et modulaire verts pour 71c0299. Les causes exactes restent non démontrées. Partition en six groupes : encre seule, clavier-collage, compagnon-couvertures, creation-carnets, navigation-pages, navigation-outils ; cinq méthodes UI maximum, 4 runners simultanés maximum, une compilation commune. Test Python de partition renforcé, vérification stricte xcresult/log inchangée, collecte locale du journal simulateur à l'échec (diagnostic borné, aucune influence sur le statut). Aucun scénario, assertion, délai de test, runtime ou code applicatif modifié ; campagne exacte obligatoire. Mesurer minutes de runner, temps total et reproductibilité avant de conclure.

- 09/12/2026 — CI-06 : CI-05 48217198695, journal utilisateur testPersistenceAfterRelaunch : échec passSetup ligne 29 après terminate/launch, avant assertion SYN-01 du carnet persistant ; 4/5 groupe clavier. Les lectures AX ont pris plusieurs secondes (home.exists puis home.isHittable) et l'attente de 21 s a expiré. Utiliser une requête combinée des deux boutons exacts et l'attente native wait(for: isHittable) (isHittable implique exists, Apple), budget 60 s au lancement/configuration ; vérifier toujours fermeture de la configuration et accueil réellement touchable. Capture écran sur échec. Aucun changement de scénario, aucune relance automatique, assertion de persistance inchangée. CI exacte requise ; journaux complets de la tentative encore indisponibles au relevé.

- CI-06a : vérifier déclenchement simultané IPA/XCTest/modulaire après modification de tests ou du plan de partition ; aucune livraison sans validations complètes du SHA exact. Conserver les tests de release_gate.py et contrôles d'intégrité ; aucune réutilisation d'IPA d'un SHA précédent.

- CI-06b : échec build-tests 148019163493 sur deux key paths isHittable ; remplacer par waitUntil existant. Vérifier compilation, 145 XCTest effectivement exécutés, accessibilité de l'accueil/setup, fermeture setup et carnet retrouvé après relance. Aucun test ou assertion retiré, aucune publication avant gate exact.

- 09/12/2026 — RG-137 : testLectureModeAndAIPanel vérifie maintenant volet permanent, position du bouton fixe, quatre onglets, carte de diapo et retour Toutes. LectureAINotesTests : compatibilité SlidePhoto/OCR, parsing de la transcription et correction null, ordre des cadres, compilation complète/Unicode et pagination, cible de scroll et retour page entière. QualityChecks : version 6 et garde des anciens clients, format 5 si aucune transcription. Pas de fournisseur IA requis en CI ; test réel de génération, compilation éditable et disposition sur iPad nécessaires. Tous les contrôles antérieurs restent obligatoires.

- RG-137a : compiler IPA et XCTest après suppression de la déclaration dupliquée de hasLectureMode ; conserver toutes les assertions RG-137 et antérieures. Vérifier également l'arrêt du mode cours puis la visite d'anciennes pages à cadres, et la permanence du volet sur les pages clavier compilées pendant un cours actif.

- 09/12/2026 — RG-137b : testLectureModeAndAIPanel conserve le contrôle des quatre onglets, du placement fixe, de l'ouverture initiale et du filtre ; ajoute le toucher dans la marge hors diapo, le retour à Toutes et la fermeture/réouverture par bouton fixe et croix. Les assertions de non-fermeture sont remplacées conformément à la nouvelle demande. Vérifier sur appareil les autres zones de désélection et les outils d'encre/texte ; aucune réduction de la campagne.

- 09/12/2026 — RG-137c : testRG137cOutsideTapTransitionsOneStepAtATime (visible/filtré, visible/toutes, fermé) ; testLectureModeAndAIPanel vérifie deux taps réels successifs dans la marge du scroll identifié, maintien du volet au premier, fermeture au second, réouverture, Toutes, fermeture manuelle. RG-137b : échec de ce test au premier tap (coordonnée écran x=1,2 %) et testCreateExactPortraitLectureNotebook (stabilisation). Le scénario création n'est pas modifié ; aucune assertion retirée ni règle de publication modifiée. Nouvelle validation complète nécessaire.

- 09/12/2026 — CI-07 : testCreateExactPortraitLectureNotebook échoue dans RG-137c sur coverStyle.minimal (job 148317243603), après deux scrolls et latence AX de 21 s. Ajuster uniquement le helper selectCreationOption : défilement à l'intérieur de la colonne centrée de 760 pt et budget 90 s. Conserver stabilité 3 échantillons, 12 scrolls maximum, tap réel et vérification de sélection/persistance. Les 126 tests encre/rendu dont RG-137c sont verts sur b78d8ea ; résultat navigation-outils encore indisponible. Campagne complète du nouveau SHA requise.

- 09/12/2026 — CI-08 : CI-07 valide les quatre créations mais RG137c échoue dans navigation-outils, avec préférence Dessiner avec le doigt héritée de testDrawUndoRedo et stylo actif (capture). Initialisation explicite via le vrai interrupteur à off avant test IA, capture diagnostique si filtre non effacé ; aucun changement des assertions de désélection/fermeture. RG121 : supprimer double attente AX de Page 3, vérifier menu hittable, ajout réel et Page 4 ; mêmes contrôles de réordre et page active. Les deux groupes doivent repasser sur le SHA exact.

- 09/12/2026 — RG-138 : testRG138RisoPrintDoesNotBleedIntoPaper rend le bloc Risographie à l'échelle 1 et vérifie que les marges gauche/droite sont transparentes et que la dernière colonne de points reste visible. testHorizonsCollectionGallery vérifie au moins 12 pt entre aperçu et champ du nom après sélection Boîte, puis conserve les captures. Rejouer PAG-07/09 et ACC-14/15 sur iPad (portrait/paysage, aperçu, couverture ouverte, export PDF). Aucun test précédent supprimé.
- 09/12/2026 — RG-139 : QualityChecks couvre les 48 configurations du mode cours (1–4 cadres, 3 ratios, 2 orientations, grande/compacte), la reproduction 830/842 et le vrai débordement ; testRG139LectureContentMatchesPageGeometry mesure la vue SwiftUI pour les 24 configurations grandes et une page prolongée. Sur iPad : ouvrir le carnet reproduisant quatre cadres 4:3, vérifier pointe/trait avant et après levée, gomme, lasso, zoom et changement 3/4 diapos, 16:9 et 3:4 ; vérifier export et réouverture. Aucune annotation migrée.

- 09/12/2026 — RTI-A1 : testRTI01MetalUsesNativeInkUntilCompositionRequired (encre seule, zoom, marqueur actif/validé, dernier marqueur effacé, maintien et libération de la composition) ; testRTI02StableStrokePointsAreNotRecreated (préfixe, queue provisoire, réinitialisation). M05 couvre désormais la transition natif → composition → handoff natif, RG-136 conserve le test d'identité des rasters dans une composition effectivement nécessaire. RG-91/92/130 restent inchangés. Tester sur iPad réel les deux moteurs, formes, traits longs, plume large, gomme répétée, retour au stylo et export. Aucune parité ni économie physique présumée.
RTI-A1 : assertions complémentaires d'absence et de libération du cache régional, et de priorité d'interaction native. Vérifier l'ouverture d'un carnet d'encre seule sans création de pipelines Metal (trace physique), et le repli en cas d'échec d'initialisation du compositor.

- 11/12/2026 — RTI-02 : erreur de compilation A1 corrigée (label color: de PKInk). Nouveaux contrôles RenderingChecks de planification régionale, ABI float4, point isolé, frontière de tuile, queue immobile/retirée, rejet atomique et coalescence asynchrone sans perte. XCTest testRTI02LiveStrokeSparsePlan, testRTI02FeedCoalescesWhileGPUIsBusy et testRTI02IncrementalGPUCoverageAndTailRemoval (pixels Metal 4 sur appareil uniquement ; simulation limitée au contrat pur). Ce dernier compare incrémental vs reconstruction en un lot, identité de tuile intacte et suppression de l'ancienne queue. Ajouter comparaison pixel à PencilKit par nib et handoff réel avant activation. CI shader et typecheck arm64 incluent LiveStroke.metal/LiveStrokeRenderer.swift. Aucun test antérieur retiré ; aucun gain physique revendiqué.

- 11/12/2026 — RTI-03 : correction du conflit de nom `latest` dans RenderingChecks RTI-02 (run 48670242622). Ajout de testRTI03InkTilePlanExactChanges et testRTI03GPUInkTileAppendMatchesRebuild, contrôles isolés Swift 6 de planification et typecheck du backend arm64. Vérifier réutilisation d'identité, préfixe ordonné, gomme/réordre, changement de scène, éviction et refus de budget sans publication partielle ; pixels BGRA8 source-over et passage d'une couverture R8 stabilisée à la tuile colorisée, texture identique avant transfert, durée de vie après reset. Tests GPU sur iPad compatible uniquement, pas de preuve de parité PencilKit. Rejouer M05/M07/M08, RG-91/130/136/139 et RTI-02, tester annulation entre lots, frontière, pression mémoire, thermique, 10/100/500 pages, scroll sans nouvelle soumission et export. Aucun test historique retiré. Présentation du cache et fournisseur de traits exacts non raccordés à l'éditeur.

- 11/12/2026 — RTI-02 activation utilisateur : testRTI02MetalLivePreviewEligibility (réglage désactivé/source non admissible/outil non pris en charge/ligne/alpha, trois stylos admissibles), testRTI02LiveDrawableCrop et contrôles isolés crop (marge, croissance, absence de resize, retrait queue, rejet index). Vérifier sur iPad compatible le chemin GPenTEngine → MetalLiveStrokePreview → couverture R8 → drawable réellement présenté, transition repli/Metal, conservation de l'ordre des plans, crop et levée native/composée, annulation/pointillés/gribouillage, rotation/zoom/pression/fond ; comparer Normal inchangé et pixels du trait final. Nouvelle compilation IPA et XCTest intégrale ; aucun test historique retiré. La parité du noyau analytique avec PencilKit n'est pas encore démontrée.

- 11/12/2026 — RG-140 : retour iPad RTI-02 (crénelage, courbes et 60 Hz). RenderingChecks et testRG140SmoothLiveStrokeAndCadence vérifient préfixe cubic invariant au découpage, queue, continuité, extrémités, subdivision adaptative, immobile, fréquence Metal/Normal et écran. testRG140CurvedGPUIncrementalPixels compare les pixels R8 du même moteur en lots différents (appareil uniquement) et vérifie couverture partielle. Rejouer RTI-02 et RG-139. Mesure visuelle et énergétique réelle encore nécessaire ; pas de suppression de tests.

- 11/12/2026 — RTI-03/04/05 activation : testRTI03LazySourceOnlyLoadsChangedTiles (Metal 4 physique) vérifie que le fournisseur charge uniquement les sources sales, le suffixe d'un append, la reconstruction après modification et conserve l'identité de tuile intacte. Rejouer RG-91/130/136/139/140 et RTI-02/03, sur appareil comparer pages simples/composées, couche native masquée sur reçu exact, marqueur actif et masques GPU, lasso libre/rectangle, annulation et pression. Pas de parité physique ni de gain mesuré à ce stade.

- 11/12/2026 — RTI-05 : testM05ResourceIdentityAndMaskCoverage conserve ses assertions intérieur/extérieur et vérifie le nouveau format R8. Rejouer les handoffs de gomme et de stylet (RG-91/130/140), le redraw unique de secours et la libération au reçu exact, sur appareil.

- 12/12/2026 — RTI-05 : RenderingChecks/testRTI05PersistentMaskGeometry vérifient fermeture et coordonnées locales, subdivision et refus ; testRTI05PersistentMaskDoesNotEraseUnderlyingStroke vérifie sur appareil le clip par trait avant fusion. Rejouer lasso et RG-130 ; comparaison GPU/CPU lasso et validation physique restent nécessaires. CI précédente bloquée par clavier-collage et navigation-outils, pas de publication forcée.

- 12/12/2026 — testRTI05MetalLassoMatchesReference compare le résultat du calcul de contact sur appareil à InkHitGeometry pour un polygone à 80 sommets et 32 traits, plus test de trou orienté et conservation de l'encre sous-jacente. Tests écrits, non exécutés physiquement.

- 12/12/2026 — RTI-02/03 : RenderingChecks vérifie grille physique, placement signé, limites et refus de troncature ; testRTI03FinalCoverageSubtileTransfer compare identité texture R8, conservation lease après reset, couleur aux extrémités, clear transparent et franchissement de tuile sur appareil. Corriger aussi isolation MainActor du fournisseur RTI-05. Tests ajoutés non exécutés physiquement.

- 12/12/2026 — contrôle local Swift 6 strict isolé de LiveStrokeCacheTransfer : 8 assertions fixes et 430 336 positions signées vérifiées, sans SDK Apple. Ne remplace pas la CI du fichier réel ni les tests physiques.

- 12/12/2026 — RG-141 : RenderingChecks vérifie état de révision, ajout initial et enchaîné, quatre overlays max, rejet de reçu ancien et invalidation ; 17 assertions sur reproduction isolée Swift 6 Linux réussies. testRG141ComposedFallbackIsDeferredUntilInvalidation vérifie que la page composée n'alloue pas le raster de secours pendant et après l'ajout admis, rejet de révision ancienne, reconstruction sur invalidation. Test SDK Apple et contrôle visuel physique encore nécessaires.

- 12/12/2026 — RTI-05/06/07 : RenderingChecks vérifie priorité visible/marge/reste sans perte de tuile, admission RenderDemand et géométrie réduction 2/4/8/16 ; 9 assertions et 25 350 placements isolés Swift 6 Linux réussis. testRTI05PathErasureWithoutMaskTexture compare pixels intérieur/extérieur dans une passe GPU ; testRTI06VectorMarkerFactorsAndHole vérifie trou winding, Multiply, Screen et append ; testM04VisiblePageIncrementalPublication adapté au premier lot vectoriel et conserve assertions de réutilisation ; testRTI07ExactInkSurvivesOnlyScaleChange et testRTI07SignedThumbnailReduction vérifient révision/échelle, repère signé, pixels et trous (GPU appareil). Tests écrits non exécutés physiquement, CI Apple requise. Base RG-141 IPA/intégrité réussies, release bloquée par testHorizonsCollectionGallery coverStyle.riso ; autres groupes XCTest verts.

### RTI-10 — 13/12/2026
- Compilation : typecheck arm64 Swift 6 strict de `MetalAnnotationCompositor.swift` (ensemble persistant + `CAMetalLayer.residencySet`), `Metal4FactorBackend.swift` et `MetalResidencyTrim` ; tenue déjà couverte par `PASS: persistent residency set plan`.
- XCTest existants de composition hors écran (RTI-03/06, parité du plan complet) : ils passent désormais par l'ensemble persistant ; à rejouer sur iPad compatible.
- iPad (Metal 4) : écrire, surligner, gommer, lasso, défiler 50 pages, zoomer, papier clair/nuit ; changer d'app pendant un trait puis revenir ; avertissement mémoire. Attendu : aucun carreau manquant ni erreur GPU (repli natif), aucune fuite mémoire après retour au premier plan. Metal System Trace : plus de création d'ensemble de résidence par présentation.

### RTI-09 — 13/12/2026
- Automatique (RenderingChecks, `PASS: persistent residency set plan`) : premier ajout, aucun changement en régime établi (rien à valider), texture recyclée ajoutée, objet inutilisé gardé 2 soumissions puis retiré, retour possible, capacité respectée sans jamais retirer un objet nécessaire, `keepIdle` 0, vidage complet, et 500 images de textures toujours neuves (réserve vide) qui restent bornées à 6 objets.
- Compilation : typecheck arm64 Swift 6 strict de `MetalResidencyCache.swift` et `LiveStrokeRenderer.swift`.
- iPad (Metal 4) : mêmes scénarios que RTI-08 (traits longs/courts, 60/120 Hz, zoom, arrière-plan pendant un trait, avertissement mémoire) ; attendu : aucun trait manquant ni artefact (une texture non résidente provoquerait une erreur GPU et le repli natif). Metal System Trace : plus de création d'ensemble de résidence par image pendant l'écriture.

### RTI-08 — 13/12/2026
- Automatique (RenderingChecks, `PASS: bounded live stroke resource pool`) : réserve vide, réutilisation d'un même objet une seule fois, format différent jamais réutilisé, éviction du plus ancien à la limite d'octets et de nombre, refus d'un objet trop gros ou sans coût, vidage à limite 0 (arrière-plan), retour à la réserve par le dernier propriétaire, libération sans fuite d'un objet refusé.
- Compilation : typecheck arm64 Swift 6 strict de `LiveStrokeRenderer.swift` et `RenderEnergyEnvironment.swift` avec la réserve.
- iPad (Metal 4) : écrire 10 traits longs puis courts, à 60 et 120 Hz, sur page vierge, PDF et page surlignée ; zoom pendant l'écriture ; passer en arrière-plan pendant un trait ; avertissement mémoire. Attendu : rendu identique au lot précédent (aucun pixel résiduel d'un ancien trait sur une tuile réutilisée), aucune coupure, repli natif inchangé. Rejouer RTI-02, RG-140 et RTI-03 (transfert de couverture). Mesurer Time Profiler (allocations Metal par image) et énergie.

### RTI-04 — 12/12/2026
- XCTest `testRTI04MarkerPreviewAdmission` : activation Metal, type/alpha/forme admissibles et repli Normal.
- iPad : marqueur libre sur page vierge/PDF/image/encre, papier clair/nuit, auto-recouvrement et deux gestes distincts, opacité 10/50/85 %, zoom, annulation et levée sans flash ; formes/droites et Normal inchangés. Mesurer cadence et énergie.

### RTI-05 — 12/12/2026
- XCTest `testRTI05ObjectEraseIndexMatchesReference` : gomme indexée identique au chemin canonique y compris gestes sans contact et répétitions.
- XCTest `testRTI05MetalLassoMixedObjects` (appareil Metal) : rectangles orientés, inclusion inverse, comparaison avec le lasso de référence.
- iPad : lasso mixte avec objets tournés, gomme objet/partielle, masques réouverts et interruption de geste. Mesurer cadence, CPU/GPU et batterie ; aucun gain présumé.

- RTI-04 complément : `testRTI04MarkerEpochChangesOnlyOnNonAppend`, admission des droites. iPad : formes aimantées pendant rotation/agrandissement, deux gestes rapprochés, undo/gomme après cache, pas de double opacité à la bascule ni à la levée.

- RTI-05 complément : la parité gomme indexée inclut traits opaques, cellules négatives et frontières à 128 pt ; vérifier aussi les contacts tangents du lasso mixte sur appareil.

- RTI-04 : `testRTI04R8FactorKernel` sur appareil ; vérifier couleur/alpha du facteur issu de couverture R8, append, papier nuit, contacts courts, formes, échelles et refus. Tests physiques non exécutés.

- RTI-05 `testRTI05LayeredSelectionPreviewDoesNotReplaceCanonicalContent` ; sur iPad, comparer sélection mixte (alpha, masques, photos/texte, clair/nuit), redimensionner, tourner, copier vers autre app, annuler. Vérifier repli sous pression mémoire.

- RTI-06 `testRTI06OpaqueFactorBlendAlgebra` : équivalence des équations ; iPad, recouvrements sur PDF/photo/texte, clair/nuit, petit/grand facteur, refus, deuxième contact et disparition du facteur séparé sans double alpha.

- RTI-07 : RenderingChecks région complète, alignement, refus de trous/hors budget et `testRTI07RegionalInkReceiptInvalidatedOnScroll`. Sur appareil : carnet dense, scroll rapide à l'intérieur/hors marge, zoom aller-retour, gomme et levée en cours de reconstruction ; aucun trait disparu et miniatures complètes.

- **RTI-06 fond uni / RTI-04 identité** : [iPad Metal 4] page vierge blanche/crème/nuit, deux surlignages superposés, ajout de texte/encre/photo puis undo, gomme et changement de teinte : rendu identique au mode Normal, sans rectangle opaque masquant un autre plan. Couverture finale refusée si le trait resérialisé ou sa couleur diffère. Vérifier la clé de présentation au changement de fond.

- RTI-06 composition complexe : RenderingChecks `UnifiedPageCompositionPlan` (refus des preuves partielles et hors page), `testRTI06StaticPlanePixelOrientationAndAlpha` sur iPad compatible. Comparer à Normal un PDF portrait/paysage/roté, papiers quadrillés/lignés/pointillés/grain/nuit, photos et notes IA, tableaux, texte, images transparentes dans les trois plans, encre et marques recouvrantes. Ajouter/effacer/annuler un trait, changer une photo/teinte, zoomer et défiler hors région, OCR en cours, pression mémoire ; aucun objet masqué, aucun flash, repli exact. Contrôler que la texture statique est réutilisée après une mutation d'encre seule et que le cache complet sert aux miniatures. Mesurer avant d'annoncer un gain.

- RTI-06 : `testRTI06UnifiedPageLayerOrderAndFactorPixels` (GPU physique, source-over puis Multiply/Screen sur plan complet) et RenderingChecks arrondi proche entier/étendue fractionnaire. Vérifier également une page à encre masquée sans surligneur et l'absence de nouvelle rasterisation statique à chaque trait.

- RTI-07 demande stricte : RenderingChecks `requestedKeys` (tangence, région vide, demande intégrale explicite). Sur iPad : défilement dans la marge puis sortie, zone sans traits, retour à une tuile commune, zoom hors budget, annulation d'append pendant GPU, page dense/miniature complète. Vérifier aucune disparition/double application de facteur et pas de calcul distant systématique.

- Chantier A : tests RenderingChecks index 80 tuiles et refus atomique du budget de références ; contrôler sur iPad région progressant pendant pan, sortie et retour d'un viewport hors budget, ancien facteur régional après append, et sélection mixte déplacée/tournée avec PNG identique.

- RTI-06 `testRTI06MarkerInteractionAdmission` : statut du contact et suspension maintenance. Sur iPad : surligneur sur page unifiée, début sans double alpha, maintien du fond, levée/annulation, changement de révision/couleur/zoom, pression et stylo après marqueur, forme sortant du crop. Contrôler identité de la clé, aucune nouvelle préparation du fond pendant contact, absence de pixels fantômes.

- RTI-03 `testRTI03AdoptExactRasterWithoutComposition` : même texture, zéro soumission au premier raster complet, append réellement composé ensuite. Sur appareil, ouverture de page composée, ancienne encre, masque et transfert R8, zoom non entier, undo et comparaison de pixels, économie mémoire et énergie. Test physique à exécuter.

- RG-142 : `testRG142ThumbnailBudgetAndLiveCadence`, extension `testRTI07SignedThumbnailReduction` (texture linéaire et refus régional, appareil Metal), RenderingChecks cadence, extension `testDrawUndoRedo` (ouvrir/fermer Pages après un vrai trait et vérifier Annuler toujours disponible). CI et validation physique nécessaires. Aucun test retiré.

- 12/12/2026 — RG-143 : AUTO-07 étendu (bruit, exposition, bandes, curseur, translation, texte local, confirmation temporelle et reset). Sur iPhone : écran ordinateur fixe 2 min, LCD/OLED à plusieurs luminosités, changer une ligne de texte sur même modèle, passer rapidement une transition, tester veille et capture manuelle. Vérifier absence de doublons et arrivée des photos, délai réel et énergie ; CI et appareil requis.

- RG-143 : les 16 assertions de la logique isolée reproduite sous Swift 6 Linux passent après compensation de l'écrêtage noir/blanc des bandes. Ce contrôle ne compile pas le pipeline AVFoundation ni la suite complète ; CI Apple obligatoire.

- 12/12/2026 — RG-144 : géométrie ROI, rejet décor/rectangle imbriqué, coins projectifs, exposition et ISO en QualityChecks ; sur appareil valider ROI Vision, cible en mouvement, LCD/OLED/PWM, netteté et bandes, repli et restauration auto, COURS-01–05. CI et test physique requis.

- RG-144 : 10 assertions de la géométrie et du calcul d'exposition reproduits isolément sous Swift 6 Linux réussies ; pipeline AVFoundation/Vision non compilé localement.

- 12/12/2026 — RG-145 : QualityChecks poignées normales, coins opposés fixes, 24 grands glissés bornés et convexes, preuve de contour et recouvrement. Sur appareil tester les huit poignées doigt/Pencil, loupe, Auto sur ancien cadrage erroné, écran en biais et lointain, deux écrans, aucun rectangle, annuler/OK, texte et encre conservés ; tester COURS-27 et RG-93. CI et appareil requis.

- 12/12/2026 — RG-146 hotfix : QualityChecks couverture, identité masquée, bandes récurrentes, reprises bornées ; tests physiques professeur qui masque/se retire/ne se retire pas, même thème, bandes, OCR, fin de session et reprise après interruption, destination différente, échec disque et conservation des notes. Pas de nouvelle campagne de benchmark immédiate ; gates stables inchangés.

- RG-146 : ajouter vérification inclusion des masques, vue complémentaire conservée et destination figée pendant prise ; vérifier passage veille/retour et conservation en cas d'échec.

- RG-146 XCTest ciblé `testRG146CourseDraftPersistsOriginalAndCropMetadata` : destination, réécriture atomique des métadonnées, original inchangé, paquet et suppression après prise en charge. Non exécuté localement.

- RG-146 : huit assertions isolées reproduites sous Swift 6 Linux avant le dernier resserrement des seuils ; toutes réussies. Compilation Apple, QualityChecks du commit final et XCTest requis.

- RG-146 complément : une vue dégagée qui satisfait déjà les seuils absolus prime sur une prise masquée plus nette ; une vue très floue ne remplace pas le secours. Correctif du seuil de comparaison et assertion ciblée.


- RG-147 : 14 assertions ciblées reproduites isolément sous Swift 6 Linux (couleur, détail, OCR, couverture, profil exposition, sonde de visibilité) réussies. XCTest ajouté : `testRG147RevisionPacketAndReceiptIdentity`, `testRG147RevisionMergePreservesManualTextGeometryAndFiles` ; pas exécuté localement. CI Apple intégrale requise. Appareils : changement d’un mot/chiffre, couleur seule, professeur qui masque puis se retire, écran LCD/OLED/PWM/VRR, décor mouvant, diapo éloignée, arrêt/reprise, chauffe/économie d’énergie, notes/texte/recadrage concurrents, ACK perdu, révision hors ordre, destination changée, disque plein, ancien récepteur, copie/import/export/sauvegarde des carnets v1–7 et archives v1–3. Mesurer rappel/précision, lisibilité, latence, énergie et bandes ; aucune garantie universelle sans campagne physique.

- RG-148 : module pur exact compilé Swift 6 Linux, 14 assertions réussies (cible réelle, autre écran, exposition, translation, couverture, refus de fusion ambiguë, provenance, coût de recherche, bandes progressives et bords ordinaires) + 2 assertions isolées géométriques réussies. QualityChecks ajoute aussi le verrou de compatibilité. XCTest `testRG148CompositeCopyPreservesAllMedia` et `testRG148FusionReceiptBindsIntent` ajoutés, non exécutés. Tester sur iPhone/iPad : orientation EXIF, écran lointain, mouvement autour, transition au déclenchement, photo entière si ambiguë, texte minimal et graphes, LCD/OLED/VRR/PWM, veille/thermique, notes, révision, copie/remappage, provenance, rejet de fusion et conservation des vues. Fusion expérimentale inactive avant autorisation et validation. Mesurer rappel/précision, lisibilité, latence, consommation (%/h), température, durée de capture, taux de refus de recadrage ; aucune valeur mesurée pour l’instant.

- RG-149 : régression compilation du body de LectureCameraView. Vérification statique de la séquence des modificateurs avant/après réussie. Rejouer build IPA, build-for-testing et tests existants caméra/compagnon ; aucun test supprimé. Résultats Apple du nouveau SHA en attente.

- 13/12/2026 — RG-150 à RG-154 (Claude) : QualityChecks complet compilé et exécuté sous Swift 6.2 Linux (22 groupes PASS, dont RG-151 et RG-152/153) ; robustesse vérifiée hors dépôt sur 25 tirages par scénario (une seule défaillance, due aux bandes, corrigée par la compensation ligne par ligne des détails puis rejouée). Sensibilité comparée avant/après : extraLine, mots effacés de 30, 16 et 10 px détectés à 100 % jusqu'à des bandes d'amplitude 60 ; faux changements sous bandes 40 : 5 % → 0 %. Pipeline AVFoundation/Vision, LectureCameraView et XCTest : compilation et exécution sur CI Apple uniquement. Sur appareil : COURS-12 et 38 à 43 indispensables (orientation réelle du masque Vision, ombre du prof, autonomie mesurée).

- 13/12/2026 — RTI-08 : réserve bornée des textures R8 et tampon de segments unique par geste pour le trait en direct Metal. Nouveaux contrôles RenderingChecks (réserve, éviction, vidage, retour par le dernier propriétaire, absence de fuite) ; `RenderResourcePool.swift` ajouté aux compilations pures et au typecheck arm64. Aucun test retiré. Tests physiques non exécutés.

- 13/12/2026 — RTI-09 : ensemble de résidence persistant pour le trait en direct Metal, validé seulement quand son contenu change. Nouveaux contrôles RenderingChecks (tenue, retrait différé, capacité, bornage sans réserve) ; `ResidencyAging.swift` ajouté aux compilations pures, `MetalResidencyCache.swift` au typecheck arm64. Aucun test retiré. Tests physiques non exécutés.

- 13/12/2026 — RTI-10 : ensemble de résidence persistant pour les sources du compositeur Metal et pour les facteurs de surligneur, drawables via l'ensemble du `CAMetalLayer`, vidage sous permis en arrière-plan/pression. Aucun test retiré ; validation physique nécessaire.

- 13/12/2026 — NRJ-01/02 et AUTO-25 : mesure d'énergie intégrée (Réglages › Pages). Test UI `testEnergyMeasurementReport` (groupe compagnon-couvertures, le plus court) ; compteurs d'activité Metal (`RenderActivityCounters`) incrémentés à chaque validation GPU, présentation et mise à jour de résidence, sans effet sur le rendu. Aucun test retiré.

## IA — contrats pédagogiques et compatibilité multi-moteur (#87, 15/12/2026)

Cinq XCTest de prompts : `testAIPromptAudienceAndGrounding`, `testAIPromptKeepsCompleteSourceAndActionContracts`, `testAIPromptSideNotesPreservesSchemaAndTranscription`, `testAIPromptFlashcardsKeepJSONAndSource`, `testAIPromptEvidencePreservesHiddenOCRAndUserEdits`. Sixième : `testAIGeminiFreeTierRoutingAndPortableContracts` (choix Flash-Lite/Flash, catalogue incomplet, exclusion audio/payants de l'auto, JSON). Contrôle local du candidat 0556a65 : 13/13 assertions Swift 6.2.1 Linux sur l'extrait exact du routeur, longueur UTF-16 3237 et FNV-1a 65767d27 concordants, types minimaux de substitution. Ne remplace pas XCTest iOS. Sur appareil : comparer diapos FR/EN, diagramme, tableau, QCM, OCR masqué et texte long ; essayer Gemini Free Tier Flash-Lite puis Flash, 429/403 explicites, pas de transfert autre fournisseur, flashcards et intégration dans les notes ; répéter avec ChatGPT Raccourcis et API OpenAI uniquement sur compte autorisé. Aucun appel fournisseur exécuté ici.

- 16/12/2026 — RG-179 (P0) et AUTO-33 : écriture plus fluide (anticipation, affichage immédiat, 120 i/s), stabilisation par longueur de trait et direction de plume stable. Aucun test retiré ; les contrôles historiques de `center`/`smoothCenter` (surligneur) restent valables.

- 16/12/2026 — RG-180 (P1) et AUTO-34 : sensibilité réglable de la capture automatique avec jauge en direct et bouton *Réglage d'origine*. Aucun test retiré ; toutes les vérifications RG-143/147/152 tournent désormais sur les mesures continues (même décision au réglage d'origine).

- 16/12/2026 — **CI-09** : `testPasteTextFromOtherApp` échouait deux fois de suite sur la branche RG-180 (code sans rapport) : le toucher « Coller » restait bloqué ~11 s par la vérification des alertes système de XCTest (3 s quand le test réussit), et le message transitoire « Texte collé » était reparti avant d'être cherché. Le test accepte aussi le texte collé visible dans la page ; la vérification du texte retrouvé après réouverture est inchangée. Aucun test retiré.

- 16/12/2026 — **CI-09 (suite)** : sur main (`5d80b3b`), le collage a de nouveau échoué : le toucher est synthétisé à 52 s, puis XCTest attend ~9 s que l'app soit au repos ; le message « Texte collé » (6 s) est reparti avant la première recherche, et le texte collé, encore sélectionné, n'est pas exposé à l'accessibilité. Le message n'est plus bloquant ; la preuve du collage reste le texte retrouvé après réouverture du carnet (assertion inchangée, message d'échec plus précis).

- 16/12/2026 — RG-181 (P0) et AUTO-35 : clichés en double de la même diapo (retour d'usage, iPhone en caméra déportée, personne devant l'écran). Simulateur de cours : ombre portée non masquée (`CourseSimShadow`). Aucun test retiré ; scénarios RG-152 inchangés.

- 16/12/2026 — **CI-10** : `testCreateExactPortraitLectureNotebook` (et les autres choix d'options du formulaire de création) échouait par intermittence sur des machines lentes : « Option sélectionnée : coverLabel.card / newNotebook.kind.lecture », le toucher unique pouvant se perdre. Le choix d'une option retente jusqu'à 3 touchers tant qu'elle n'est pas sélectionnée (jamais de toucher sur une option déjà choisie) ; l'état sélectionné final reste exigé. Aucun test retiré.

- 16/12/2026 — **CI-10 (suite)** et RG-182 : défauts connus corrigés à la demande de l'utilisateur. Tests d'interface : options du formulaire (deux assistants), focus du champ clavier (3e toucher), menu des pages (attente 30 s), filtre du volet IA RG-137c (second toucher seulement si le premier n'a rien produit). CI : délais incluant l'attente d'une machine Mac (tests Swift 45 min, compilation des tests 60, groupes 60/75, IPA 75, validation 240 min, porte de publication 230 min). Produit : couleur non mesurable ignorée (RG-182, AUTO-36). QualityChecks exécutés en local (Linux) : 33 groupes PASS. Aucun test retiré.
- 16/12/2026 — **AUTO-37 et NRJ-03** : autotest du rendu (Réglages › Pages). Les 20 tests XCTest « physiques » de `Metal4RenderingTests` (jamais exécutés : ignorés sur simulateur, aucun Mac) sont déplacés dans l'app (`RenderSelfTestCases`, compilé par chaque IPA) ; les tests XCTest les appellent toujours sur appareil (`runDeviceCheck`), noms inchangés. Ajouts : GPU-01 (trait en direct comparé à la réplique processeur du noyau Metal, `LiveStrokeReference`), REPOS (aucun travail graphique en 3 s), temps mesurés. AUTO-37 dans QualityChecks (34 groupes PASS en local) ; équivalence des segments de référence et de `LiveStrokePlan` vérifiée en local. Test UI ajouté à `testEnergyMeasurementReport` (groupes limités à 5 tests). Aucun test retiré.
- 16/12/2026 — **CI-11** : tests d'interface limités à deux groupes à la fois (`max-parallel: 2`). Constat sur main (2d51489) : trois groupes annulés exactement 15 min après leur création, sans machine ni étape, pendant que deux autres tournaient ; le dépôt n'obtient que deux machines Mac à la fois. Les groupes en trop attendent maintenant dans la matrice au lieu d'être annulés. Campagne plus longue, mais complète. Aucun test modifié.
- 16/12/2026 — **AUTO-38 et NRJ-04** : mesure d'énergie automatique. Le moteur d'écriture sépare la lecture des touchers du traitement des points (début, mouvement, fin communs au stylet et à l'écriture rejouée) ; chemin du stylet inchangé. Écriture rejouée à 240 échantillons/s, livrés par images de 120 i/s avec deux points anticipés. QualityChecks : 35 groupes PASS en local. Test UI ajouté à `testEnergyMeasurementReport` (phases de 4 s, argument `-SidenotesBenchSeconds`, sans effet ailleurs). Aucun test retiré.
- 16/12/2026 — **AUTO-39 et DOS-21** : icônes de dossier homogènes à la demande de l'utilisateur (taille, centrage, couleur, couvercle). Formes au même cadre 100 × 80 (`FolderGeometry`), couvercle ±3 ; encombrement commun et centrage optique de toutes les icônes (`GlyphFit`, mesure de masse sur 48 px) ; pictogrammes vétérinaires peints partie par partie (le remplissage pair-impair trouait les chevauchements). Maquette mise à jour (mêmes règles). QualityChecks : 36 groupes PASS en local. Aucun test retiré.
- 16/12/2026 — **AUTO-22 étendu** : 40 icônes de dossier ajoutées (5 groupes de 8 : animaux, lettres et langues, histoire et société, vie étudiante, arts et sport) dans le langage des icônes de sciences, vérifiées sur une planche ; ACC-15 et capture « icones-matieres » (testHorizonsCollectionGallery). Icône du classeur centrée sur le classeur (AUTO-39, DOS-21). QualityChecks : 36 groupes PASS en local. Aucun test retiré.
- 16/12/2026 — **AUTO-39 étendu, DOS-21** : six formes de dossier ajoutées (12 au total, toutes au cadre 100 × 80) ; plus aucun fond clair derrière l'icône (étiquette de la boîte supprimée) ; cadre d'icône commun 30 sur toutes les formes, à la demande de l'utilisateur. QualityChecks : 36 groupes PASS en local. Aucun test retiré.
- 17/12/2026 — **RG-183, COU-05, COU-06, AUTO-40** : fenêtre des couleurs, le glisser-déposer d'une couleur soulevait toute la ligne de la palette (`.draggable` dans une ligne de liste). Remplacé par un bandeau horizontal hors de la liste (appui long puis glissé, trait d'insertion, voisines qui s'écartent, glisser vers le bas pour retirer, ＋ pour créer) et un écran *Ajouter des couleurs d'une palette* (une par une ou *Tout ajouter*, sans doublon). COU-03 mis à jour ; COU-06 : identités stables dans la barre flottante (la couleur déposée glisse jusqu'à sa place). Test de l'interface testHighlighterInFloatingBar étendu (déplacer, retirer, ajouter) ; calculs purs AUTO-40.
