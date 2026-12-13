# Mode Metal économe : ce qu'il faut changer

> 09/12/2026 — Claude, base `main` d206a60, revu après la demande de l'utilisateur : « que faut-il modifier pour que, lorsque je choisis
> l'option Metal dans les réglages, l'application devienne ultra économe en énergie tout en restant ultra performante et fluide ».
> Audit **statique** : lecture du code et modèle de coût (pixels dessinés, octets copiés, passes GPU, calques, réveils). Aucune mesure
> sur iPad n'a été possible ici. Les ordres de grandeur sont des **estimations de travail**, pas des watts.
> Aucun code applicatif n'est modifié par ce document. Compléments : `docs/PERFORMANCE_METAL.md` (protocole de mesure M07/M08/RG-136),
> `docs/memory/ENERGY_AUDIT.md` (EN-01 à EN-14 : sauvegardes, synchro, caméra, IA).

## En bref (pour l'utilisateur)

- **But** : le réglage *Moteur graphique › Metal* devient le **mode économe** de Sidenotes. Avec lui, l'app :
  - ne fait **rien** quand rien ne bouge ;
  - dessine tout sur la **carte graphique**, sans recopies d'images par le processeur ;
  - ne redessine **que ce qui change** : les derniers points du trait, les morceaux de page touchés ;
  - garde le **120 Hz** et la netteté pendant l'écriture, le défilement et le zoom ;
  - éteint les effets coûteux quand ils ne servent à rien.
- **Aujourd'hui, ce n'est pas le cas.** Le mode Metal fait dessiner l'encre par le processeur, puis Metal assemble le surligneur
  (annexe A). Choisir Metal coûte donc probablement **plus** de batterie que le mode Normal pour écrire.
- **Ce qu'il faut construire** (§ 3) : six briques.
  1. Un **trait en direct dessiné par Metal**, par petits morceaux.
  2. Un **cache de page sur la carte graphique** (tuiles), que le défilement ne fait que déplacer.
  3. Un **surligneur calculé dans la même passe** que l'encre.
  4. Une **gomme et un lasso** traités par la carte graphique.
  5. Un **zoom** qui redessine d'abord l'écran visible.
  6. Une **politique d'énergie pour toute l'app** quand Metal est choisi.
- **Ordre conseillé** (§ 5) :
  1. lot 0 : des gains immédiats sans risque ;
  2. lot 1 : le trait en direct, le plus gros gain à l'écriture ;
  3. lot 2 : le cache de page ;
  4. lot 3 : gomme, lasso, zoom, miniatures ;
  5. lot 4 : la politique d'énergie et la décision de défaut, mesures à l'appui.
- **Garde-fous** : PencilKit reste le format des carnets (aucun changement de fichier), le moteur Normal reste le repli instantané,
  et l'on ne touche jamais à la latence du stylet, au 120 Hz pendant l'écriture ni à la résolution finale.

## 1. Le contrat du mode Metal

Quand Metal est choisi, chaque partie de l'app respecte ces sept règles. Elles servent de critères d'acceptation.

| # | Règle | Ce que ça veut dire concrètement |
|---|---|---|
| R1 | **Zéro travail au repos** | Aucun `CADisplayLink`, minuterie ou boucle quand rien ne bouge. Aucune soumission GPU, aucun réveil du processeur. Déjà vrai pour le moteur actuel : à conserver. |
| R2 | **Tout reste sur la carte graphique** | Pas d'aller-retour GPU → mémoire → GPU. Exemples : `PKDrawing.image` puis texture, ou `CGImage` recopié dans un tampon. Compteur cible : **0 lecture GPU → CPU** et **0 raster CPU d'encre** en mode Metal. |
| R3 | **Travail proportionnel au changement** | Une image d'aperçu ne coûte que les nouveaux points. Un trait validé ne coûte que ses tuiles. Un défilement ne coûte que le déplacement de calques déjà prêts. |
| R4 | **Une passe, peu de calques** | Encre + surligneur + gomme composés dans **une** passe par tuile. Pas de `CAMetalLayer` par tuile, pas de groupe hors écran inutile. |
| R5 | **Peu d'octets** | Formats 8 bits (`bgra8Unorm`, `r8Unorm` pour les couvertures de trait). Textures `private` avec **compression sans perte**. Intermédiaires **memoryless**, qui restent dans la mémoire tuile du GPU Apple. Chargement et stockage `dontCare` dès que possible. |
| R6 | **Cadence utile** | 120 Hz (ProMotion) seulement pendant le stylet, le défilement et le zoom, avec une latence minimale. Sinon aucune image n'est produite. Les animations d'interface sont finies, jamais en boucle. |
| R7 | **Même rendu, même données** | Parité visuelle prouvée par les tests de rendu (RG-91/92/117/118/126, M09) ; PencilKit reste canonique ; repli Normal immédiat en cas d'indisponibilité, de chaleur critique ou de mémoire basse. |

## 2. Pourquoi « Metal » n'économise pas encore

Résumé de l'annexe A, constats ME-01 à ME-15 :

