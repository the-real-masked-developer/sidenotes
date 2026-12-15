# Produit : vision, exigences, préférences

> Mémoire commune Claude + ChatGPT. Mettre à jour dès qu'une préférence est exprimée ou une maquette validée.

## Vision
Un **cahier de prise de notes** façon GoodNotes, pensé pour les cours avec diapos projetées. On photographie la diapo, et elle arrive **sur la page**, recadrée, avec son texte retapé et des **notes en marge** écrites par l'IA. On écrit par-dessus au stylet, on révise avec des flashcards, et tout est synchronisé entre l'iPhone et l'iPad.

## L'utilisateur
- Étudiant (cours de médecine/biologie en **anglais** vus jusqu'ici : oncologie, carcinogenèse). Il veut des notes **en français** par défaut.
- iPhone + iPad, **PC Windows**, **pas de Mac**. Compte Apple gratuit (signature 7 jours) ; distribution gratuite exclusivement via Sideloadly sur PC Windows, sans abonnement développeur payant.
- Utilise **Goodnotes** pour centraliser ses cours : export « Goodnotes (bêta) » validé comme cible, PDF avec aperçu. Ancienne fonction « nouvelles pages » refusée le 03/12/2026.
- App **personnelle**, partage avec les amis via IPA de GitHub Releases, chacun signant avec son compte Apple dans Sideloadly ; pas de publication App Store demandée.

## Exigences (par ordre d'importance)
1. **Aucune perte de données** : bibliothèque hors de l'app (iCloud Drive), corbeille, sauvegardes, réinstallation transparente, sessions simultanées iPhone/iPad fusionnées.
2. **Aucune perte d'information** : ne jamais ignorer du texte de la diapo (les étiquettes de schéma sont conservées, éventuellement masquées à l'affichage).
3. **Précis, performant, rapide, simple**.
4. **Ergonomie GoodNotes** : pages qui défilent, outils en haut, stylo/surligneur/gomme/lasso/texte, formes, redimensionnement au lasso **sans changer l'épaisseur des traits**.
5. **Interface moderne, plate et « verre »** (Liquid Glass), **ultra intuitive et minimaliste**, **animations légères partout**.
6. **Gratuit d'abord** : IA Gemini gratuite par défaut ; chaque option payante annonce son coût.
7. Tout doit rester **aéré et bien organisé**, même quand les notes IA sont longues.

## Préférences validées
- Photo de diapo : **pré-rognée**, posée automatiquement **à la suite** (une diapo par page, en haut, pleine largeur), texte affichable ou masquable, redimensionnable.
- Notes en marge automatiques après chaque photo : **complément d'information, réexplication pédagogique, schéma expliqué, correction**. Une seule requête IA par photo. Sur la page : l'essentiel (2 à 4 puces) ; le détail dans la fiche.
- Schéma détecté : **schéma refait à neuf avec le même texte** et/ou **explication pédagogique détaillée** (par défaut : les deux), au lieu de la liste brute des étiquettes.
- Papiers : blanc, granuleux, crème × vierge, ligné, quadrillé, pointillé ; couverture optionnelle.
- Dossiers avec **icône personnalisable au centre** (symbole ou emoji).
- Flash **désactivé par défaut**.
- Flashcards générées par l'IA, avec choix du nombre et des consignes.
- Sélecteur de modèles d'IA **à jour** (liste récupérée chez les fournisseurs).
- Couleurs **modernes et harmonieuses** (tendances 2026 : calmes, naturelles, encres profondes) ; palettes personnelles.
- Épaisseurs : 1er toucher = choisir, 2e toucher = **curseur visible en biseau**, valeur mémorisée par bouton.
- Rien ne doit « traverser » les barres d'outils : elles sont touchables à tout moment.
- Sur iPhone, pouvoir défiler au doigt sans écrire (outil ✋ Naviguer).
- README **pédagogique** et toujours à jour, avec maquettes.

