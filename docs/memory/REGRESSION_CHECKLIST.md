# Liste de non-régression (avant chaque livraison)

> **La batterie de tests complète est [`docs/TESTS.md`](../TESTS.md)** (≈ 170 tests, test rapide P1, régressions RG).
> Ce fichier garde les **règles de relecture du code** qui ont évité ou expliqué des régressions.

> Mémoire commune Claude + ChatGPT. Les calculs purs sont testés automatiquement à chaque compilation
> (`tests/QualityChecks`, étape « Tester les fonctions Swift de fiabilité ») ; les gestes et l'affichage se vérifient
> en relisant le code concerné et, dès que possible, sur iPad. Toute régression signalée ajoute une ligne ici.

## Testé automatiquement (CI)
- Découpage de texte sans perte, destinations de sauvegarde.
- Curseur d'épaisseur : bornes 0,1 / 60, croissant, aller-retour.
- Lissage du moteur : un point figé ne change plus quand le trait s'allonge ; début et pointe fixes ; 0 % = brut.
- « Gribouiller pour effacer » : vrais allers-retours reconnus ; écriture liée, rapide, « mmm », « lll », cercle, trait droit jamais.
- Réorganisation des couleurs : pas de mouvement sans glisser, déplacements justes, bornes.

## À relire dans le code à chaque modification des gestes
- Gestes « maintenir puis glisser » (`LongPressGesture.sequenced`) : ne JAMAIS agir sur `.first(true)` (= doigt posé,
  simple toucher possible) ; agir seulement sur `.second(true, …)`. Préférer `@GestureState` (remis à zéro tout seul).
- Accueil : un toucher ouvre le carnet ; maintenir = sélection multiple ; ⋯ ouvre son menu sans sélection.
- Mise à jour de l'écran pendant un trait : ne jamais réassigner un réglage identique (outil, encre, types de toucher).
- Une page à un type fixé par le carnet (« Écriture clavier ») : la page elle-même doit porter `paper` (`isKeyboard` ne lit que la page).
- Tout ce qui est interactif d'une page (poignées, mini-barre) doit rester DANS la page : hors de ses limites, rien n'est touchable.
- Un geste SwiftUI de glissé sur toute la page bloque le défilement : ne l'attacher que quand l'outil en a besoin.

## Sur iPad (dès qu'une version est installée)
1. Accueil : toucher un carnet l'ouvre ; toucher un dossier l'ouvre ; ⋯ → menu ; maintenir → sélection ; glisser → ranger.
2. Écrire 2 minutes en continu (bille, plume, pinceau ; moteur maison puis natif) : aucun trait ne disparaît,
   épaisseur identique avant/après le lever du stylet.
3. Pendant qu'une photo est lue / que l'IA écrit ses notes : écrire ne fait rien disparaître.
4. Volet des pages : toucher = aller à la page ; maintenir + glisser = déplacer.
5. Couleurs : toucher = choisir ; maintenir + glisser = déplacer avec le trait d'insertion.
6. Copier / couper / coller une photo, un texte, de l'encre : même page, autre page, autre carnet, autre app.
7. Annuler (2 doigts, 2 tapes) / rétablir (3 doigts).
8. Import PDF, export PDF, surligneur sur un mot écrit en noir.

- Ne pas redistribuer le texte pendant une composition clavier ni rappeler une ancienne demande de focus. Conserver le texte complet avant redistribution ; ne pas effacer l'historique lors d'une page ajoutée automatiquement. Un test de débordement doit comparer la chaîne exacte dans l'ordre des pages, sans séparateur ajouté (RG-19).
- La fermeture d'un panneau d'options ne doit produire ni trait ni pas d'historique (RG-18).