| Où | Ce qui se passe en mode Metal aujourd'hui | Règle violée |
|---|---|---|
| Encre validée | Composition forcée sur **toutes** les pages (`requiresComposite` contient `experimentalMetal`). L'encre est rasterisée par le CPU en tuiles de 512 px (`PKDrawing.image`) puis affichée en images. | R2, R3 |
| Trait en cours (stylo) | À chaque image (60/120 Hz), **tout le trait** est reconstruit (`PKStroke`) puis rasterisé sur CPU (`setPreviewInk` → `PageInkRaster.make`, jusqu'à 2 Mpx). | R2, R3 |
| Surligneur en cours | À chaque image, un `Canvas` SwiftUI **pleine page** repeint tous les surlignages et le trait actif. Les tuiles Metal sont masquées. | R3, R4 |
| Surligneurs validés | Facteurs RGBA16F rasterisés par CoreGraphics **en flottant** (CPU). Ensuite : produit sur GPU, **un `CAMetalLayer` + 2 drawables par tuile de 256 px**, recopie, groupe hors écran + fusion. | R2, R4, R5 |
| Zoom | Changement d'échelle entière, puis **toutes** les tuiles rasterisées de nouveau, sur CPU. | R2, R3 |
| Interface | Fond flouté en temps réel (rayon 90), photo floutée (rayon 50), clignement du compagnon sans condition, verre au-dessus d'un canevas qui change. | R1, R6 |

## 3. Architecture cible du mode Metal

Le carnet reste stocké en **PencilKit** : `PKDrawing` et `PKStroke` sont la source de vérité, inchangée. Le mode Metal n'est qu'une autre
façon de **dessiner** ces données.

### M-A — Cache de page sur la carte graphique (tuiles)

- Chaque page visible a des **tuiles de 512 px** à l'échelle d'affichage : textures GPU, encre + surligneur déjà composés. Elles sont
  exposées à Core Animation **sans copie**, par l'une de ces deux voies :
  - (a) textures adossées à des `IOSurface`, données comme contenu de calque (à valider sur iPadOS 26 avec l'option Xcode « Color Copied
    Images ») ;
  - (b) à défaut, **un seul `CAMetalLayer` par page visible**, redessiné seulement quand une tuile change.
- **Défilement** : Core Animation déplace des calques déjà prêts. Aucune passe Metal, aucune rasterisation.
- **Invalidation exacte**, déjà prévue par `RenderTileGrid.changed(from:to:)` : seules les tuiles touchées par un trait, une gomme, un
  lasso ou une annulation sont redessinées, viewport d'abord.
- Budget mémoire : `RenderEnergyProfile` et `MarkerSurfaceBudget` existants. Éviction LRU des pages hors écran, libération en arrière-plan.

### M-B — Trait en direct dessiné par Metal

- Pendant le geste seulement, un **petit `CAMetalLayer` superposé**, limité aux bornes du trait (plus une marge), et rien d'autre.
- **`CAMetalDisplayLink`** (iOS 17+) ou `CADisplayLink`, préférence 120 Hz **uniquement quand de nouveaux points arrivent**, en pause sinon.
  C'est déjà le principe du `CADisplayLink` de GPen T.
- **Incrémental** : les segments stabilisés sont dessinés **une fois** dans une texture d'accumulation (chargement `load`, découpe aux
  bornes du nouveau segment). Seule la queue vivante (les derniers points, qui peuvent encore être lissés) est redessinée à chaque image.
  Les surligneurs translucides gardent un passage unique par geste grâce à une couverture « maximum » dans un tampon R8 *memoryless*,
  appliquée une fois.
- **Au lever** : le trait est ajouté au `PKDrawing` (inchangé), les tuiles concernées de M-A sont mises à jour sur GPU, et le calque
  superposé disparaît. Il n'y a ni `PKCanvasView` d'aperçu, ni `PKDrawing.image`.

### M-C — Tracé GPU des traits

- Chaque trait est converti en **ruban de triangles** : points, épaisseurs et pression de GPen T (`GPenTMath`, déjà calculés), bouts ronds.
  L'anticrénelage est analytique, par distance au bord dans le fragment shader, net à tout zoom sans suréchantillonnage.
- Nibs **bille, plume, pinceau, surligneur** : géométrie déjà calibrée par GPen T, rendue telle quelle.
- **Repli par trait** : un type d'encre non reproduit à l'identique (texture crayon, aquarelle, ancien trait PencilKit particulier) est
  rasterisé par PencilKit **une seule fois**, dans sa tuile, puis gardé en texture. Il ne passe jamais par l'aperçu image par image.
- Parité mesurée par les tests de rendu existants (comparaison des traits M09), avec seuil par nib.

### M-D — Surligneur dans la même passe

- **Fusion programmable** des GPU Apple : le fragment shader lit la couleur déjà présente (`[[color(0)]]`) et applique multiply (papier
  clair) ou screen (papier Nuit) **dans la passe de la tuile**. Cela supprime la recopie, le calque par tuile, le groupe hors écran et les
  facteurs RGBA16F rasterisés par le CPU.
- Un geste = un passage : la couverture du geste (`max` des disques, R8) est calculée puis appliquée une fois. La couleur finale est
  calculée en float32 dans le shader : plus de demi-flottants stockés.

### M-E — Gomme et lasso sur GPU

- Gomme objet et gomme partielle : masque de couverture R8 sur GPU (déjà le modèle `InkMask` côté données), appliqué en *destination-out*
  dans la passe des tuiles touchées. Le lasso et le surlignage de sélection sont dessinés en GPU dans le calque superposé.