## Identité visuelle
- 01/12/2026 : nom **Sidenotes** conservé ; signature de marque officielle **« Make knowledge yours. »**, choisie par l'utilisateur à la place de « From slides to knowledge. ». Aucun changement du logo, des couleurs ni de l'identité technique.
- Historique des propositions et recherches : [DESIGN_TRENDS.md](DESIGN_TRENDS.md). Références exploratoires dans `docs/design/references/`, à distinguer des fichiers approuvés dans `docs/design/approved/`. Toujours présenter une maquette HTML/CSS interactive avant une modification graphique significative.
- 01/12/2026 : géométrie Knowledge Flow originale, trois palettes lavande exactes, finition verre ; **Lavande par défaut** (demande explicite), Prune et Porcelaine alternatives. Thèmes système, clair et sombre indépendants du choix de l'icône. Référence approuvée : `docs/design/approved/knowledge-flow-appearance.html` et `knowledge-flow-palettes.json` dans le même dossier. Toujours proposer une maquette HTML/CSS avant changement de design. Pas de changement de couleurs d'encre ni des papiers.

## Maquettes
- `docs/images/*.png` : maquettes HTML fidèles (bibliothèque, caméra, carnet, lasso, IA, flashcards, bannière). **Pas encore validées sur appareil**, à remplacer par de vraies captures.

- 03/12/2026 — GPen T : moteur indépendant de Claude, choix des trois moteurs, faible latence visée, cinq mines réglables, bille/plume/pinceau, stabilisation, formes au maintien avec retour haptique, gribouillage sur encre/surligneur/formes, un objet par trait, surligneur rond uniforme dont les passages successifs s'additionnent, préservation de la couleur du stylo. Lasso commun au moindre contact d'un objet. Demande confirmée ; résultat à valider sur iPad.

- 03/12/2026 — #36 : retour confirmé GPen T, taille du curseur fidèle au trait, pas d'amincissement global à la levée, taille 1 visible, maximum proportionné, lissage et fluidité comparables à Goodnotes ; tests de régression et validation sur appareil obligatoires. Procreate : référence de séparation pression/lissage/extrémités.

- #40 — 18 demandes de suivi confirmées après validation enthousiaste de GPen T (voir issue #40). Retirer le moteur historique actif, maintenir Natif et GPen T, préserver les anciens dessins. Quatre mines, plafond très grand jusqu'à environ demi-page, plume sans pâté, surligneur stable sous encre au-dessus images et opacité réglable. Gestes et objets, volet, onglets, palettes, animations et marges : voir issue. Aucune maquette encore approuvée pour ces changements.

- #40 complément : poursuite des modifications validée. Nouvelle règle explicite du surligneur (remplace l'ancienne) : même geste sans lever = opacité uniforme, gestes distincts = cumul. Triangles, carrés et rectangles reconnus et corrigés au maintien ; lignes et cercles préservés.

- 04/12/2026 — #42 : autonomie et faible consommation sont une priorité explicite ; réduire le travail inutile au repos et pendant les cours, sans sacrifier GPen T, qualité OCR, rendu validé ou protection des données. Audit statique et propositions dans ENERGY_AUDIT.md ; aucun objectif chiffré d'autonomie validé ni mesuré.

- #42 — politique de sauvegarde hybride validée : lot de 30 opérations ou 10 s pour la persistance de l'encre/objets, sécurisation lors du changement de scène, archive complète après 2 min ou arrière-plan si modifié ; aucune dégradation de la fiabilité, clavier/tableaux rapides conservés. Les gains sont à mesurer sur appareil.

- 04/12/2026 — #44 : volet Pages collé à la barre fixe contenant son bouton, indépendamment de la barre flottante ; plume GPen T : éliminer pâtés aux angles aigus (2, 9, 12 pt) sans changer courbes ; afficher curseur de survol Pencil pour bille, plume, pinceau, surligneur et gomme, taille à l'échelle, aucun tracé au survol. Matériel compatible requis. Maquette de principe présentée.

- #44 complément confirmé : fort pincement dézoom puis zoom sur la couverture ne doit jamais agrandir ou rogner son contenu indépendamment de la page ; préserver le format, netteté PDF et fluidité du pincement.

