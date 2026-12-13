# Capture de cours — architecture RG-148 / RG-152

## Invariants

- Un seul déclenchement en vol, destination figée ; aucune écriture destructive d'un original.
- La reconnaissance n'est pas une génération de texte. Une zone jamais visible ne peut pas être récupérée.
- Une signature de flux n'est pas une preuve de qualité du cliché final.
- Les décisions incertaines conservent la source ou une vue distincte plutôt que supprimer de l'information.

## Cascade

1. Acquisition du rectangle sur le flux AVFoundation, homographie, cible persistante.
2. Signature luma/chroma/détails à 1 Hz (2 Hz pendant la recherche d'une vue dégagée, hors contrainte) ; validation géométrique Vision 4 s au repos (6 sous contrainte), 1 s si secours. RG-152 : masque personne Vision (`.balanced`, même image, dilaté de 2 cellules) calculé seulement si la vue diffère de la dernière prise, avant la première prise ou pendant la recherche ; décision par `SlideCaptureEngine` (comparaison limitée aux cellules visibles, deux observations cohérentes, meilleure vue sur preuve du masque, budget et délais croissants, écran noir ignoré). La sonde de visibilité RG-147 est retirée.
3. Déclenchement secours ; paramètres d'exposition empiriques, mesure EXIF et bandes. RG-153 : cadence du capteur 5 i/s écran assombri (10 en recherche, 4/2 sous chaleur), aperçu désactivé ; cadence d'origine écran visible et à l'arrêt. Résolution de photo inchangée.
4. Redétection du rectangle sur photo, classement par gradients distribués sur la cible du flux, recherche dans quatre rotations. Repli uniquement sur contour réel et proximité géométrique forte ; plein cadre si incertain.
5. Contrôle du cliché : segmentation, netteté et contraste sur les zones visibles, bande cohérente multi-échelle, détails 192×128, OCR local. Nouvelle preuve de contenu ou conservation distincte.
6. Sélection avant insertion (voie compatible active). Révision après insertion et fusion ponctuelle sur récepteur compatible prévues derrière verrou explicite.
7. Fusion candidate : deux vrais clichés, masques complémentaires, identité corroborée, raccord sur zones communes, comparaison RGB sur dérivée haute résolution et OCR final. Aucune inpainting, pixels sources conservés ; la fusion reste une hypothèse et peut échouer. Si doute, vues distinctes. Les originaux et leurs UUID suivent les copies et archives.

## Validation physique à mener

Scénarios : écran lointain/oblique, petit changement de chiffre, diagramme, rotation, enseignant, mouvement hors écran, animation, passage éclair, écran LCD/OLED/VRR/PWM, veille, faible batterie et chauffe.

Indicateurs : rappel des diapos stables, faux positifs/h, part de clichés lisibles, latence après transition/visibilité, bandes résiduelles, énergie consommée sur une heure et température. Comparer à RG-146 sur le même appareil et la même séquence. Objectifs à valider : aucune perte silencieuse ; rappel >=99% dans le domaine observable ; <=1 faux positif/h en cours typique ; latence 1–3 s après stabilité hors traitement exceptionnel. Ce sont des cibles, pas des résultats. Les contenus visibles moins d'une seconde et ceux toujours masqués ne sont pas garantis.

## Compatibilité et étapes suivantes

Les révisions et composites restent désactivés par `CourseCaptureCompatibility` jusqu'à autorisation explicite de la migration v7 et validation Apple. Archives v3 et clipboard v2 pour objets révisés seulement. Les autres carnets gardent leur format antérieur. Aucune publication stable sans gates du SHA exact. Étudier la cadence matérielle adaptative et les rafales d'exposition seulement après profilage ; pas de promesse de mesure PWM ni de résolution universelle.