- Les masques persistants (fragments, RG-130) restent dans les données. Leur rendu passe par la même passe GPU.

### M-F — Zoom et rotation

- Pendant le pincement : transformation seule, comme aujourd'hui.
- Après : les tuiles **visibles d'abord** sont redessinées à la nouvelle échelle **sur GPU**, en quelques millisecondes par tuile. L'ancien
  niveau reste affiché, agrandi, jusqu'à ce que le nouveau soit prêt. Une hystérésis évite de tout refaire si l'on revient à l'échelle
  précédente en moins de 0,5 s.

### M-G — Miniatures, export, PDF

- Miniatures du volet des pages et de l'accueil : réduction GPU du cache de tuiles (blit + mipmaps), regroupée 2 s après la dernière
  modification, au lieu d'un `ImageRenderer` CPU.
- Export PDF et Goodnotes : inchangé (vectoriel, PencilKit/CoreGraphics), car ponctuel. PDF importés : `CATiledLayer` (déjà efficace).

### M-H — Politique d'énergie de toute l'app quand Metal est choisi

Ces réglages rendent l'interface « sobre » sans la rendre moins agréable. Ils sont actifs avec Metal, et aussi avec le Mode économie
d'énergie d'iOS.

| Élément | En mode Metal |
|---|---|
| Fond de l'accueil et des fiches (`AppBackground`) | Dégradés radiaux identiques, **sans flou en temps réel** (ME-09) |
| Photo floutée de l'éditeur | Flou calculé **une fois** sur une image réduite (ME-10) |
| Compagnon | Endormi pendant le contact du stylet, hors scène active, avec « Réduire les animations » (ME-11) |
| Verre au-dessus du carnet | Verre au repos ; capsule opaque pendant un geste ou un défilement continu (ME-12) |
| Animations d'attente | Finies (`.repeat(3)`) ou liées à un événement, jamais en boucle (ME-13) |
| Miniatures | Recalcul regroupé, 2 s après la dernière modification |
| Travaux de fond | Ceux de `ENERGY_AUDIT.md` : sauvegardes regroupées (EN-01), synchro par événements (EN-08), caméra arrêtée en pause (EN-09), OCR mis en cache (EN-12) |
| Chaleur ou mémoire critique | Repli Normal automatique, comme aujourd'hui (`RenderEnergyProfile`) |

## 4. Ce que l'utilisateur gagne (attendu, à mesurer)

| Scénario | Aujourd'hui (Metal) | Cible (Metal économe) |
|---|---|---|
| Écrire 10 min | CPU à chaque image (raster du trait entier), encre de page rasterisée par le CPU | GPU seulement, travail par image indépendant de la longueur du trait |
| Surligner une page déjà annotée | Page entière repeinte à chaque image, puis calques par tuile | Seul le geste est dessiné ; au lever, quelques tuiles mises à jour |
| Faire défiler 20 pages | Images CPU à afficher, nombreux calques | Calques déjà prêts déplacés par Core Animation |
| Zoomer | Toutes les tuiles rasterisées par le CPU | Tuiles visibles redessinées sur GPU, ancien niveau conservé |
| Lire sans toucher | Aucun travail | Aucun travail, y compris dans l'interface : pas de flou ni d'animation en boucle |

Aucun pourcentage d'autonomie n'est promis avant les mesures du § 6.

## 5. Modifications à effectuer, par lots

| Lot | Modifications | Fichiers principaux | Risque | Validation |
|---|---|---|---|---|
| **0** — immédiat | En mode Metal, encre native (`PKCanvasView`) hors composition (ME-01). Ensembles de résidence persistants (ME-08). Retrait de l'import d'encre inutilisé (ME-14). Interface sobre M-H (ME-09 à ME-13). | `GPenMarkerRenderer.swift` (`requiresComposite`), `MetalAnnotationCompositor.swift`, `Metal4FactorBackend.swift`, `Glass.swift`, `PageEditorView.swift`, `CompanionView.swift` | Faible | Parité RG existante, CI verte, Power Profiler Normal vs Metal (écriture 10 min) |
| **1** — trait en direct | M-B + M-C pour les nibs GPen T. Calque superposé, `CAMetalDisplayLink`, accumulation incrémentale, queue vivante, couverture R8 du surligneur. Plus d'aperçu image par image (ME-02, ME-07). | Nouveau `Rendering/Metal/LiveStrokeRenderer.swift`, shaders `LiveStroke.metal`, `GPenTEngine.swift` (sortie de géométrie), `PageCell.swift` | Moyen | Latence stylet (vidéo 240 i/s), hitches p95/p99, temps CPU par image, comparaison pixel au lever |
| **2** — cache de page | M-A + M-D : tuiles GPU, fusion programmable du surligneur, exposition sans copie (IOSurface ou un `CAMetalLayer` par page). Retrait des facteurs RGBA16F CPU et des calques par tuile (ME-03 à ME-05). | `MarkerMetalPageCache.swift`, `Metal4TileRenderer.swift`, `MetalPlanePresentation.swift`, `RegionalInkRasterCache.swift` (remplacé en mode Metal) | Moyen à élevé | Parité RG-91/92/117/118/126, Metal System Trace, mémoire (M08) |
| **3** — gomme, lasso, zoom, miniatures | M-E, M-F (ME-06), M-G | `InkEraser.swift`, `CanvasEraser.swift`, `CanvasLasso.swift`, `PageCell.setDisplayScale`, miniatures | Moyen | RG-130 (fragments), zoom répété, miniatures identiques |
| **4** — décision | Campagne de mesures du § 6, réglage par défaut décidé sur preuves, texte du réglage mis à jour (« Metal — économe ») | `ExperimentalMetalSettingsSection`, README | Faible | Mesures physiques |