- #44 — Préférence validée : curseur plein, sans bordure, couleur de l'outil active, gomme gris translucide.


- 04/12/2026 — Volet Pages : jonction 0 pt avec le bas de la barre fixe, responsive, sans dépendance à la barre flottante.

- 04/12/2026 — Retours v1.0.125 (#46) : voir les dix exigences R125-01 à R125-10. Aucun ajout automatique pendant dézoom ; déplacement des pages sélectionnées ensemble ; surligneur sous texte clavier ; images nouvelles devant le texte mais ordre modifiable ; mini-barre toujours accessible ; lasso Pencil avec exception à préciser sur pages clavier ; opacité accessible ; curseur fidèle au début de trait et sans scintillement ; couverture stable au zoom. Les autres comportements validés restent inchangés.

- 04/12/2026 — Compléments #46 : 40 % d'opacité du surligneur par défaut ; texte clavier et manuscrit protégés, surlignage visible sur les images et à travers les PNG transparents, alpha respecté sans double cumul ; polices Apple disponibles dans les trois contextes (texte libre, clavier, titre carnet) ; nouveaux styles/étiquettes 2026+ sans retirer les anciens ; sélecteur Fichiers fonctionnel sur tous les points d'entrée et préservation des dossiers existants.

- 04/12/2026 — #46 : 40 % est la valeur initiale, les choix personnalisés sont conservés ; lasso au stylet par défaut avec option doigt uniquement pages clavier du carnet. Images libres nouvelles devant clavier/encre, anciennes au plan historique, commandes d'ordre franchissant les plans ; composition source-atop par image, alpha PNG conservé. Nouvelles couvertures et étiquettes facultatives : Folio, Orbital, Facettes, Trame ; Crochets, Index, Découpe, Verre dépoli (candidats après maquette HTML, validation visuelle requise). Catalogue de familles iOS locales, recherche, repli système sans effacer l'identifiant de police.

- 04/12/2026 — Collection Studio (#46), maquette approuvée dans son périmètre : couvertures Édition, Silence, Colophon, Intervalle ; étiquettes Cartouche (5 px d'arrondi à la taille de référence 190 px), Pastille fine. Direction papeterie sobre, élégante, contemporaine et distincte des six styles historiques conservés. Les autres choix Studio (Relief/Marge, Filet/Gaufrage/Index/Colophon-étiquette) ne sont pas retenus ; première collection Folio/Orbital/Facettes/Trame et Crochets/Index/Découpe/Verre dépoli refusée. Cette décision remplace uniquement les propositions de personnalisation précédentes.

- 05/12/2026 — #52 (confirmé) : le surligneur est au premier plan sur tous les objets, texte et encre ; Multiply clair et Screen sombre validés. Remplace les règles antérieures d'ordre du surligneur, sans modifier l'ordre des objets entre eux, la couleur/opacité des traits ni les annotations. Supprimer l'ancien code de composition, mais conserver le décodage des traits existants. Gomme à cercle vide, fine bordure, effacement en direct et diamètre exact ; investiguer l'offset en mode cours. Courbe de pression réglable demandée, maquette à valider avant implémentation.

- #55 E01 (05/12/2026, exigence confirmée) : 10 min OU 500 modifications d'objets validées ; enregistrement aux fermetures d'onglet et transitions critiques, anticipation batterie <=5 % hors charge, arrêt si notification reçue. Priorité aux données ; pas de garantie sur extinction brutale. Archives 10 min après persistance dirty, deux générations. Clavier/tableaux rapides conservés.

- #55 : courbe de pression lisse monotone, reset vers défaut global dans le carnet et linéaire usine dans Réglages. Livraison du lot courant puis reste du ticket.

- 05/12/2026 — #55, décisions utilisateur révisées : blocs de notes indépendants en L par emplacement (portrait), aucune propagation de texte entre blocs/pages, paysage et cadres de diapos inchangés. B05 : commande générale par carnet fond + bordures, réglages indépendants par carnet/bloc, appui long sur le bloc. A04 : maintien haptique puis déplacement des photos/images/diapos en cours et mode normal, appui simple pour les commandes, conserver sélection puis déplacement et lasso. D07 : texte des schémas OFF par défaut, OCR conservé. E01/E02 : cycle logique unique toutes les 20 min dans tous les profils, aucun seuil 500 ni seconde minuterie d'archive, événements critiques et sauvegardes manuelles indépendantes. E03 : profils manuels et mesures physiques. Remplace les décisions antérieures incompatibles. Livraison unique des lots restants après CI globale ; PR #56 déjà fusionnée avant cette consigne.

- Dernière confirmation : réalisation continue de l'ensemble des exigences restantes sur PR #57 ; les commits intermédiaires ne constituent pas des lots à livrer ou à valider séparément. Une seule CI de livraison sur le candidat complet, sans supprimer les tests existants ; aucune publication intermédiaire volontaire.

- 05/12/2026 — retour v1.0.189 : utilisateur ne peut pas créer un carnet ; formulaire de création doit avoir **un seul interrupteur « Afficher bordures et fonds des notes »**, pas les deux interrupteurs fond/bordure séparés. Appliquer également à la feuille Mode cours partagée ; préserver les réglages fins par bloc et les préférences enregistrées, sans modifier la géométrie.

- 05/12 — tests de création exigés : après résolution RG-64 isolée, parcours Cours avec diapos / portrait / 2 diapos / sans titre / Minimal / Carte / New York / Ligné / Blanc / portrait ; autre parcours Carnet libre / Sauge / Classique / Pastille / SF Pro / Quadrillé / Blanc / paysage. Ne pas relancer les tests sans rapport pour cette correction.

- **05/12/2026 — #59, retours iPad après correctif RG-66 (confirmés)** : 16 exigences numérotées R01–R16 dans https://github.com/the-real-masked-developer/slidenotes/issues/59. GPen T seul pour les nouveaux gestes (remplace le maintien de Natif de #40), gomme partielle durable, déplacement de pages stable, police/taille choisies par carnet prioritaires, gribouillage facilité, tableau sans changement d'outil et déplaçable au maintien, pas de palette générique sur image/tableau. Barre fixe : Pages, disquette, loupe à gauche ; Cours et Photo à droite, Photo en extrémité. Coller seulement au maintien sur page. Sélection à deux doigts bibliothèque et volet Pages ; corbeille animée comme cible de dépôt des carnets et dossiers. Maquette à valider avant réagencement ; préserver restaurabilité des dossiers et contenus.

- #59 — Précision utilisateur : Tableau et Galerie appartiennent au groupe central défilant, y compris en largeur compacte (ne pas les reléguer dans les options). Groupe gauche fixe : Pages, Sauvegarder (disquette), Rechercher. Groupe droit fixe : Cours puis Photo, à l'extrémité. Préserver les autres commandes ; le volet Pages reste joint au chrome fixe.

- #59 : maquette V2 validée explicitement ; implémenter toutes les demandes. Aucun changement de thème ni de barre flottante demandé.


- 08/12/2026 — Préférence durable confirmée pour les performances : rechercher la meilleure économie d'énergie tout en conservant une fluidité optimale ; préserver la qualité visuelle, la fidélité de l'encre, l'intégrité des données et les comportements approuvés. Priorité au travail évité plutôt qu'à un usage permanent des ressources graphiques. Étape 2 (optimisation du rendu) prioritaire.


- 08/12/2026 — RG-119–123, retours iPad confirmés : le papier ne change que sur la page ciblée ; revenir d'une page clavier à une page normale restaure le dernier outil normal ; réordre dans le volet sans gel, y compris troisième page déplacée alors que quatrième active ; toute action de page cible le centre de l'espace entre le bas de la barre principale et le bas de l'écran ; gomme partielle efficace à chaque passage. Ne pas neutraliser les gestes clavier natifs de sélection.


- 08/12/2026 — #85 confirmé par l'utilisateur : remplacer le transport du mode cours « Je photographie seulement / J'écris, les diapos arrivent » par la capture directe, sans carnet sur l'iPhone, sans bibliothèque partagée ni réseau commun. UX : caméra déportée prioritaire dans Mode photo, jumelage explicite unique puis reconnexion automatique au même carnet, affichage de la destination et des envois confirmés ; capture continue même hors connexion avec file durable, reprise et déduplication. L'iPad conserve la disposition et le traitement des diapos et ne doit pas quitter la page pendant l'écriture. Préserver la caméra locale, les modèles de cours et la synchro de bibliothèque facultative. Le mode Mac historique de demande ponctuelle reste hors périmètre.


### 08/12/2026 — Retours photo et gomme
Gomme partielle répétée sur plume encore en échec après RG-123. Capture : reconnexion automatique après verrouillage indépendant, réessai manuel et liste appareils depuis caméra de cours ; contraste segments et destination, fond modal opaque, Auto, bouton validation en haut à droite, déclencheur centré portrait / droite iPad paysage, Sélection absente hors cours. Configuration commune carnet/création, accueil raccourci de jumelage vers carnet existant. Nom et icône explicites. Préserver données, cadres et file durable.


- 08/12/2026 — Metal 4 souhaité, architecture moderne maintenable et modulable, économie énergétique maximale à fluidité et fidélité conservées. Migrer les composants, puis composition incrémentale, ressources GPU, planification événementielle et activité minimale. Branche temporaire explicitement autorisée ; pas de publication ou fusion demandée.

- 08/12/2026 — M05 : implémenter moteur d'encre, masquage, compositor unifié, présentation Metal directe, gestion centralisée ressources GPU et ordonnanceur global ; option expérimentale normal/Metal explicitement demandée. Préserver les plans visuels, carnets et repli natif.

- 08/12/2026 — M06 : corriger les huit points du ticket #61 (7519929789), Energy First : raster et présentation régionaux, drawable hors main, annulation, pool, budgets adaptatifs, éviter double travail, ordonnanceur global. Normal par défaut et option expérimentale conservés.

- 08/12/2026 — RG-129 : l'utilisateur constate un quasi-gel de l'interface en tournant l'iPad de portrait à paysage en mode photo. Exigence : rotation fluide dans les modes photo classique et cours, aperçu vidéo et contrôles réactifs, déclencheur à droite en paysage et en bas en portrait, aucune perte de photo ni redémarrage de session imposé.

- 08/12/2026 — M08 : demande d'amélioration du coût PencilKit sur thread principal, des calques graphiques, de l'encodage GPU et de la mémoire réelle. Préserver RG-130, qualité, format, interactions et Normal par défaut ; comparer sur iPad réel.

- 08/12/2026 — L'utilisateur autorise explicitement la fusion de toute la refonte et la release après validation. Candidat RG-131 intégralement vert sur simulateur ; préserver le mode Normal par défaut et l'option Metal expérimentale, les données et le rendu. Aucune promesse de gain énergétique sans mesure physique.

- 09/12/2026 — v1.0.289 très stable selon l'utilisateur, titre ULTRA STABLE VERSION. Retours confirmés : supprimer déplacement parasite au toucher photo et ressort de déplacement du trombone ; progression auto caméra déportée comme sur tablette ; zoom pincé et choix d'objectif dans tous modes photo.

- 09/12/2026 — Capture iPhone : améliorer le contraste du bouton « Photographier hors connexion » dans la caméra déportée ; conserver la charte lavande.

## 09/12/2026 — Volet IA des diapos et notes (demande confirmée)
- Volet présent par défaut et en permanence dans le mode Diapos et notes ; bord supérieur attaché au même ancrage FixedHeaderBoundsKey que le volet Pages, jusqu'au bas de la fenêtre. Commande IA fixe immédiatement à gauche du bouton Diapos et notes, en dehors du groupe central défilant. Préserver l'espace d'écriture sur les largeurs réduites ; variante compacte à valider dans la maquette.
- Quatre sous-volets : Retranscription texte (par IA, fidèle et intégrale, dans la langue source), Explication détaillée et pédagogique (adaptée au profil Personnaliser l'IA si rempli ; explication des schémas conservée), Complément d'informations utiles, Correction. Conserver les notes déjà présentes, le chat existant accessible séparément, les coûts explicites et une seule requête par diapo lorsque possible. Ne pas écraser le texte OCR/édité.
- Sans sélection : toutes les diapos du carnet, dans l'ordre des pages et des cadres ; toucher une photo filtre exactement par UUID, même si plusieurs diapos sur une page ; action visible pour revenir à toutes. Toucher une information fait défiler vers sa diapo exacte et la signale sans déplacer l'objet. Ne pas confondre navigation et modification.
- Options : choisir une ou plusieurs des quatre catégories, réunir intégralement les textes de toutes les diapos dans des pages clavier éditables à la fin du carnet, indépendamment du filtre courant. Conserver ordre, titre/source, séparation des catégories, débordement sans perte, aucun remplacement des notes existantes. Ne pas générer les contenus manquants sans action explicite ; l'indiquer. Respecter lecture seule, erreurs de persistance et annulation.
- Maquette proposée : docs/design/proposals/lecture-ai-panel.html (non approuvée). Les comportements sont confirmés ; détails graphiques, compilation éditable et modèle de retranscription IA non implémentés à ce checkpoint.

- 09/12/2026 — RG-137 : autorisation explicite de reprendre et implémenter l'intégralité du volet IA ("gogogo", "implemente le!") sur la base de la maquette proposée. En mode Diapos et notes le volet ne peut pas être fermé ; la commande IA remet le filtre sur Toutes, hors cours elle ouvre/ferme le volet. Les réglages de génération automatique sont distincts de la visibilité. Les pages compilées sont des copies éditables, sans requête supplémentaire. Validation graphique physique reste à faire.

- 09/12/2026 — RG-137b (instruction explicite ultérieure, prévaut sur la permanence non refermable de RG-137) : volet IA ouvert par défaut en mode cours mais refermable aussi pendant le cours, par la croix ou la commande IA fixe ; la commande le rouvre. Une fois fermé, il ne se rouvre pas au simple changement de page. Toucher ailleurs dans le carnet désélectionne la diapo et réaffiche toutes les informations ; toucher une autre diapo filtre sur celle-ci. Le bouton Toutes reste. Préserver la génération IA, le placement, les quatre catégories et la compilation.

- 09/12/2026 — RG-137c : en mode cours (et volet IA ouvert hors cours), toucher hors diapo suit deux états : diapo filtrée → Toutes, Toutes → volet fermé. Aucun double saut en un seul toucher ; pas de réouverture imposée lorsqu'il est fermé. Le bouton Toutes réinitialise uniquement le filtre ; une autre diapo filtre sur son UUID. Le bouton IA et la croix restent utilisables. Gestes d'encre/défilement distincts.

## 09/12/2026 — Intégration de la collection Horizons 2026
- Exigence confirmée : intégrer à main la collection approuvée de Claude avec le volet IA RG-137c/CI-08, sans régression de l'existant. Référence visuelle : `docs/design/proposals/collection-2026.html` ; candidat `326dcf322ba6bfa4e82fa1d2362c031b34a41cf5`. Six couvertures et six étiquettes supplémentaires, 40 couleurs de couverture/dossier en cinq familles, cinq formes supplémentaires, groupe Matières et passions, 50 pictogrammes scientifiques monochromes et huit palettes d'encre/surligneur. Préserver styles, icônes et palettes historiques ; aucune modification silencieuse du moteur de rendu. L'audit Metal reste une proposition documentée distincte de cette demande.

- 11/12/2026 — clarification RTI-02 (confirmée) : l'optimisation doit réellement s'exécuter dans l'éditeur lorsque le réglage Metal 4 est activé, exclusivement dans ce mode. Le mode Normal doit garder son comportement. Le seul développement d'un noyau hors écran ne répond pas à la demande. RTI-03 n'est pas à poursuivre dans cette intervention ; validation de qualité et intégrité des carnets maintenues.

- 11/12/2026 — RTI-02 testé par l'utilisateur sur appareil : fonctionnement général satisfaisant, mais impression de 60 Hz et léger crénelage / courbes moins lisses pendant le geste que le trait final PencilKit. Demande de correction et d'un IPA de test (RG-140). Priorité fidélité et fluidité du moteur expérimental, Normal préservé.

- 11/12/2026 — demande confirmée de poursuivre RTI-03, RTI-04 et RTI-05 ; flash plutôt clair à la levée du Pencil. Conserver mode Normal, données canoniques et ordre des plans. Ne pas traiter la disparition du flash comme acquise.

- 12/12/2026 — demande confirmée de poursuivre RTI-05 : géométrie de sélection sur GPU et masques persistants GPU. Préserver la sélection, les fragments, les transformations, le Normal et les données.

- 12/12/2026 — demande confirmée de transférer directement la couverture finale RTI-02 vers RTI-03 sans rasterisation PencilKit intermédiaire. Conserver qualité, Normal et données canoniques ; validation physique du flash requise.

- 12/12/2026 — demande confirmée de secours PencilKit paresseux et bascule atomique entre tracé Metal et cache pour supprimer le flash à la levée. Respect du mode Normal et du format ; objectif physique non encore confirmé.

- 12/12/2026 — demande confirmée de poursuivre l'intégralité de RTI-05 (gomme, masques, lasso), RTI-06 (réduction des passes), RTI-07 (zoom, viewport, miniatures) en Metal expérimental, avec conservation du Normal, des données et de la qualité. Travaux partiels intégrés ; ne pas assimiler à achèvement complet avant les validations et chemins restants.

- 12/12/2026 — demande confirmée de poursuivre RTI-06 pour intégrer PDF, objets complexes et fonds texturés dans la composition Metal. Préserver la qualité, l'édition et les données PencilKit ; ne pas assimiler composition GPU et génération vectorielle intégralement GPU.

- 12/12/2026 — demande confirmée de finaliser le chantier A ; énergie minimale à fluidité/fidélité préservées, ne pas imposer GPU si le chemin système est plus efficient. Mesures physiques nécessaires avant de déclarer les gains ou l'achèvement.

- 12/12/2026 — RG-142 : retour iPad, plantage à l'ouverture de Pages et écriture ressentie non fluide après 1.0.334. Corriger sans dégrader la fidélité, le Normal ni l'autonomie ; résultat physique à vérifier.

- 12/12/2026 — RG-143 (confirmé) : mode cours à 1 analyse/s ; éviter les captures parasites sur écran d'ordinateur et détecter les changements réels de texte sur fond/thème identique. Conserver la capture en veille interne et le déclenchement manuel.

- 12/12/2026 — #86 confirmé : diapo éloignée, décor mouvant ignoré, anti-bandes sur le cliché final, fiabilité et autonomie prioritaires. Demande d'implémentation immédiate ; pas de dérogation explicite aux gates de release.

- 12/12/2026 — RG-145 confirmé : pouvoir saisir les côtés pour recadrer rapidement une diapo et améliorer la redétection automatique après insertion sur la page, sans perte de source.

- 12/12/2026 — #86 confirmé : objectif 100 % observé dans domaine validé, zéro perte silencieuse ; secours même masqué, meilleure vue opportuniste et rognage automatique en post-traitement, préservation des notes et autonomie. Hotfix demandé, tests additionnels ciblés, sans contourner les gates stables.

- 12/12/2026 — #86 : demande confirmée de développer l'architecture complète de capture intelligente, secours opportuniste, amélioration après insertion et post-rognage automatique, priorité à la conservation des notes, à la lisibilité et à l'autonomie. Le passage au format 7 et archive v3 est une proposition technique de compatibilité à valider avant intégration.

- 12/12/2026 — #86 : demande de pousser la capture automatique au meilleur niveau raisonnable sur téléphone en cours. Priorité à la fidélité réelle (aucun texte inventé), aux occasions fugaces, au recadrage fondé sur la cible, à la lisibilité et à l’autonomie. Compatibilité v7 toujours non explicitement autorisée ; séparation du moteur compatible et des révisions/fusions.

- 13/12/2026 — Demande utilisateur (Claude) : meilleure autonomie possible avec le moteur Metal sans perte de fluidité ; moteur de prise automatique des diapos (caméra déportée et mode normal) qui prend chaque changement de diapo mais jamais à cause de personnes qui bougent, du prof devant la projection ou des bandes de rafraîchissement ; clichés de secours remplacés au fur et à mesure qu'ils sont meilleurs quand la vue dégagée n'arrive pas ; caméra déportée hyper économe, fonctionnant longtemps sans toucher le téléphone (verrouillage auto à gérer) ; aucune régression.


- 14/12/2026 — Retours utilisateur (Claude, RG-155 à RG-168) : diapo suivante à la suite des diapos même après ajout de pages ; objet ou image lâché au centre d'un cadre = inséré ; tenir une diapo d'un doigt et défiler de l'autre ; volet IA fermé au démarrage du cours ; tout toucher hors d'un volet le ferme ; pas de fond blanc en effaçant le fluo après défilement ; caméra déportée sans blocage « carnet de destination a changé » et « Oublier » fiable ; plus de plantage après photo ; volet des pages : couleur distincte page affichée / sélection (sélection prioritaire), Supprimer tout en bas du menu Plus ; bibliothèque : Réglages toujours accessibles dans un dossier, appui long sur un dossier = glisser-déposer (pas de sélection), options de sélection mieux placées ; curseur du stylet stable au relevé. Signalé, non reproduit : diapos décalées à droite après surlignage + gomme (captures demandées).
- 14/12/2026 — Compléments (Claude, RG-169 à RG-171) : photos en attente quand le carnet est supprimé sur un appareil ou les deux (rien de perdu, choix de l'utilisateur, export dans Fichiers) ; volet IA sans symboles markdown ; fermer un volet ne fait pas défiler la page. Exigence répétée : code robuste, aucune régression.
- 14/12/2026 — Compléments (Claude, RG-172/173) : volet des pages qui défile même en partant d'un aperçu ; notes de l'IA posées depuis le volet IA : les placer où on veut, les redimensionner (dimensions et taille du texte).

- 14/12/2026 — Rapport de plantage et capture envoyés (Claude, RG-174/175) : plantage du moteur Metal 4 corrigé ; « certaines diapos où j'ai mis du surligneur puis effacé se retrouvent décalées » → la paume posée pendant l'écriture au Pencil ne déplace plus aucune diapo (choix : délai de 0,8 s après le relevé du Pencil, aucun changement sans Pencil).
- 15/12/2026 — « J'aimerais que le texte ia intégré dans les notes soit un texte normal éditable et modifiable » et « en mode diapos il y a de grosses marges de pages qui m'empêchent de placer un texte comme je le veux » (Claude, RG-176/177) : texte de l'IA posé en texte normal, modifiable comme toute zone, jamais écrasé s'il a été modifié ; pages de cours : texte jusqu'à 4 pt du bord. À vérifier sur iPad.
- 15/12/2026 — « Gros souci en mode diapo, avec les zones clavier » (capture : texte tapé écrit par-dessus la diapo) : corrigé (Claude, RG-178), le texte reste dans sa zone en L. À vérifier sur iPad.

- **15/12/2026 — IA #87** : améliorer toutes les options IA ; exhaustivité des explications pertinentes, fidélité des chiffres et termes scientifiques, mécanismes, compléments séparés, correction motivée et flashcards atomiques. Compatibilité ChatGPT (Raccourcis/API) et surtout Gemini gratuit, qualité des prompts y compris modèles légers, pas de perte de texte, appels économes et pas de basculement payant automatique. Préserver les travaux Claude.