- RG-20 (#36) : contrôler les largeurs optiques sur toute la plage GPen T, comparer le raster avant et après sérialisation ; sur iPad, filmer le trait pendant le contact et après levée (hors derniers points), tester les cinq mines, zoom, ponctuation, longs traits, gomme/lasso/exports. Pas de changement d'épaisseur rétroactif.

- RG-21 (#36) : vérifier que les deux derniers points seuls restent provisoires, angle et pointe préservés, pression indépendante du taux d'échantillonnage, préfixe raster à pression variable stable après ajout de la fin et stockage ; lissage/latence à vérifier sur Apple Pencil.

- RG-22 (#36) : vérifier inversion monotone, repli, largeur optique raster à 2x/4x, aperçu nominal au zoom courant et limitation indiquée. Comparer les longues écritures sur appareil, première mine après changement de type et fréquence de rendu ; vérifier absence de perte du dernier point lors de la levée avant le prochain rafraîchissement.

- RG-23 (#40) : ancien réglage du moteur inconnu → GPen T, choix Natif maintenu, fallback personnalisé GPen T ; rouvrir anciens carnets sans réécriture des traits, vérifier formes/lasso/gomme. Avec options feutre ouvertes, le Pencil ne doit pas faire défiler ni créer un trait parasite ; reprise de l'écriture à tester physiquement.

- RG-24 : même trait surligneur recroisé/repassé = même alpha ; deux traits = cumul ; contrôler largeur à la levée, opacité persistante, couche sur images/sous encre, export et gomme. Triangles/carrés dans les deux sens et départ au milieu d'un côté, plume >5,9 pt sans pâté ; onglet et volet, sortie de sélection sur page différente.

- RG-26 : options non modales, tap doigt ferme sans encre, Pencil GPen T ferme et écrit dans même geste ; objet sur même/autre page puis Pencil, photo clavier, tableau cellule active et maintien hors édition, menu long press et URL sûre, animation voisinage pages. Vérifier clavier, sélection, lasso/gomme, annuler, persistance et exports.

- RG-27 : ordres entre types, 4 actions, sélectionner/désélectionner sans changer ordre, annuler/rétablir, copie et synchronisation, export PDF/PNG et Goodnotes avec fond fidèle ; éditeurs actifs et encre gardent leurs couches dédiées.

- RG-28 : marge de page clavier vide/pleine, deux pages distinctes, styles préservés, pas de perte de texte lors de redistribution, annuler/rétablir, réouverture et export.

- RG-24 : vérifier classification du trait après stockage, respect d'un masque partiel et réouverture sans résurrection de pixels effacés ; opacité attendue 0,50 par geste et 0,75 pour deux gestes à 50 %. Tests raster avant UI, pas de fusion si une suite échoue.

- RG-24 : vérifier que les deux types pen et monoline à 10/50/85 % restent surligneurs avant/après sérialisation, que les stylos opaques ne le deviennent pas et que le marqueur reste sous l'écriture. Les masques partiels doivent préserver le segment visible et l'effacement après réouverture.

- RG-29 (#42) : 10 s depuis premier changement et 30 opérations validées, pas de délai repoussé, pas d'interruption Pencil, scènes successives, archive uniquement dirty après 120 s ou background, génération concurrente conservée et reprise après relance, deux versions restaurables, erreurs iCloud/stockage et backup manuel/pré-mise à jour. Mesures sur appareil requises.

- RG-30 : volet joint au bas des outils fixes sans recouvrement des commandes, quelles que soient safe area et barre flottante ; plume angle aigu corrigé à 2/9/12 pt, courbes et autres mines inchangées, comparer raster et stockage ; hover Pencil uniquement et passif, diamètre au zoom, disparition au contact/fin/scroll/zoom/scene/menu, pas de doublon natif ni nouvelle persistance, tester matériel compatible.

- RG-31 : grand dézoom / rezoom couverture et PDF importé, 5 cycles, vérification titre/bords/annotations, zoom min/max et navigation. Générations de tuiles indépendantes ; raster de test et validation physique nécessaires. Vérifier aucune modification des fichiers ni du format de papier et absence de flash prolongé au changement d'échelle.

- RG-30 : disque de survol plein, sans contour, couleur de mine actualisée, gomme gris translucide ; vérifier lisibilité en papier clair/sombre et absence de doublon natif.


- RG-30 : vérifier la jonction exacte du volet au chrome fixe en portrait, paysage, Split View et après bascule de la barre flottante ; ne pas relâcher les assertions UI existantes.

- RG-32/33 (#46) : aucun ajout via zoom ou inertie, geste volontaire au-delà de la fin légale uniquement ; déplacement groupé ordonné avec IndexSet en une opération et aucun mouvement sur simple appui. Tester gestes réels, filtre et rotation.

- RG-34 : même sélecteur natif public pour fichiers et dossiers ; annulation ne change aucun accès. Emplacements à valider physiquement (service iOS hors contrôle de l'app) ; ne jamais changer le bundle ID ou supprimer les bookmarks pour corriger l'affichage.

- RG-35 à RG-42 : 40 % par défaut sans réécriture des anciens traits ; filtrer lasso selon type de toucher réel et page ; curseur estimé au survol, pression réelle au contact ; pas de double alpha sur PNG, masques/rotations/exports ; commandes indépendantes des objets ; couverture stable et cache borné ; polices/variantes optionnelles décodables ; tests physiques et CI sur tête intégrée obligatoires.

- RG-42 (révision Studio) : seuls 4 nouveaux styles et 2 nouvelles étiquettes approuvés ; conserver les six styles et six choix explicites historiques (Auto en sus). Rayon du Cartouche 5 px sur largeur 190 px, échelle proportionnelle. Vérifier les combinaisons, le rendu des couleurs et le repli des identifiants non reconnus ; aucun changement d'un ancien carnet.

- CI-01 : vérifier partition de tous les XCTest existants, pas de test ignoré ou passé deux fois, résultat global rouge si un groupe échoue/est annulé, artefacts par groupe, relances et compatibilité Xcode/architecture. Comparer durées réelles et consommation à l'ancien pipeline. Conserver les assertions et captures de référence ; aucun changement de données, de distribution ni de design.

- RG-43 : réconciliation mode cours + plans des objets ; vérifier les cadres occupés en mode clavier, échange des diapos et images libres indépendantes, conservation de toutes les métadonnées cours/capture et #46, format 3 et lecture seule par une app de format 2. Aucun test utilisateur physique encore réalisé.

- RG-44 : test raster de transparence : utiliser une couleur de référence sRGB explicite pour les assertions absolues ; pour une couleur système adaptative, comparer le pixel avec un témoin rendu dans le même environnement clair/sombre. Garder les seuils d'alpha et les contrôles de surlignage opaque/semi-transparent. Ne pas traiter la réussite du raster d'export comme une validation du rendu UIKit en direct.

- CI-02 : vérifier que les filtres des workflows couvrent les dépendances effectives de génération XcodeGen (dont palettes), les scripts de validation et leurs tests ; pas de double exécution Python, pas de publication IPA sur changement de seuls XCTest. Attendre la configuration ou un accueil réellement utilisable et vérifier le premier lancement puis les relances. Ne pas supprimer les assertions, tests d'intégration ou contrôles de digest propres à chaque frontière.

- RG-45 (#52, remplace le rendu historique RG-24/38/44) : sur papier clair, noir noir, jaune au-dessus de l'encre, du texte, de l'image opaque, transparente, semi-transparente ; sur papier Nuit, blanc blanc, Screen. Un geste = uniforme, deux gestes = cumul correct. Vérifier objets tournés, sélection, cadre cours, PDF et PNG, Goodnotes (différence éventuelle en export natif simple). Vérifier que les annotations historiques gardent géométrie et opacité. Vérifier qualité et latence à tous zooms, y compris stylo natif et GPen T.
- RG-46 : cercle gomme transparent à bord fin sur clair/sombre, identique au survol/contact (gomme objet repère, pas diamètre d'effacement), gomme partielle visible pendant le geste, diamètre 4–80, masques successifs sur encre et marqueur, annuler/rétablir en un geste, réouverture et sync de deux découpes concurrentes. Pas de modification des objets ou du papier. Geste annulé par pincement/changement d'outil. Reproduire sur page cours portrait/paysage, différentes marges, pages successives, zoom/pincement et rotation ; comparer point physique et curseur sans offset fixe. Vérification réelle requise.

- RG-45 : masquage du compagnon depuis son menu, disparition et persistance dans un autre carnet ; vérifier aussi les réglages globaux et du carnet, sans modifier les figures ni les gestes. Ne pas supprimer l'assertion de disparition.

- CI-04 : conserver la partition validée et les 35 méthodes, vérifier chaque nom exactement une fois, ne pas utiliser de coordonnées arbitraires pour les interrupteurs. Garder les assertions de disparition/persistance du compagnon. Rétablir l'apparence avant chaque test ; aucun changement de code applicatif. Mesurer les temps avant nouvelle optimisation.

- RG-46 (#55) : remplacer les seuils RG-29 par 600 s/500, tester lot multiple, saturation, 5 % hors charge, fermeture onglet et scène, interruption brutale documentée ; ne pas toucher à la rotation d'archives, aux flush clavier/tableaux et à la sauvegarde pré-mise à jour. Aucun gain énergétique affirmé sans mesure.

- RG-53 : courbe lisse, monotone, points exacts, identité usine ; reset carnet/global, annulation, persistance et anciens traits préservés, Pencil réel.

- RG-62 : une tâche de disparition d’un toast annulée ne doit jamais effacer son successeur. Ne pas rechercher une alerte obsolète plus longtemps que la durée du message. Vérifier le contenu collé après réouverture. Première configuration : attendre le changement d’icône et traiter sa confirmation explicite, sans toucher les boutons derrière.

- RG-63 : ne jamais rendre la configuration dépendante d'une confirmation de changement d'icône système. Le choix primaire doit être au niveau du paquet ; contrôler l'ancien alias. Pour collage, vérifier le vrai contrôle UIKit activé, la remise des fournisseurs et la persistance du texte, pas seulement la disparition d'une alerte.

- RG-64 : créer via entrée normale et entrée cours directe ; tester couverture par défaut, réouverture et préférence persistante, vérifier absence des interrupteurs redondants. Naviguer après fermeture du formulaire ; ne pas dupliquer en cas d'échec disque. La CI avec bibliothèque locale fraîche ne prouve pas fonctionnement avec données existantes/iCloud/appareil réel.

- RG-65 : ne pas tester uniquement le chemin direct cours ou le carnet sans couverture. Tester les deux configurations exactes utilisateur depuis Nouveau carnet, titre vide, sélectionner réellement chaque option, confirmer ouverture et propriétés persistées après relance. Ne pas déduire une validation globale d'une campagne ciblée.

- RG-66 : vérifier création et réouverture sur iPad physique avec l'IPA optimisée ; garder les frontières de types stables autour de l'éditeur, tester propagation de l'ancre du chrome fixe au volet Pages, ouverture/fermeture des présentations, barre flottante, sélection d'outil et état des onglets. Pas de migration ni réinitialisation de données.

- RG-67/68/69 (#59) : jamais d'indices périmés après sauvegarde/merge ; réordonner par UUID et annuler si source/cible absente ; page active stable. Gomme multi-traits après sérialisation, pas uniquement dernier trait. GPen T seul pour nouveaux gestes, anciennes encres compatibles. Trois allers-retours, conserver tests négatifs manuscrits. Tableau sans autofocus ni changement d'outil, couleurs spécifiques et options des autres objets intactes. Validation physique obligatoire.

- RG-70/71 (#59) : garder les frontières RG-66 ; trois groupes de chrome responsive avec Tableau/Galerie au centre, volet joint ; collage contextuel et permission système ; style d'insertion explicite et champs optionnels par carnet, pas d'écrasement global, texte existant intact ; déplacement et annulation de tableau en préservant les données. Gomme partielle multi-traits, modes, masques cumulés, export et sauvegarde ; tester sur iPad réel.

- RG-72/73 : balayage strictement deux doigts, ne pas intercepter un tap/appui long/défilement à un doigt ; tester déplacement multiple après balayage, volet joint ; corbeille zone fixe avec cadre stable, aucune mutation hors cible, dossiers restaurables avec descendants et éléments individuellement supprimés inchangés, sauvegardes intactes et réduction de mouvement. Vérifier iCloud et appareils synchronisés.

- RG-74 : vérifier compilation optimisée de la bibliothèque après refactorisation SwiftUI ; conserver la chaîne des présentations et alertes, le repère commun home, les préférences de cadres, sélection simple/multiple, glisser-déposer et importer. Ne pas déduire une validation physique d'une compilation verte.

- RG-75 : les zones de Cours et Photo doivent rester séparées, accessibles et touchables quel que soit le défilement central. Tester l'accès direct aux réglages après réouverture d'un carnet et la persistance du choix OFF ; le menu alternatif ne remplace pas ce test. Vérifier portrait/paysage et petit écran sur appareil.

- RG-77 : pour un formulaire avec carrousels et défilement imbriqués, isHittable seul ne garantit pas la visibilité du centre. Attendre la stabilité du cadre avant un toucher unique, conserver toutes les assertions de sélection et de persistance ; ne pas remplacer un parcours réel par une injection de préférence.

- RG-83 : conserver l'intersection CGRect et les pages de saisie épinglées après indexation ; reconstruire les index avec les mutations de l'ordre et du layout. Tester limites du gap, orientations, zoom, anciens dessins et gestes ; invalidation globale conservatrice pour les mutations complexes ; ne pas présenter la CI comme un benchmark physique.

- RG-83 complément : une chaîne de parents cyclique ne doit jamais bloquer le déplacement de dossier ; un trait d'une page ne change pas la révision de la voisine.

- RG-84 : conserver les mêmes objets observables et sources d'état, attributs MainActor/Observation, ordre des modificateurs et gestes, signatures et formats ; ne pas remplacer PencilKit ni ajouter de couche de rendu. Tous les modules purs doivent être compilés par QualityChecks ; ne retirer aucune assertion. Vérifier la compilation Release et tous les groupes UI avant intégration.

- RG-85 : aucune mutation des piles d'historique hors du contrôleur ; conserver 100 pas, branche redo et persistance après undo/redo. Les dimensions et l'index du layout doivent rester cohérents ; préserver les pages clavier épinglées. Libérer un cache par UUID sans toucher les autres ; ne pas mémoriser les médias indisponibles. Préserver toutes les clés et migrations de réglages, tester plusieurs onglets et réouverture.

- RG-86 : conserver les assertions RG-77 (trois positions stables, centre visible, toucher unique, sélection et persistance), budget explicite et borné. ANN-01 exige un carnet sans couverture, panneau fermé, stylo actif, un seul trait réel, puis undo/redo. Ne pas transformer une intermittence en succès sans preuve.

- RG-87 : préserver l'encre sélectionnée dans les snapshots, le cache clavier sale après refresh, la confirmation des empreintes uniquement sur succès, l'absence de lecture distante pendant les interactions, les réservations indépendantes et la déduplication IA. Ne pas supprimer les assertions historiques ni déduire une validation iCloud/Pencil de la CI.

- RG-88 : aucun propriétaire ne dépend directement d'un autre propriétaire ou de NotebookEditorModel/LibraryStore/BackupManager. Conserver les ports non échappants, ne pas rappeler reload pendant pagination, préserver intégralement le texte si création impossible ; annulation sync sans dernier poll ; confirmation disque conditionnelle ; rendu uniquement sur cache miss ; choix de saisie et migrations intacts. Tests physiques et CI complète obligatoires.

- RG-89 : ne pas perdre les clés supprimées/ajoutées ou les objets sélectionnés dans les deltas ; 100 pas et redo conservés. Référence de sauvegarde actualisée seulement après succès ; repli complet sur pending writes, structure et refresh. Invalidation locale observable et globale si nécessaire, annulation clavier forcée. Préserver ordre, couleurs, masques, opacité, résolution et budget raster ; tests existants intacts. Mesures physiques et intégration stockage obligatoires.

- RG-89 : deux PKDrawing() indépendants ne sont pas une modification ; dessin non vide vers vide doit produire une écriture et un delta, même après confirmation. Préserver les tests historiques et les masques de gomme.


- RG-76 : ne jamais accepter comme source d'une fusion une encre distante dont les octets ne correspondent pas à l'empreinte annoncée ; une archive doit refuser les dessins indécodables et les fichiers requis absents. Préserver la lecture des dessins anciens sans empreinte. Ne pas considérer le test du décodeur comme une validation de la récupération iCloud réelle.

- RG-78 : un substitut de rendu vide ne doit jamais devenir base de fusion ou être écrit après lecture échouée. Bloquer les gestes et l'enregistrement du carnet, refuser l'archive et demander une nouvelle lecture. Vérifier récupération après synchronisation, sans écrasement du fichier original ; préserver anciens dessins valides sans empreinte.

- RG-79 : une erreur d'encodage ou d'écriture d'image libre ne doit pas créer de référence ni de succès fictif ; préparer les médias d'un lot IA avant mutation de la page. Ne pas supprimer des fichiers potentiellement récupérables pendant un échec. Conserver encodage, alpha et noms historiques.

- RG-80 : avant de publier une photo neuve, valider et écrire l'original et le rognage ; garder le fichier source d'une conversion pour Annuler. Libérer une réservation échouée, ne pas modifier la géométrie/OCR après échec de rognage. Ne pas supprimer un original récupérable lors d'une panne du second fichier. Vérifier les callbacks et la persistance distante dans le lot transactions.

- RG-81 : ne jamais supprimer une sélection si la copie native n'a pas été préparée intégralement ; vérifier chaque image et les deux fichiers de chaque diapo. Ne pas finaliser la sélection ni publier la copie avant préparation réussie des médias. Refuser les clips incomplets/indécodables au lieu d'ignorer des objets ; tester anciennes sélections complètes et Annuler.

- RG-82 : ne pas publier de nouvelle référence si un média obligatoire est absent ou si une écriture échoue. Ne jamais supprimer l'encre existante via l'ancien éditeur. Conserver l'UUID lors d'un réessai, ne fermer qu'après confirmation de la sauvegarde, ne pas appliquer prématurément une fusion de métadonnées. Les fichiers écrits avant une panne restent récupérables ; aucun rollback destructif.

- RG-90 : vérifier les deux suites réunies, garder le blocage de lecture d’encre et le chemin de récupération, vérifier le couper-coller avec médias indisponibles et la confirmation de sauvegarde différentielle. Aucun test physique présumé.

- RG-91 : après plusieurs traits, gomme normale un par un, aucun trait supprimé ne reste visible entre deux gestes ; vérifier dernier trait et dernier marqueur, annulation, changement d’outil et zoom, sans attendre une nouvelle écriture. Validation physique obligatoire.

- RG-92 : plume, plusieurs traits, gomme, levée du Pencil, changement de plume, trait ailleurs. L’ancien trait ne doit réapparaître à aucun moment. Vérifier normal/partiel, absence de callback et gestes en cours, dernier trait, annulation et stockage. Ne pas révéler une toile native avant préparation.

- RG-93 : les cadres valides suivent exclusivement le template, sans translation générique, aspect source inchangé, centrage sans rognage, anciens fichiers sans nouveau champ lisibles, collisions conservées, photos libres inchangées ; vérifier recadrage, échange, réouverture, synchronisation et exports sur iPad.

- RG-93 : aller-retour JSON exact du carnet aligné ; ancien JSON sans champ, champ invalide et photo libre doivent rester lisibles. Le ratio source et l'UUID restent inchangés.

- RG-94/95 : suivre mutations par UUID/génération, repli complet sur structure ou reprise, journal avant écriture de la paire encre/JSON, comparaison exacte, refus de conflits et conservation des octets. Vérifier arrêt forcé, iCloud, réouverture, suppression du dernier trait, annuler/rétablir et archives. Aucun gain physique ou atomicité distribuée présumés.

- RG-98 : vérifier ordre de livraison miroir/pointeur/révision, gomme du dernier trait, fichiers manquants/corrompus, anciens clients, conflits simultanés et exports. Aucun nettoyage de révision sans protocole sûr.

- RG-100 : interruption au milieu d'un lot, reprise sans écraser une révision distante, texte redistribué et sauvegarde pendant une nouvelle frappe ; ne jamais confirmer un ticket périmé.

- RG-101 : aucune suppression iCloud, conserver révisions actuelles, orphelines référencées, versions conflictuelles et journaux. Ne supprimer que les blobs locaux générés et vérifiés ; échec d’une lecture bloque le lot de maintenance. Vérifier éviction/réhydratation sur iCloud réel.

- RG-100/101 : réintégrer la référence récupérée sans écraser un changement plus récent ; empêcher déplacement de bibliothèque avec journal bloqué ; jamais de ramassage via symlink, fichier non PencilKit ou catalogue incomplet.

- RG-102 : rejouer un lot créé avec URL sans marqueur de répertoire via URL de répertoire ; rejet d'un journal copié vers un autre carnet, octets conservés. ANN-01 : un seul trait, annulation et rétablissement vérifiés avant capture, timeout capture = échec CI conservé.

- RG-103 : conserver l'ordre, les favoris, la corbeille et les dossiers masqués par ancêtre ; vérifier invalidation sur changement d'ordre, suppression et réouverture.

- RG-104 : vérifier invalidation de la page mutée seulement, suppression de la dernière valeur, modification via indice, lasso, undo/redo et changement de structure. Aucune modification du rendu ou des gestes.

- RG-105–108 : modifier, supprimer, restaurer, réordonner une page/carnet, undo/redo et reload distant ; vérifier couverture, papier, OCR/IA sur pages voisines, dossiers/corbeille et clavier. Exécuter le benchmark et le protocole physique P2 ; aucune assertion affaiblie.

- RG-109/110 : lasso stylet et doigt, sélection/rotation/transfert, déplacement direct de diapos et aperçu d'insertion, édition de légende, ordre stable des carnets et corbeille ; vérifier physiquement et sur simulateur, ne pas retirer les assertions existantes.

- RG-111–116 : écrire, effacer le dernier trait, changer d'outil pendant la composition, undo/redo, lasso mixte, déplacer une photo entre pages de cours, texte libre, focus clavier et tableau sur deux pages, suppression/restauration, fermeture/réouverture et aller-retour caméra, iCloud et sauvegarde interrompue ; vérifier les mêmes données et le même rendu. Catalogue : déplacement, corbeille, restauration, dates identiques, ordre stable et dossier ancêtre masqué. Conserver les suites et vérifier la tête exacte ; pas de gain physique sans mesure.

- COURS-35 (08/12/2026) : la recherche AX peut ne pas exposer les options hors écran. Faire défiler le formulaire identifié, exiger présence et interaction réelle avant setSwitch, vérifier le choix OFF et continuer le scénario CAR-16/COURS-34. Ne pas supprimer le test, ni ignorer les erreurs de simulateur ou un groupe annulé.


- RG-117/118 : vérifier que les aperçus ne modifient pas l'état de présentation hors transition, que le raster est réutilisé à résolution effective identique et régénéré sur changement réel de résolution/dessin. Vérifier plume et marqueur, gomme normale/partielle, dernier trait, zoom, annuler/rétablir, thème clair/sombre et exports ; ne pas changer les modes de fusion ni le plafond de pixels. Comparer énergie et fluidité sur iPad réel ; aucune amélioration physique présumée.


- RG-119–123 : quatre pages avec couverture, convertir troisième et vérifier les voisines avant/après réouverture ; convertir quatrième, revenir à troisième avec outil initial stylo/gomme/lasso/texte ; glisser troisième entre 1 et 2 avec quatrième active, contrôler ordre/identité, interaction et persistance ; dézoomer, cibler page au centre sous la barre principale (papier/tableau), vérifier portrait/paysage et barre flottante ouverte/fermée ; plusieurs découpes distinctes du même grand trait plume, vérifier pixels, undo/redo et réouverture. Conserver sélection clavier Apple à deux doigts. Vérifier compilation et tous les tests sur SHA exact ; aucun résultat physique présumé.


- #85 / COURS-36–37 : appareil iPhone sans carnet et iPad local, hors réseau commun, Wi-Fi actif, permission réseau local autorisée ; jumelage avec codes différents/refus et oubli, reconnexion sans code au même carnet, autre carnet avec confirmation et ancienne file non redirigée ; captures manuelles/automatiques, coupure, redémarrage, ACK perdu, collision UUID/contenu, stockage plein, gestes Pencil/édition texte, ordre et réouverture, arrêt du mode cours et fermeture de l'éditeur, ancien chemin local et synchro iCloud indépendants. Vérifier sur appareils physiques Sideloadly, sans promettre réception arrière-plan. Tests existants et garde de livraison inchangés.

- RG-126 : ne pas tester uniquement des dessins rechargés ; vérifier les découpes successives dans la source du modèle, la révision par page, le raster visible, l'absence de réapparition et la réouverture finale. Vérifier geste réel et performance sur carnet dense.

- M02 : invalider anciennes/nouvelles empreintes, version exacte, aucune soumission GPU au repos, une commande en vol, éliminer caches invisibles et anciens résultats ; reconstruction canonique après gomme/undo/éviction, équivalence clair/sombre et Pencil physique. Aucun backend visible activé avant tests de parité.

- M03 : caches UI isolés, export transféré sans cache partagé, contrôles médias inchangés, annulation, menus iPad sur MainActor, mêmes seuils du cache de mesures. Les contrôles Metal 4 physiques ne sont pas remplacés par des assertions simulateur ; conserver tous les tests historiques et Swift 6 complet.

- M03.3 : caméra auto/manuelle, démarrage/stop rapide, changement d'autorisation, verrouillage/reprise, capture tardive, galerie ouverte/fermée, rotation/zoom/focus, nouvelle diapo après échec, déduplication et ACK. Vérifier que Vision reste hors MainActor et cadence inchangée.

- M04 : A/B rendu natif/Metal activé sur iPad compatible ; traits auto-recouverts, intersections, plusieurs marques, clair/sombre, transparence image, PDF et bords de tuiles, masques, gomme répétée et handoff, undo/redo, zoom/pinch, scroll rapide, arrière-plan et pression mémoire, budget plein. Vérifier aucune soumission au repos et aucune publication d'une révision ancienne. Capturer Power Profiler + GPU/CPU/RSS/p95 sur mêmes carnets, sans gain présumé. Repli natif et export inchangés.

- M05 : comparaison Normal/Metal après réouverture, plume seule sur page vierge, aperçu, dernier trait effacé, retour tardif GPU, images au premier plan, surligneur sur image/PDF/texte, masque partiel, undo/redo, couleur et alpha, zoom, mémoire/thermique, absence de drawable au repos. Vérifier sur appareil compatible le repli sans image obsolète, et mesurer énergie/latence. Pas d'activation par défaut.

- M06.1 : comparaison de traits opaques natif/Metal, ajouts séparés/chevauchants, pression/tilt, traits traversant une jointure et coords négatives, gomme/undo et dernier trait, cache saturé/repli, zoom ; mesurer coût CPU initial et incrémental. Aucun geste ne doit faire double travail GPU/CPU.

- M06 : tests de tuiles inchangées, ajout/suppression/undo, jointures, fallback exact, pool : aucune réutilisation avant dernier propriétaire/reçu GPU ; admission avant préparation, annulation et thermique avant soumission ; visibilité réelle, mémoire basse, mode économie, suspension et reprise. Comparaison A/B sur iPad réel, aucune activation par défaut si régression.

- RG-129 : iPad physique, ouvrir caméra simple puis cours local et déporté si applicable ; en Auto et manuel, tourner portrait → paysage → portrait plusieurs fois (aussi rapidement), vérifier aperçu/contours, déclencheur à droite/en bas, commandes, capture avant/après, aucune interruption ou perte de photo, galerie et fermeture. Réouvrir pour vérifier le coordinateur du nouvel aperçu. Le XCTest sur session inactive contrôle l'identité de la surface pendant relayout, pas le fonctionnement AVFoundation physique.

- M07 : admission GPU disponible pendant nextDrawable, aucune commande concurrente, annulation et revalidation après attente avant soumission, refus thermique/Pencil, aucune relance périodique ; vérifier que les deux admissions et leases sont rendues après erreur. Jointures 512px : plume horizontale/diagonale, masques, zoom et thème. Contrôler GPU réel et A/B selon PERFORMANCE_METAL.md ; pas de gain présumé.

- RG-130 : vérifier pixels du rendu réellement présenté, pas seulement la révision du dessin. Après coupe d'un trait plume au milieu, effacer séparément les fragments jusqu'au dernier, en partiel puis en objet, sans reprendre le stylo ; tester trou déjà gommé, traits fins/diagonaux/transformés, jointure de tuiles, changement d'outil, undo/redo, PDF/PNG et réouverture. Même masque local transformé dans les deux moteurs ; aucun raster natif périmé, aucune suppression d'un trait voisin ; profiler le coût sur iPad réel. Ne pas considérer les XCTest simulateur comme validation Metal physique.

- M08 : trait traversant plusieurs tuiles, masque transformé, découpe répétée RG-130, identité et pixels M07. Quota global de calques et mémoire, refus et repli visible, libération après fermeture et pression. Annuler pendant encodage avant commit, ne pas réutiliser allocator/texture avant feedback. Contrôler absence de calques Metal hors admissibilité, zéro polling, profil mémoire/thermique et parité A/B ; mesurer via Instruments.

- M08.3 : même empreinte masquée et sous-raster aligné RG-130 ; une préparation par trait. Démontage/remontage Metal : repli immédiatement disponible avant le reçu du nouveau montage. Relevés mémoire événementiels premier travail/fin d'activité, transitions et avertissements, aucune surveillance périodique.

- M09 : réexécuter M02/M04/M06, RG-123/126/130, mutations de couleur, masque, géométrie, graine et ordre. Vérifier aucune réutilisation pour un état opaque ou groupe de rendu ; sauvegarde, undo et export préservés.

- M10 : vérifier premier toucher clavier, changement de page et de taille, sélection native et IME, frappe et débordement sans perte, table/photo/caption restent interactifs, Terminé sur titre ne crée pas le carnet, choix paysage réel et nouvelle page identique, collage avec/sans permission et contenu après réouverture. Aucune régression des 119 tests M09.

- M10.1 : vérifier build-for-testing Swift 6 et découverte/exécution des quatre groupes ; maintenir les assertions de focus, orientation, collage et persistance M10.

- M10.2 : OBJ-11 confirmation et persistance, contenu texte/image/interne, fermeture de menu sans collage puis nouvelle destination, aucun focus capturé hors menu, pas de lecture anticipée du presse-papiers, sélection et saisie UITextView conservées. Tester autorisation et refus sur appareil.

- RG-131 : callback réel off-main, générations/zoom et pixels, document de dessin indépendant, création et réouverture de couvertures/cours/PDF, aucun trap d'isolation, aucune zone blanche ni réutilisation de calque périmé, libération à sortie de page. Repli SwiftUI si lecture de source impossible. RG-05 focus natif et style Titre persistant ; OBJ-11 reste bloquant.

- Validation 08/12 : les 143 tests du candidat RG-131, incluant OBJ-11 et RG-131, sont réussis. Rejouer la campagne intégrale sur main final et les contrôles isolés de rendu. Vérifications physiques et benchmarks toujours requis ; ne pas relâcher les critères de publication.

- RG-132/134 : sélection média sans déplacement de centre/taille/page/viewport ; drag trombone sans ressort, position persistée et bornes cohérentes ; collage/duplication et autres animations préservés.

- RG-133 : objectifs réels et clamp, zoom sans recréation de session, pincement annulé/terminé, pause jusqu'au retour device, aucune capture auto au zoom, progression cohérente, anti-doublon, rotation RG-129, file déportée et reconnexion. Vérifications physiques indispensables.

- RG-135 : vérifier bouton principal caméra déportée connecté/hors connexion, contraste texte/icône, thèmes, accessibilité et ouverture caméra, file durable intacte ; aucun changement global de teinte.

- RG-136 : sur iPad compatible Metal 4, même carnet dense (encre opaque, surligneur, page mixte, masques RG-130), scroller lentement/rapidement dans les deux sens, pendant décélération, traverser plusieurs pages, zoom/rotation et revenir. Aucune tuile blanche, flash, différence de couleur, épaisseur ou jointure, aucune régression gomme/undo/export. Contrôler identité des rasters et zéro acquisition de drawable pour le plan opaque seul ; aucun moteur de facteurs sur page sans marqueur ; comparer hitches, CPU/GPU, mémoire/énergie avant/après. Normal inchangé. XCTest ne valide pas le GPU physique.
- Volet IA (à implémenter) : persistance du volet en mode cours, alignement exact avec Pages, bouton fixe avant Diapos et notes, adaptation portrait/paysage/fenêtre réduite, quatre catégories, sélection de chacune des 2–4 photos d'une même page, navigation inverse par UUID, photo déplacée/supprimée/undo, retour toutes, ancienne note et chat conservés, export combiné toutes diapos en fin du carnet, texte modifiable intégral après réouverture et débordement, lecture seule et génération manquante sans coût implicite.

- CI-05 : vérifier 23 méthodes UI exactement une fois et toutes les méthodes encre découvertes, six groupes et aucun skip, maximum cinq méthodes UI par groupe ; mêmes assertions, capture, runtime et contrôle strict des résultats. Vérifier notamment création cours/accueil, testLectureNotebookAtCreation et RG-121 sur groupes distincts, journal simulateur en cas d'échec sans transformer un échec en succès. Mesurer temps total/minutes runners, contrôler la barrière de release du SHA exact.

- CI-06 : vérifier premier lancement (configuration réellement touchée puis disparue), accueil déjà configuré, relance dans testPersistenceAfterRelaunch et createExactNotebook ; le carnet réellement créé est toujours retrouvé après terminaison. Échec si ni accueil ni configuration touchable dans le budget, capture diagnostique, aucune relance ni navigation forcée. Vérifier intégralité des 145 XCTest et barrière IPA exacte.

- CI-06b : vérifier compilation des deux attentes isHittable via le helper de prédicat existant ; rejouer CI-06 intégralement, sans modification d'isolation ni des critères de succès.

- RG-137 : cours existant/nouveau avec IA auto activée/désactivée, volet présent sans toucher ; bord supérieur identique à Pages, bouton fixe juste avant Diapos et notes, portrait/paysage/largeur compacte ; pas de chevauchement ni interférence Pencil/clavier. Quatre catégories, texte intégral, anciennes notes, schéma et chat. Sélection de deux diapos sur une même page, navigation inverse, Toutes, suppression/réordre/undo ; positions d'origine inchangées. Génération réelle avec profil, transcription langue source, OCR intact, erreur/réponse partielle non destructive, aucun appel en ouvrant les onglets. Compiler une ou plusieurs catégories pour toutes les diapos, y compris filtre actif ; vérifier texte complet, Unicode, plusieurs pages, réouverture et modification clavier, absence de contenu signalée, annulation et stockage indisponible, lecture seule. Format 5 ancien lisible et format 6 protégé ; vérifier appareils synchronisés avant utilisation. Rejouer RG-136 et les tests existants.

- RG-137a : une seule définition de hasLectureMode, dans EditorPageCommands ; mode cours actif selon lectureTemplate, non selon la page consultée. Vérifier l'ensemble des scénarios RG-137 et la compilation avant publication.

- RG-137b : vérifier ouverture initiale en cours, fermeture croix/bouton fixe, retour de la largeur du canvas, changement de page sans réouverture, réouverture manuelle, arrêt/redémarrage du cours. Après sélection d'une photo physique ou navigation depuis une carte, toucher page blanche, zone de notes, marge, autre page : filtre Toutes et disparition du surlignage ; autre photo : nouveau filtre. Vérifier bouton Toutes, écriture/effacement, sélection d'objets, zoom/scroll, chat, compilation et absence de requête IA au filtrage/fermeture. Test UI étendu sans nouveau shard ni suppression d'assertions antérieures hors comportement remplacé.

- RG-137c : depuis filtre par carte ou photo physique, toucher marge/notes une fois → Toutes avec volet encore visible, deuxième toucher → fermeture, troisième toucher → reste fermé. Si Toutes dès le départ, premier toucher extérieur ferme. Toucher une autre photo, légende, poignée/menu de sélection, bouton Toutes, scroll/zoom, écriture et lasso ne doit pas sauter deux états. Réouverture fixe/croix, changement de page, entrée/sortie de cours. Contrôler les deux chemins UIKit et SelectionLayer, les outils de texte et l'encre sur iPad. Rejouer aussi testCreateExactPortraitLectureNotebook inchangé (échec de stabilisation RG-137b).

- CI-07 : rejouer les parcours exacts portrait cours / paysage libre et tous les appels à selectCreationOption ; les styles, police, couleur, orientation, type de carnet, nombre de diapos et propriétés après relance restent exigés. Vérifier que les défilements ciblent la colonne utile, trois échantillons stables avant sélection ; budget 90 s, max 12 gestes. Rejouer aussi les transitions RG-137c sans modification du test IA.

- CI-08 : test IA initialise le réglage Dessiner avec le doigt à off via l'interface, puis vérifie filtre → Toutes → fermeture par deux taps réels, capture si premier tap échoue. Rejouer aussi ANN-01 dessin au doigt, annulation/rétablissement et RG121 ajout de pages, déplacement 3→2, maintien page 4 active. Le choix du mode d'entrée dans le test ne change pas les réglages de production ni les règles de geste ; contrôle physique avec Pencil et doigt requis.

- Horizons 2026 + CI-08 : rejouer AUTO-21/22, ACC-14/15, COU-04, PAG-07/08/09 et testHorizonsCollectionGallery, ainsi que l'intégralité de RG-137c/CI-08. Vérifier création et réouverture des carnets avec anciens/nouveaux styles et couleurs, compatibilité des dossiers (forme facultative), lisibilité claire/foncée des glyphes, export PDF, palettes, et contrôle physique du rendu (notamment Risographie et Boîte). Aucun test ni gate de publication retiré ; campagne complète du nouveau SHA obligatoire.

- RG-138 : Risographie en vignette, couverture pleine page et PDF à fort zoom, aucun point sur la marge papier, dernière colonne conservée, grain et titre inchangés. Boîte dans fiche dossier : espace ≥ 12 pt avant le champ nom ; vérifier les autres formes, clavier, portrait/paysage, couleur claire/foncée, sauvegarde et affichage bibliothèque. Rejouer collection et RG-137c/CI-08 intégralement.
- RG-139 : une diapo ou un objet déjà dans la page ne doit pas augmenter sa hauteur en ajoutant une marge générique ; le modèle et la vue partagent la règle de débordement. En éditeur, papier, overlays et toile ont la même hauteur logique, y compris si une ancienne annotation prolonge la page. Contrôler 4:3 × 4, les autres configurations, zoom, gomme, lasso et export ; aucune translation des anciens traits.

- RTI-A1 : en mode Metal, page vide/encre opaque/zoom sans raster régional ; premier marqueur et masque déclenchent la composition, dernier marqueur effacé conserve le plan jusqu'au handoff natif exact ; aucun trait fantôme (RG-91/130). Vérifier même position, largeur, pression, queue, forme, réouverture et export des longs traits GPen T dans les deux moteurs. Mesurer préparation CPU, temps de frame et énergie sur iPad.

- RTI-02 : sur appareil compatible, confirmer texture R8 privée sans readback en production, une seule commande GPU en vol, aucun travail sur pointe immobile, ancienne queue effacée, préfixe et tuiles non touchées inchangés, annulation/reset rejettent tout reçu tardif, budget saturé impose le repli complet. Avant raccordement au rendu visible : comparer les cinq mines, points isolés, longues plumes, angles, pression/tilt, formes, marqueur à recouvrement, zoom et repère RG-139, clair/sombre et couleur ; filmer la levée, vérifier ni flash ni double rendu. Aucun format ni seuil historique modifié.

- RTI-03 : comparer les pixels synthétiques append/rebuild, ordre source-over et source R8 colorisée, cache immuable et lease conservé après reset, budget plein, suppression et réordre, scènes de zoom, index signé, annulation pendant les lots. Sur iPad : densité 10/100/500 pages, scroll et visibilité, zéro travail sur révision intacte, frontière de tuiles, anciens traits/textures, masques RG-130 et géométrie RG-139. Avant activation, vérifier fournisseur de couches exactes, parité avec PencilKit, handoff RTI-02, ordre encre/images/surlignage et présentation. Comparer CPU/GPU/mémoire/énergie sans réduction de qualité.

- RTI-02 activation : vérifier que les stylos bille/plume/pinceau en mode Metal sur appareil compatible empruntent réellement le calque, que Normal ne crée ni session, pipeline, texture, drawable ou worker RTI-02, et que désactivation puis réouverture revient à Normal. Premier contact à froid/chaud, traits rapides/lents, point, angles, pression/tilt, couleurs, grands gestes franchissant la marge et swap de crop, pas de changement de repère RG-139. Page native et page composée (images devant, surligneur au-dessus), thème clair/sombre, zoom, annulation, forme maintenue, ligne contrainte, pointillés/gribouillage, mémoire/thermique/fond, détachement et geste suivant. Après double reçu, pas de reconstruction PKStrokePath ni raster par frame ; zéro travail au repos hors éventuel handoff unique. À la levée, comparer au trait canonique, reçu exact et échéance unique, aucun trait fantôme ou double flash, aucune régression RG-91/130/136. Aucun test GPU synthétique ne constitue une mesure de parité physique.

- RG-140 : sur iPad compatible comparer l'ancienne version, la nouvelle et Normal sur diagonales fines, petits cercles, boucles rapides, angles, pression variable, plume large, points isolés, zoom et franchissement de tuile ; filmer l'aperçu et la levée, vérifier position et épaisseur. Contrôler 60/120 Hz et profils Performance/Équilibré/Autonomie, mode économie d'énergie OS, repli et absence de travail immobile. Mesurer intervalle de présentation réel, latence, GPU/CPU et énergie ; ne pas assimiler préférence CADisplayLink à cadence obtenue. Aucune parité PencilKit déclarée sans mesure.

- RTI-03/04/05 activation : sur iPad compatible comparer encre seule et page composée (images devant, marques clair/sombre), ouverture, levée rapide et répétée, undo/redo, réordre, fragments, zoom, scroll, changement de page, pression mémoire et retour Normal. Vérifier la révision exacte avant masquage natif, que seuls les suffixes/tuiles sales sont chargés, qu'aucun trait ne manque à la frontière ni après gomme. Comparer fusion active + facteur commis et gomme partielle avec référence, lasso libre/rectangle, sélection et transformations. Mesurer coût raster CPU restant, cache, drawable, fréquence et énergie ; flash clair toujours à confirmer.

- RTI-05 : masque R8 gris avec intérieur 255, extérieur 0, bords antialiasés ; la passe destination-out utilise le canal rouge, et les tuiles de surlignage non touchées gardent leur clé. Handoff à la levée : reçu exact, redraw unique à 250 ms si absent, aucun retrait aveugle ; contact suivant, détachement et repère libèrent la session. Mesurer flash et double contour.

- RTI-05 géométrie : comparer lasso Metal/Normal sur points, intersections, épaisseur seule, contours concaves, auto-intersections, tangences, traits transformés, petites demandes et objets mixtes ; vérifier annulation pendant feedback et changement de révision. Masques persistants : trous, winding, sous-chemins non fermés, rotations, contours de tuile, trait sur trait, undo/reload et RG-130. Vérifier pixels et coût sur iPad ; surligneur masqué reste référence CPU.

- RTI-05 : budget d'aplatissement borné même pour les courbes hors tuile ; révision de page et réglage contrôlés à la réception du lasso. Comparaison GPU/CPU sur appareil (testRTI05MetalLassoMatchesReference), trou orienté dans masque de trait et conservation des pixels dessous.

- RTI-02/03 : alignement sous-tuiles 256→512 (repère signé, zoom non entier, frontières), transfert du dernier échantillon de levée et dernière span, contacts rapides, annulation pendant feedback, page hors écran, pression, échelle changée, gribouillage/pointillés, masques et retour Normal. Vérifier absence de raster du trait dans le fournisseur cache et leases après reset ; repli visible encore préparé. Comparer pixels et flash sur appareil.

- RG-141 : première écriture sur page vide, page simple avec base GPU affichée, page composée avec surlignage/objets devant ; au moins quatre levées rapprochées avant feedback, rejet de cinquième si saturation, masque/undo/zoom/rotation/scroll/interruption. Vérifier aucune préparation du secours sur ajout admissible, ancien drawable et overlays conservés jusqu'au double reçu exact, retrait atomique sans animation, pas de stale frame. Provoquer refus de budget/échec de cache, vérifier repli canonique, pas de retry en boucle ; filmer à haute cadence le flash clair/foncé et mesurer coût des drawables. Contrôler Normal et réouverture.

- RTI-05/06/07 : gomme partielle directe path GPU et fallback R8, trous orientés, masques persistants opaque/marqueur, superpositions, gommes objet/partielle et annulation RG-91/130 ; passage natif/composé sans reconstruire le cache si révision exacte. Comparer Multiply/Screen papier clair/sombre et objet devant, marqueur actif, deux gestes superposés, facteur GPU et référence, budget de drawable recadré. Zoom aller-retour <500 ms, zoom continu, rotation, pan, changement réel de dessin/repère, priorité viewport, ancien niveau jamais utilisé pour révision différente ; vérifier cache et repli sous pression. Miniatures : tuiles signées, zones transparentes, pixels aux frontières, page riche et sélection active, changement de contenu pendant le feedback, suppression et réorganisation, fermeture volet, défilement, délai 2 s, mode Normal/export inchangés. Mesurer nombre de passes, allocations et énergie sur iPad ; pas de résultat physique à ce stade.

- RG-142 : ouvrir/fermer Pages après écriture réelle, avec PDF, pages denses/hautes, marqueurs et mode Normal/Metal ; vérifier absence de crash et mémoire, miniatures exactes, navigation et réordre. Sur iPad Metal, tester le réducteur linéaire, puis stylet lent/rapide, continuité, latence, FPS, levée et pauses ; comparer au Normal et ne réactiver le réducteur de production qu'après validation physique. Sans crash log, cause non démontrée.

- RG-143 : vérifier écran LCD/OLED avec bandes de rafraîchissement, thème constant et texte modifié, pointeur, passage bref, zoom/pause/reprise, veille interne, photo manuelle et caméra ponctuelle. À 1 Hz, une observation isolée ne déclenche jamais ; une perte de cadre invalide le candidat, seule une photo réussie actualise la référence. Vérifier les tests AUTO-07 et COURS-01–05.

- RG-144 : écran éloigné, verrou persistant et perte temporaire, toucher nouvelle cible, mouvement, exposition 50/60/Auto et repli ISO, sortie/pause, prise manuelle et en veille ; comparer les vrais clichés et autonomie. Le mode ponctuel reste intact.

- RG-145 : tester quatre côtés, quatre coins, loupe, bord incliné, limites et croisement, orientation iPhone/iPad, Auto depuis original sur diapo lointaine et décor, ambiguïté et annulation, échec rendu, conservation du texte édité, notes, encre et position du cadre. Vérifier COURS-27/RG-93.

- RG-146 : masque personne, identité incertaine, amélioration sans perte de couverture, reprises bornées, changement pendant photo, arrêt/veille, échec disque, reprise du même carnet et refus d'une autre destination, ACK, pas de duplication ni modification des notes. Vérifier source et cadre, photo partielle signalée ; test physique requis.

- RG-147 : vérifier identité logique stable / médias immuables, ACK par révision et base attendue, repli sans écrasement, fusion concurrente texte/notes/géométrie, copie aplatie, archives et sauvegardes contenant chaque original, protection des anciens lecteurs, détection à 1 Hz, sonde bornée et désactivée en économie/chauffe, profil d’exposition réel EXIF. CI exacte et mesures physiques indispensables.

- RG-148 : preuve contenu et géométrie réellement détectée, jamais crop prédit seul ; vérification portrait/paysage et écran lointain ; bandes multiscales, pixels masqués exclus, déduplication historique seulement images utilisables et OCR concordant ; recherche contours 4/6 s en cible stable et 1 s en secours, signature à 1 Hz. Fusion verrouillée : preuve identité/alignement, couverture, raccord, conservation des fichiers, échec -> vue séparée ; copier tous les médias avec nouveaux UUID, clipboard v2 seulement si révision. Verrou v7 par défaut et gates stables impératifs.

- RG-149 : compilation Release et build-for-testing Swift 6 de LectureCameraView ; conserver ordre des modificateurs, démarrage unique, pause/reprise, veille, changement de destination, galerie, fin du cours et reprise des brouillons.

- RG-150 / RG-154 : toute propriété ajoutée à `SlidePhoto` doit figurer dans son `CodingKeys` manuel, lecture tolérante et écriture seulement si présente ; rejouer `testRG150CaptureMetadataSurvivesSaveAndOldFilesStayReadable` et RG-27 (ordre des photos après réouverture).
- RG-151 : apparence du fond, du flou de photo et du compagnon identique ; animations d'ambiance coupées en économie d'énergie, Réduire les animations ou pendant un geste ; Metal 60 i/s en Endurance, 120 sinon.
- RG-152 : jamais de photo pour une personne devant une diapo déjà prise, ni pour des bandes ou un écran noir ; une diapo masquée = secours immédiat, remplacé seulement sur preuve du masque, budget et délais respectés ; une seule prise en vol ; un échec ne marque rien comme pris ; changement de destination = moteur réinitialisé. Scénarios AUTO-23 obligatoires, mesures de sensibilité AUTO-07.
- RG-153 : veille sans minuterie périodique ; aperçu désactivé et capteur ralenti seulement écran assombri ; cadence d'origine rendue à l'arrêt (capture ponctuelle fluide ensuite) ; reprise après interruption / erreur d'exécution ; verrouillage auto coupé pendant tout le cours et rendu à la sortie.
- RG-155 à RG-168 (14/12/2026) : volet IA fermé au démarrage du cours ; toucher hors du volet des pages le ferme (pas un défilement) ; diapo suivante à la suite de la dernière diapo même après ajout de pages ; iPhone : photos d'un autre carnet gardées à part, jamais envoyées ailleurs sans action, oubli d'un seul côté → rejumelage ; aucun indice de pixel hors limites ; pas de rectangle blanc du fluo en Metal (repli toujours fusionné) ; cercle de survol jamais au point d'avant le contact ; objet lâché au centre d'un cadre libre inséré, jamais sur un bord, un cadre plein ou au redimensionnement ; second doigt = défilement pendant un maintien ; repères page affichée / cochée ; Supprimer en bas des menus ; dossier maintenu sans sélection, carnet maintenu = sélection ; Réglages dans les dossiers.
- RG-169 à RG-171 (14/12/2026) : photos en attente d'un carnet supprimé jamais perdues (état affiché, Envoyer / Garder dans Fichiers / Supprimer, champs de protocole optionnels compatibles avec les anciennes versions, XCTest RG-169) ; markdown IA mis en forme sans perdre un mot ni toucher « a*b », « snake_case », « 5$ », « #include » (AUTO-27) ; ouvrir/fermer un volet ou tourner l'iPad garde la ligne lue et le zoom relatif (AUTO-28).
- RG-172/173 (14/12/2026) : volet des pages qui défile depuis un aperçu, réordonnancement par maintien toujours possible (UI testRG121) ; zone de texte ou notes de l'IA : aucun saut à la désélection, coin = texte compris, côté = texte de même taille, A− / A+ bornés 6–72 pt, A+ près du bas garde la taille en remontant la zone, *Poser les notes dans la page* sélectionne la zone (AUTO-29, XCTest RG-173).
- RG-174/175 (14/12/2026) : moteur Metal 4, fluo + photos + défilement + volet IA pendant 10 min sans plantage (rappel de libération hors acteur, garde de sources AUTO-31) ; paume posée sur une diapo pendant l'écriture, le surlignage ou la gomme au Pencil : la diapo ne bouge jamais et aucun menu Coller ne s'ouvre ; après avoir levé le Pencil ~1 s, maintenir une diapo au doigt la déplace toujours (RG-163, AUTO-30).
- RG-176/177 (15/12/2026) : texte de l'IA posé dans la page = texte normal (pas de `**`, pas de fond), modifiable avec l'outil Texte ; bouton 📝 qui retrouve et retire la zone (ancienne ou nouvelle) ; régénération des notes qui garde une zone modifiée ; ancienne zone convertie au toucher sans perte de mot. Page de cours : zone de texte jusqu'à 4 pt du bord (pose, ✥, ↔, ↕, A+, sélection objet) sans saut au relâcher ; page ordinaire et anciennes zones non touchées : marges d'avant (XCTest RG-176, RG-177, AUTO-32).
- RG-178 (15/12/2026) : mode diapo portrait, notes au clavier : une ligne plus longue que la zone en L reste à droite de la diapo puis dessous, jamais par-dessus, pendant et après la frappe (XCTest RG-178).

- IA #87 : conserver OCR complet dans les prompts diapo, clés JSON, `Idée :`, limites de reconstruction et parseur flashcards ; transcription en langue source, réponses selon réglages ; auto Gemini sur modèles texte/vision vérifiés, catalogue ou compteur local ne prouve pas Free Tier. Aucune escalade payante ni transmission automatique à un autre fournisseur. Contrôles sur corpus varié et clé autorisée, vérifier coût et qualité, CI iOS complète. Ne pas assimiler contrats XCTest et exactitude du modèle.