Chaque lot est livrable seul, avec repli Normal intact. Le moteur Normal reste le réglage par défaut jusqu'au lot 4.

### Avancement — RTI-08 (13/12/2026, candidat)

Trait en direct sans allocation par image (`LiveStrokeRenderer`) :
- les textures R8 des tuiles (stable, aperçu, neutres) viennent d'une réserve bornée (`RenderResourcePool`, 2 Mio, 64 objets au plus) et y retournent quand plus aucune tuile, couverture publiée ni commande en vol ne les retient ; le shader réécrit chaque pixel avant publication ;
- un seul tampon de segments par geste (pris dans `MetalBufferPool`, capacité en puissance de deux), réutilisé à chaque image, blocs alignés sur 256 octets, au lieu d'un `MTLBuffer` neuf par tuile et par image ;
- la réserve suit le profil d'énergie (`idlePoolBytes` : 0 en arrière-plan, sous pression mémoire ou à marge critique) ;
- restent : ensemble de résidence persistant (ME-08), objets de commande par geste, réserve de textures de `Metal4TileRenderer` et `MetalInkTileCache`. Aucun gain physique revendiqué avant mesure sur iPad.

### Avancement — RTI-09 (13/12/2026, candidat) : ME-08 pour le trait en direct

- un ensemble de résidence par geste (`MetalResidencyCache`) au lieu d'un ensemble neuf par image ; validé (`commit`) seulement si son contenu change. Avec les textures recyclées par RTI-08, une image de trait en régime établi ne crée ni ne valide aucun ensemble ;
- tenue pure et testée (`ResidencyAging`) : un objet inutilisé plus de 2 soumissions est retiré, 64 objets au plus, jamais un objet nécessaire à la soumission en cours ; retrait sûr car chaque soumission du geste attend la fin GPU avant la suivante ;

### Avancement — RTI-10 (13/12/2026, candidat) : ME-08 pour le compositeur

- `MetalAnnotationCompositor` garde ses **sources** (tuiles d'encre, couvertures, masques, couleurs, cibles hors écran) dans un ensemble persistant (`MetalResidencyCache`, 512 objets, retrait après 4 présentations inutilisées) ;
- les **drawables** n'y entrent jamais : la commande utilise l'ensemble de résidence propre au `CAMetalLayer` cible (`layer.residencySet`, Metal 4), donc aucune surface d'écran n'est retenue par l'app ;
- retrait sûr : toute soumission du compositeur détient le permis GPU exclusif et attend son feedback avant de le rendre ;
- facteurs de surligneur (`Metal4FactorBackend`) : même ensemble persistant (256 objets) ; ils n'écrivent que dans des textures de l'app, jamais dans un drawable ;
- arrière-plan, pression mémoire ou marge critique (`idlePoolBytes == 0`) : `MetalResidencyTrim.trimAll()` vide les trois ensembles enregistrés (trait en direct, compositeur, facteurs) sous permis GPU exclusif, sans créer aucun moteur ;
- bilan ME-08 : plus aucun ensemble de résidence créé par image dans les chemins d'écriture, de surlignage et d'affichage. Restent par opération ponctuelle : lasso (`MetalLassoGeometry`) et miniatures (`MetalInkThumbnailReducer`).

## 6. Mesurer

- Protocole : `docs/PERFORMANCE_METAL.md` § 2. Même iPad, même build Release, mêmes carnets 10/100/500 pages, Normal puis Metal, 5 fois
  en alterné. Outils : Power Profiler, Metal System Trace, Time Profiler, Animation Hitches, HUD Metal (`MTL_HUD_ENABLED=1`), options
  « Color Copied Images » et « Color Offscreen-Rendered ».
- Compteurs locaux (signposts `os_signpost`, sans télémétrie) :
  - lectures GPU → CPU (cible 0) ;
  - rasters CPU d'encre (cible 0 en mode Metal) ;
  - pixels dessinés par image d'aperçu (indépendants de la longueur du trait) ;
  - tuiles redessinées par geste ;
  - soumissions et drawables par minute au repos (cible 0) ;
  - calques Metal montés par page (cible ≤ 1).
- Critères d'activation par défaut :
  - **au moins aussi économe que Normal dans tous les scénarios**, et nettement plus en écriture longue et sur pages surlignées ;
  - latence et hitches p95 égaux ou meilleurs ;
  - parité visuelle prouvée ;
  - aucune perte de données.

## 7. Références Apple

- Reducing your app's battery use : https://developer.apple.com/documentation/xcode/reducing-your-app-s-battery-use
- Measuring your app's power use with Power Profiler : https://developer.apple.com/documentation/xcode/measuring-your-app-s-power-use-with-power-profiler
- Understanding the Metal 4 core API : https://developer.apple.com/documentation/metal/understanding-the-metal-4-core-api
- Tailor your apps for Apple GPUs and tile-based deferred rendering : https://developer.apple.com/documentation/metal/tailor-your-apps-for-apple-gpus-and-tile-based-deferred-rendering
- Choosing a resource storage mode for Apple GPUs (memoryless, private) : https://developer.apple.com/documentation/metal/choosing-a-resource-storage-mode-for-apple-gpus
- CAMetalDisplayLink : https://developer.apple.com/documentation/quartzcore/cametaldisplaylink
- Metal Best Practices Guide (load/store actions, drawables) : https://developer.apple.com/library/archive/documentation/3DDrawing/Conceptual/MTLBestPracticesGuide/

---

## Annexe A — État actuel du mode Metal (constats détaillés)

Première version de l'audit (même date), qui compare le moteur Metal actuel au rendu natif. Ses constats ME-01 à ME-15 alimentent le
§ 2 et les lots du § 5. Le « moteur hybride » qu'elle recommande (PencilKit pour l'encre, Metal pour le surligneur) est seulement le
**lot 0**. La cible du mode Metal est l'architecture tout-GPU du § 3.

### A.1 Cartographie : qui dessine quoi aujourd'hui

| Contenu | Mode Normal (natif) | Mode Metal 4 actuel |
|---|---|---|
| Encre opaque, page **sans** surligneur ni masque | `PKCanvasView` natif (rendu GPU interne de PencilKit) | **Composition forcée** (`requiresComposite` contient `experimentalMetal`, `GPenMarkerRenderer.swift:202`) : encre rasterisée **sur CPU** en tuiles de 512 px (`RegionalInkRasterCache`, `PKDrawing.image`), affichée en images SwiftUI |
| Encre opaque, page **avec** surligneur ou masque | Raster CPU **pleine page** (`PageInkRaster.make`, jusqu'à 12 Mpx) | Raster CPU **en tuiles** (seules les tuiles sales sont refaites) |
| Surligneurs validés | `Canvas(opaque: true)` SwiftUI pleine page, multiply/screen, redessiné à chaque changement de la page (`GPenMarkerRenderer.swift:392`) | CPU : facteurs RGBA16F en tuiles de 256 px (CoreGraphics flottant) → GPU : produit des facteurs (compute) → **un `CAMetalLayer` à 2 drawables par tuile** → passe de recopie → groupe hors écran + fusion (`MetalMarkerOverlay.swift:35-61`) |
| Aperçu du stylo pendant le geste | Page simple : `preview.drawing = PKDrawing(strokes:[trait])` à chaque image (PencilKit, GPU). Page composée : **raster CPU du trait entier à chaque image** (`setPreviewInk`, `GPenMarkerRenderer.swift:292-294`) | **Toujours** le raster CPU par image (page toujours composée) |
| Surligneur pendant le geste | Canvas pleine page : **tous** les surlignages + le trait actif, à chaque image | Identique : les tuiles Metal sont masquées et le Canvas natif fait foi (`MetalMarkerOverlay.swift:67`) |
| PDF importé / couverture | `CATiledLayer` 512 px, 4 niveaux (`PDFTileView.swift:93-95`) | Identique |
| Au repos (rien ne bouge) | Aucun travail | Aucun travail : pas de `CADisplayLink`, pas de minuterie, admission par événements |

**Points déjà bons** : un `CADisplayLink` du stylo en pause dès qu'aucun point n'arrive (`GPenTEngine.swift:358`). Le moteur Metal ne
travaille qu'à la demande, avec permis, budgets mémoire et repli thermique/économie d'énergie (`RenderEnergyProfile`). Depuis RG-136,
il n'y a plus de recopie Metal de l'encre au défilement. Le PDF est tuilé, l'ombre des pages a un `shadowPath`, et les miniatures
attendent 700 ms.

### A.2 Verdict par scénario aujourd'hui (estimation)

| Scénario | Plus économe aujourd'hui | Pourquoi |
|---|---|---|
| Écrire au stylo sur une page sans surligneur | **Normal**, nettement | Metal force le raster CPU de toute l'encre (tuiles 512 px = 1 Mo chacune) et l'aperçu raster CPU à chaque image (jusqu'à 2 Mpx = 8 Mo/image, soit 480 Mo/s à 60 Hz et 960 Mo/s à 120 Hz de pixels produits puis téléversés), là où PencilKit reste sur le GPU |
| Lire ou faire défiler une page sans surligneur | **Normal** | Metal ajoute des dizaines de calques-images (une par tuile d'encre) que Core Animation doit composer |
| Ajouter un surlignage sur une page déjà très surlignée (au lever du stylo) | **Metal** | Seules les tuiles touchées sont recalculées ; le Normal redessine tout le Canvas pleine page et rasterise toute l'encre (12 Mpx max) |
| Pendant le geste de surlignage | Égalité (coûteux dans les deux) | Canvas pleine page redessiné à chaque image dans les deux modes |
| Zoom (après le pincement) | Égalité (coûteux) | Changement d'échelle entière → tout est rasterisé à nouveau (tuiles Metal ou raster pleine page) |
| Au repos | Égalité | Aucun travail dans les deux modes |

Conclusion : **garder le mode Normal par défaut**. Le mode Metal ne doit pas être activé par défaut dans sa forme actuelle.
Le restructurer en hybride (§ A.3, ME-01 à ME-05) peut le rendre plus économe que le natif sur les pages surlignées sans le rendre
plus coûteux ailleurs.

### A.3 Constats détaillés (ME-01 à ME-15)

Priorité : **P0** = gain important probable, risque faible ; **P1** = gain notable, à prototyper ; **P2** = petit gain ou interface.
Chaque recommandation conserve la parité de rendu (traits, masques, ordre des calques, couleurs) et la latence du stylet.

#### P0

**ME-01 — Le mode Metal désactive PencilKit pour toute l'encre.**
`GPenMarkerRenderer.swift:202` : `requiresComposite` vaut vrai dès que `experimentalMetal` est vrai. Toutes les pages passent par
le raster CPU (`RegionalInkRasterCache`, `InkEraser.swift:140/151` → `PKDrawing.image`), même sans surligneur ni masque. Le rendu
devient GPU (PencilKit, en interne), puis image CPU, puis texture GPU (Core Animation) : un aller-retour complet.
*À faire* : appliquer en mode Metal la même règle qu'en Normal. Composer seulement si surligneur, masque, gomme ou effacement d'objet
l'exigent ; sinon `PKCanvasView` natif. Garder les tuiles régionales pour les pages qui doivent être composées : c'est là que
Metal est meilleur.
*Risque* : nul pour la parité (c'est le chemin Normal actuel). *Mesure* : Time Profiler (`PKDrawing.image`), nombre de tuiles
rasterisées (`rasterizedTiles`), Power Profiler sur 10 min d'écriture.

**ME-02 — Aperçu du trait rasterisé en entier à chaque image dès que la page est composée.**
`GPenTEngine.swift:277` → `setPreviewInk` → `PageInkRaster.make(PKDrawing(strokes:[trait]), pixelBudget: 2 Mpx)` à chaque tick
(60 Hz en Équilibré/Autonomie, 120 Hz en Performance). Le coût grandit avec la longueur du trait. Avec ME-01 non corrigé, c'est
**tout** trait en mode Metal ; en Normal, tout trait sur une page qui contient un surlignage.
*À faire*, deux options cumulables :
- (a) **aperçu natif inséré dans la pile** : une `PKCanvasView` d'aperçu dans la `ZStack` SwiftUI (`UIViewRepresentable`), entre
  l'encre et le plan du surligneur. L'ordre des calques est conservé et le rendu reste GPU, sans image CPU.
- (b) **aperçu incrémental en tuiles** (256 px) : ne rasteriser que les tuiles touchées par les nouveaux points depuis la dernière
  image, plus une marge pour le lissage des derniers points ; garder les autres tuiles.

L'image finale au lever reste exactement celle d'aujourd'hui. *Ordre de grandeur* : pour un trait long, on passe de 1 à 2 Mpx à
65–260 kpx par image (8 à 30 fois moins). *Mesure* : signpost « preview raster » (pixels/image), Time Profiler pendant 30 traits longs.

**ME-03 — Surligneur en cours : tout le Canvas pleine page redessiné à chaque image, dans les deux modes.**
`GPenMarkerRenderer.swift:392-410` : à chaque point, le `Canvas(opaque: true)` remplit la page, puis repeint **tous** les surlignages
validés et le trait actif. Sur une page de 4 Mpx, c'est 16 Mo de tampon repeint à chaque image, plus la fusion multiply.
*À faire* : séparer le **validé** (image ou tuiles de facteurs en cache, déjà calculées par le chemin Metal, à ajouter au Normal) de
l'**actif** (seul le trait en cours est redessiné, dans un petit calque limité à ses bornes, avec la même fusion). Le produit des
facteurs est associatif : `validé × actif` donne exactement le même résultat que le Canvas complet. C'est la propriété qu'utilise déjà
le shader `sidenotes_combine_marker_factors`.
*Risque* : bords antialiasés à vérifier pixel par pixel (tests RG-91/92 existants). *Mesure* : hitches et CPU pendant 20 surlignages
sur une page qui en contient déjà 50.

#### P1

**ME-04 — Un `CAMetalLayer` avec 2 drawables pour chaque tuile de 256 px.**
`MetalMarkerOverlay.swift:35-61` + `MetalPlanePresentation.swift:192-207`. Pour chaque tuile, on a :
- une passe GPU qui recopie la texture de facteur dans un drawable ;
- un calque que Core Animation compose ;
- puis un groupe hors écran (`compositingGroup` + `blendMode`).

Jusqu'à 32 calques (profil « large ») : environ 32 × (512 Ko de facteur + 512 Ko de drawables).
*À faire*, deux pistes à prototyper :
- (a) les surfaces partagées sont déjà en mémoire unifiée : les exposer **directement** comme contenu de calque (`IOSurface` /
  texture IOSurface, `makeTexture(descriptor:iosurface:plane:)`). On supprime ainsi drawables, passe de recopie et `present`.
  À valider avec l'option Xcode « Color Copied Images ».
- (b) à défaut, **un seul `CAMetalLayer` par plan de page visible** : un drawable par page, où l'on dessine les tuiles en un passage.

*Mesure* : Metal System Trace (encodeurs et drawables par changement), Core Animation (calques, hors écran).

**ME-05 — Facteurs en RGBA16F rasterisés par CoreGraphics en flottant.**
`MarkerSharedSurface.swift:34/51`, `Metal4FactorBackend.swift:56`. Il y a 8 octets par pixel. Le contexte CG 16 bits flottant est un
chemin lent du CPU, et l'alpha est toujours 1 : 2 octets inutiles par pixel.
*À faire* : un surlignage vectoriel est **une couleur et une couverture**. Il suffit de rasteriser la **couverture en R8**
(1 octet/pixel, contexte alpha seul, rapide), puis le GPU calcule `facteur = 1 − α·(1 − c)` (multiply), ou son complément (screen),
en float32. On ne garde le RGBA16F que pour l'accumulation produite (sortie du compute), voire en `.rgba16Float` limité aux tuiles très
superposées.
*Ordre de grandeur* : 8 fois moins d'octets à rasteriser et téléverser par surlignage. *Risque* : parité d'antialiasing avec le Canvas
de référence, à prouver par les tests de parité RG-91/92/117/118.

**ME-06 — Changement de zoom : toutes les tuiles visibles sont refaites d'un coup.**
`setDisplayScale` arrondit `zoom × écran` à l'entier supérieur (2 à 8). Le changement d'échelle provoque
`resetResources()` / `tiles.removeAll()` (`RegionalInkRasterCache.swift:75`), puis le raster complet de l'encre et des facteurs.
*À faire* : garder l'ancien niveau affiché (mis à l'échelle) pendant la reconstruction. Rasteriser **d'abord les tuiles du viewport**,
puis le reste à la demande du défilement. Ajouter une petite hystérésis : pas de nouveau niveau si l'on revient à l'échelle précédente
en moins de 0,5 s. Le pincement lui-même reste une simple transformation, comme aujourd'hui.
*Mesure* : 20 zooms avant/arrière sur une page dense, temps de reconstruction et pics CPU.

**ME-07 — L'aperçu du stylo reconstruit tout le `PKStroke` à chaque image** (suite de EN-02, toujours ouvert).
`GPenTEngine.swift:267-280` : `stroke(penDots())` puis `PKDrawing(strokes:[trait])`, soit un coût proportionnel à la longueur du trait
à chaque tick.
*À faire*, **pour les encres opaques uniquement** : figer les segments stabilisés dans un trait partiel déjà rendu, et ne recalculer que
la **queue vivante** (les N derniers points, qui peuvent encore être lissés). Les surligneurs translucides restent entiers : des
morceaux superposés y doubleraient l'opacité aux jointures.
*Mesure* : temps du callback p95 (cible existante ≤ 2 ms), traits de 2 000 points.

**ME-08 — Ensembles de résidence Metal recréés à chaque soumission.**
`MetalAnnotationCompositor.swift:131`, `Metal4FactorBackend.swift:134` : `makeResidencySet` est appelé à chaque commande.
*À faire* : un ensemble persistant par moteur, avec `addAllocation`/`removeAllocation` à l'insertion et à l'éviction du cache, puis
`commit()` seulement si l'ensemble a changé. Petit gain CPU par soumission, sans effet sur le rendu.

#### P2 — Interface et animations (les deux modes)

**ME-09 — Fond d'application flouté en temps réel.** `Glass.swift:72/76` : deux cercles de 300–320 pt flous, rayon 90, sur l'accueil,
l'éditeur photo et les fiches. Le filtre de flou est recalculé dès que quelque chose bouge au-dessus (défilement de la bibliothèque,
verre). *À faire* : `RadialGradient` (ou `EllipticalGradient`) de même couleur et de même étendue. Le rendu est visuellement identique
et ne demande aucun filtre.

**ME-10 — Photo floutée en fond de l'éditeur de page.** `PageEditorView.swift:73` : `blur(radius: 50)` sur une image plein écran.
*À faire* : pré-flouter **une fois** une version réduite (Core Image, 1/8 de la taille), puis l'afficher agrandie.

**ME-11 — Compagnon : clignement toutes les 3,5 à 7 s, sans condition** (`CompanionView.swift:612`, EN-10 toujours ouvert). Chaque
clignement invalide la zone du canevas située sous le compagnon. *À faire* : mettre la boucle en pause hors scène active, en Mode
économie d'énergie, avec « Réduire les animations », et pendant un contact du stylet. Les figures sont déjà conditionnées.

**ME-12 — Verre (Liquid Glass) au-dessus d'un canevas qui change.** Exemple : le compteur de pages `glassCapsule(interactive: true)`
au-dessus du carnet (`EditorScreenActions.swift:23`). Le verre échantillonne ce qui est derrière lui à chaque image de défilement ou
d'écriture. *À faire* : en **Mode économie d'énergie uniquement**, remplacer par la capsule opaque `Theme.card` (le repli iOS 17 existe
déjà dans `glass(_:)`). Au repos et en mode normal, rien ne change.

**ME-13 — Animations répétées pendant une attente.** Exemple : `.symbolEffect(.pulse, options: .repeating)` pendant la rédaction IA
(`PageContentView.swift:267`). *À faire* : `options: .repeat(3)`, ou un pulse lié à l'arrivée de chaque morceau de texte.

#### Nettoyage

**ME-14 — Import d'encre vers Metal sans appelant.** `MetalAnnotationResources.ink(_:)` (copie CPU du `CGImage` dans un tampon
linéaire) et l'entrée `.raster` de `MetalPlaneRequest` ne sont plus utilisées par `MetalInkOverlay` depuis RG-136. Les retirer réduit la
surface de code, ou les garder documentés comme interdits pour l'encre opaque.

**ME-15 — Le repli et le plan Metal restent montés ensemble pendant la préparation** (`MetalPlanePresentation.swift:326`). La double
composition est bornée dans le temps. Elle est acceptable, mais doit compter dans les mesures « tuiles par seconde ».

### A.4 Premier plan par lots (remplacé par le § 5)

| Lot | Contenu | Pourquoi d'abord | Validation |
|---|---|---|---|
| A | ME-01 + ME-14 | Simple, aucune différence visuelle, gain immédiat en mode Metal | Tests de parité existants, CI verte, Power Profiler écriture 10 min Normal vs Metal |
| B | ME-02 (option a) + ME-03 | Les deux plus gros coûts **par image**, dans les deux modes | Traits longs et surlignages, comparaison des pixels au lever, hitches p95 |
| C | ME-09 à ME-13 | Petits, sûrs, visibles en mode économie | Captures avant/après, Mode économie d'énergie |
| D | ME-05 puis ME-04 | Refonte du plan de surligneur : prototypes mesurés | Parité RG-91/92/117/118, Metal System Trace |
| E | ME-06, ME-07, ME-08 | Optimisations fines | Mesures zoom et callback stylo |

Mode adaptatif proposé, avec le profil `EnergyProfile` existant et le Mode économie d'énergie d'iOS :
- **ne jamais toucher** à la cadence du stylet, à la résolution finale, à la latence, ni à l'OCR et à la sauvegarde ;
- en Autonomie maximale ou en Mode économie d'énergie :
  - verre → matériau opaque ;
  - compagnon endormi ;
  - miniatures recalculées après 2 s d'inactivité ;
  - aperçu marqueur à 60 Hz (déjà le cas hors Performance) ;
  - moteur Metal coupé, ce que fait déjà `RenderEnergyProfile` en profil compact, en préférant le natif.

### A.5 Mesurer avant d'affirmer

1. Même iPad, même SHA en Release, même carnet de test (10/100/500 pages : encre dense, 0/50/200 surlignages, PDF, photos),
   luminosité fixe, hors charge, température revenue au repos. Le protocole détaillé est dans `docs/PERFORMANCE_METAL.md` § 2.
2. Instruments sur Mac :
   - Power Profiler (énergie CPU/GPU/affichage) ;
   - Time Profiler (`PKDrawing.image`, `CGContext` flottant, `Canvas`) ;
   - Metal System Trace (soumissions, drawables) ;
   - Core Animation / Animation Hitches.
   
   Options de débogage de rendu : « Color Copied Images » et « Color Offscreen-Rendered ». HUD Metal : `MTL_HUD_ENABLED=1`.
3. Compteurs locaux proposés, sans télémétrie, en signposts `os_signpost` : pixels rasterisés par image d'aperçu, tuiles d'encre et
   de facteurs refaites par geste, soumissions Metal et drawables par minute, calques Metal montés.
4. Critères :
   - zéro travail au repos ;
   - zéro raster CPU de l'encre sur une page sans composition ;
   - pixels d'aperçu par image indépendants de la longueur du trait (ME-02) ;
   - aucune régression de parité, de latence perçue ni de hitches p95 ;
   - gain d'énergie prouvé sur au moins 2 scénarios avant d'activer quoi que ce soit par défaut.

### A.6 Sources

- Apple — Reducing your app's battery use : https://developer.apple.com/documentation/xcode/reducing-your-app-s-battery-use
- Apple — Measuring your app's power use with Power Profiler : https://developer.apple.com/documentation/xcode/measuring-your-app-s-power-use-with-power-profiler
- Apple — Understanding the Metal 4 core API : https://developer.apple.com/documentation/metal/understanding-the-metal-4-core-api
- Apple — CAMetalLayer : https://developer.apple.com/documentation/quartzcore/cametallayer
- Apple — Creating a texture from an IOSurface (`makeTexture(descriptor:iosurface:plane:)`) : https://developer.apple.com/documentation/metal/mtldevice/maketexture(descriptor:iosurface:plane:)
- Apple — Understanding Metal Performance HUD metrics : https://developer.apple.com/documentation/xcode/understanding-metal-performance-hud-metrics
- Apple — CADisplayLink preferredFrameRateRange : https://developer.apple.com/documentation/quartzcore/cadisplaylink/preferredframeraterange

## Suivi — 13/12/2026 (RG-151, candidat)

ME-09 (halos `GlowProfile` pré-calculés, mêmes positions et intensité intégrée du flou gaussien), ME-10 (flou de la photo calculé une fois sur ≤ 256 px), ME-11 (clignement soumis à `InterfaceEnergyPolicy`) et ME-13 (pulsation `.repeat(3)` en profil sobre) sont implémentés ; cadence Metal plafonnée à 60 i/s en profil Endurance. ME-12 et les lots 1 à 4 restent à faire après mesures Instruments sur iPad (Energy Log, Metal System Trace) : aucune modification du cœur de rendu sans mesure.

