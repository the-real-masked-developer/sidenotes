# 📓 Sidenotes

*Make knowledge yours.*

![Sidenotes : photographie la diapo, écris par-dessus, révise](docs/images/hero.png)

**Le cahier de cours qui photographie les diapos à ta place.**
Tu prends la diapo projetée en photo : elle arrive sur ta page, déjà recadrée, avec son texte retapé dessous. Tu écris par-dessus au stylet ou au clavier, l'IA t'explique ce que tu n'as pas compris, et tout se synchronise entre ton iPhone et ton iPad.

> App personnelle, non publiée sur l'App Store, pour iPhone et iPad (iOS 17 minimum). Le design « verre liquide » d'Apple s'active sur iOS 26.

---

## Sommaire

1. [En 30 secondes](#-en-30-secondes)
2. [Installer l'app (gratuit, sans Mac)](#-installer-lapp-gratuit-sans-mac) · [Sur Mac](#-sur-mac-la-même-app) · [Sur PC Windows](#-sur-pc-windows--tes-carnets-copiés-tout-seuls)
3. [Premier lancement](#-premier-lancement)
4. [Une journée de cours avec Sidenotes](#-une-journée-de-cours-avec-sidenotes)
5. [Toutes les fonctions](#-toutes-les-fonctions) · [Les réglages](#️-les-réglages)
6. [L'assistant IA et ce qu'il coûte](#-lassistant-ia-et-ce-quil-coûte)
7. [Continuer dans GoodNotes](#-continuer-dans-goodnotes)
8. [Tes données : synchro et sécurité](#-tes-données--synchro-et-sécurité)
9. [Problèmes fréquents](#-problèmes-fréquents)
10. [Pour les curieux : comment c'est fait](#-pour-les-curieux--comment-cest-fait)
11. [Journal des versions](#-journal-des-versions)

---

## Mode cours : capture intelligente (RG-152, à valider)

- Le moteur suit l'écran choisi, compare couleur, luminance et détails à 1 Hz, puis vérifie la photo par rapport au contenu réellement visé. Si le recadrage est incertain, il conserve la photo entière.
- **Une personne devant l'écran n'est plus prise pour une nouvelle diapo.** Quand l'image change, l'app repère la silhouette du prof ou d'un passant et ne compare que la partie visible de la diapo. Les bandes de rafraîchissement et l'écran noir entre deux diapos sont ignorés.
- **Cliché de secours** : si une nouvelle diapo apparaît pendant que le prof la cache, une photo est prise tout de suite, puis remplacée dès que la vue se dégage vraiment (tentatives espacées et limitées pour la batterie). Si le prof ne s'écarte jamais, le secours est gardé et envoyé à la diapo suivante.
- **Pas de rafale quand quelqu'un est devant l'écran** (RG-181) : une photo prise pour obtenir une vue plus dégagée de la diapo, ou pour la reprendre, **remplace** la précédente si elle est meilleure, sinon elle est jetée. Elle n'arrive jamais comme une nouvelle diapo dans le carnet (une seule *vue complémentaire* au plus par diapo). Quand quelqu'un est devant, une nouvelle diapo doit rester stable 2 secondes. Il en faut 10 si le changement n'apparaît que près de la personne (bras, tête ou épaule mal découpés par la détection, ombre), ou après trois photos en deux minutes. Ses mouvements ne déclenchent donc plus une photo à chaque pause. À l'inverse, **une vraie nouvelle diapo n'est jamais ratée** : sa stabilité est jugée sur la partie de l'écran loin de la personne, donc même si le prof bouge sans arrêt devant, elle est prise 2 secondes après son apparition (10 après une rafale). Pratique pour laisser tourner un cours de plusieurs heures sans surveiller. Sans personne devant, rien ne change.
- **Diapo très cachée** (RG-182) : même cachée à plus de la moitié (il en faut au moins un tiers de visible), la diapo reste analysée sur la partie visible. Une nouvelle diapo est prise en photo de secours, puis remplacée dès que la vue se dégage.
- **Batterie** : écran assombri → aperçu figé et caméra ralentie (5 images/s), la détection continue. L'iPhone ne se verrouille pas pendant le cours ; si l'iPhone chauffe ou si une autre app prend la caméra, Sidenotes ralentit ou attend puis reprend tout seul.
- Le remplacement après insertion et la fusion de deux clichés authentiques sont développés mais désactivés tant que le format de carnet v7 n'est pas validé. Ils conserveront les originaux et proposeront une vue séparée en cas d'incertitude. Les carnets ordinaires ne migrent pas automatiquement.
- Résultat sur appareil, qualité, bandes et autonomie à vérifier ; aucune garantie universelle.
- **Sensibilité réglable** (bouton 🎛 à côté de *Rognage auto*, en capture automatique) : une **jauge en direct**, comme le test d'un micro, montre à quel point la vue diffère de la dernière diapo photographiée (0 à 100). Le **curseur** place le seuil, de *Très sensible* à *Peu sensible*. Une photo est prise quand la jauge dépasse le seuil deux fois de suite. Le bouton **Réglage d'origine** remet exactement le comportement de départ (seuil 50). Le réglage est gardé sur l'appareil qui filme ; le bouton devient orange quand il est modifié.
  1. Laisse la même diapo, passe devant l'écran : la jauge doit rester sous le trait.
  2. Attends une nouvelle diapo : elle doit le dépasser.
  3. Place le seuil entre les deux. Le prof masqué, les bandes de l'écran et l'écran noir restent ignorés quel que soit le réglage.

## ⚡ En 30 secondes

| Tu veux… | Tu fais… |
|---|---|
| Photographier une diapo | Bouton **📷** en haut du carnet. Elle apparaît **sur la page que tu regardes**, rognée, avec ses vraies couleurs. Texte lu et notes de l'IA : à activer si tu veux (*Réglages › Photos de diapo*, ou *⋯ › Carnet*). |
| Écrire | Choisis **Stylo** et écris (Apple Pencil sur iPad, doigt sur iPhone). |
| Déplacer ou agrandir quelque chose | **Lasso** (ou touche l'objet du doigt) : glisse-le, tire un **coin** (proportions gardées) ou le **milieu d'un côté** (plus large ou plus haut seulement). L'épaisseur des traits ne change pas. |
| Corriger le texte lu sur une diapo | **Touche le texte** sous la photo : le curseur se place à cet endroit, directement sur la page (clavier à l'écran s'il n'y a pas de clavier physique). **OK** pour terminer. |
| Masquer le texte d'une diapo | Touche la photo (en mode Lasso), puis l'icône **texte** de la mini-barre. |
| Comprendre une diapo | Touche la photo, puis **✨** : description, compléments, explication simplifiée… |
| Réviser | Menu **⋯ › Flashcards**, puis **Générer**. |
| Personnaliser l'apparence | Réglages › Apparence : thème système, clair ou sombre ; icône Prune (par défaut), Lavande ou Porcelaine. |
| Envoyer dans GoodNotes | Menu **⋯ › Exporter › Goodnotes (bêta)**. |
| Options de la dernière diapo | Touche le **petit trombone** 📎 sur le bord de l'écran (ou sa bulle quand il en affiche une). |

### Apparence

Dans **Réglages › Apparence**, choisis le thème de l'application (système, clair, sombre), puis l'icône de ton choix. Prune est l'icône principale dès l'installation. Lavande et Porcelaine sont des alternatives ; changer l'icône ne réinstalle pas l'app. iOS peut afficher une confirmation et adapter le rendu selon les réglages de l'écran d'accueil. Les préférences sont locales à chaque appareil. Les papiers et couleurs d'encre ne changent pas. [Maquette HTML/CSS](docs/design/approved/knowledge-flow-appearance.html). La finition verre des icônes est précalculée dans des PNG ; les commandes SwiftUI conservent le Liquid Glass natif sur iOS 26. À vérifier sur iPhone/iPad signé par Sideloadly.

### Aperçu

| Bibliothèque | Photo de la diapo | Le carnet |
|:---:|:---:|:---:|
| <img src="docs/images/library.png" width="250"> | <img src="docs/images/camera.png" width="250"> | <img src="docs/images/notebook.png" width="250"> |
| Dossiers à icône, carnets en couvertures | Détection en direct, capture auto | La diapo rognée sur ta page, avec ses notes |
| **Lasso** | **Assistant IA** | **Flashcards** |
| <img src="docs/images/lasso.png" width="250"> | <img src="docs/images/ai.png" width="250"> | <img src="docs/images/flash.png" width="250"> |
| Redimensionner sans changer l'épaisseur | Gratuit avec Google Gemini | Générées par l'IA, révision en un geste |

<sub>Maquettes fidèles au design de l'app, en attendant de vraies captures d'écran.</sub>

---

## 📲 Installer l'app (gratuit, sans Mac)

Une app iPhone se compile forcément sur un Mac. On utilise donc un **Mac prêté gratuitement par GitHub**, puis ton **PC** pour l'installer.

### Installation et mises à jour avec Sideloadly depuis ton PC

1. Installe **iTunes** et **iCloud** pour Windows, **téléchargés sur le site d'Apple** (pas les versions du Microsoft Store).
2. Installe **[Sideloadly](https://sideloadly.io)**.
3. Branche l'iPhone en USB, puis touche **« Faire confiance »** sur l'iPhone.
4. Dans Sideloadly, glisse `Sidenotes.ipa`, entre ton **identifiant Apple** (compte gratuit), puis clique sur **Start**.
5. Sur l'iPhone, va dans **Réglages › Général › VPN et gestion de l'appareil**, puis fais confiance à ton identifiant.
6. Active **Réglages › Confidentialité et sécurité › Mode développeur**. L'iPhone redémarre.
7. Recommence pour l'iPad.

### Mettre à jour sans perdre tes carnets

1. Dans **Réglages › App › Mises à jour**, recherche une nouvelle version, puis touche **Sauvegarder et préparer la mise à jour**. Ferme d'abord le carnet et choisis un dossier de sauvegarde externe distinct.
2. Après la sauvegarde, touche **Partager le lien de l’IPA vers le PC** et envoie le lien (ou copie-le). Télécharge l'IPA sur ton PC. Les [Releases GitHub](https://github.com/the-real-masked-developer/slidenotes/releases) contiennent également les IPA stables non signés et leurs empreintes SHA-256.
3. Ouvre le nouvel IPA dans Sideloadly avec le **même compte Apple et le même identifiant d’application** que précédemment. Active le renouvellement automatique et clique sur Start. Ne désinstalle pas Sidenotes.
4. Rouvre l'app et vérifie le contrôle après mise à jour. Reconnecte les dossiers ou ressaisis les clés si nécessaire.
5. Le daemon Sideloadly renouvelle la signature de l'IPA installé si le PC fonctionne et détecte l'appareil en Wi-Fi ou USB ; il ne récupère pas automatiquement les nouvelles releases GitHub. Voir la [FAQ officielle](https://sideloadly.io/faq).

Pour tester une branche, prends le ZIP **Sidenotes-ipa** de sa compilation verte dans Actions ; décompresse-le et sélectionne l'IPA dans Sideloadly. Les artefacts de test expirent après 30 jours.

### 💻 Sur Mac (la même app)

Sidenotes fonctionne aussi sur **Mac** : c'est la même app (toutes les fonctions, même bibliothèque iCloud Drive), dans une fenêtre. Pas besoin de Sideloadly ni de compte Apple.

| Il te faut | |
|---|---|
| Un Mac | macOS 14 (Sonoma) ou plus récent, puce Apple ou Intel |
| Le fichier | `Sidenotes-Mac.zip`, dans la dernière release **« Sidenotes pour Mac »** de la [page des versions](https://github.com/the-real-masked-developer/slidenotes/releases) |

1. Télécharge `Sidenotes-Mac.zip` et double-clique dessus : l'app **Sidenotes** apparaît.
2. Glisse-la dans le dossier **Applications**.
3. **Première ouverture** : l'app n'est pas vendue sur l'App Store, donc macOS demande confirmation. Fais un **clic droit sur Sidenotes › Ouvrir**, puis **Ouvrir**. Si macOS refuse, va dans **Réglages Système › Confidentialité et sécurité**, puis **Ouvrir quand même**.
4. Au premier lancement, choisis le **même dossier de bibliothèque** que sur l'iPad (iCloud Drive › Sidenotes) : tes carnets sont là. Si macOS demande « Sidenotes souhaite accéder aux fichiers de ton iCloud Drive », réponds **Autoriser**. Le Mac retient ce dossier : au lancement suivant, tes carnets sont directement là.

| Sur Mac, ce qui change | Pourquoi |
|---|---|
| Les **clés d'IA** (Gemini, GitHub, OpenAI) restent **en mémoire** jusqu'à la fermeture de l'app : ressaisis-les après chaque lancement. | Le trousseau du Mac est réservé aux apps signées avec un compte développeur Apple (payant). Les clés ne sont jamais écrites sur le disque. |
| Après une mise à jour, macOS peut redemander l'accès à iCloud Drive. | Chaque nouvelle version est une nouvelle app pour macOS. |

Sur Mac, la souris ou le trackpad **écrit directement** (*⋯ › Dessiner avec le doigt*, activé d'office sur Mac). La molette, ou deux doigts sur le trackpad, fait défiler.

**Photos de diapos sur Mac : prises avec ton iPhone ou ton iPad** (la caméra du Mac n'est pas utilisée) :

| Tu veux… | Tu fais… |
|---|---|
| Une photo sur la page affichée du Mac | Sur le Mac, touche **📷** : une fenêtre « Prends la photo avec ton iPhone ou ton iPad » s'ouvre. Sur l'iPhone ou l'iPad, **ouvre le même carnet** : un bandeau **« Ton Mac attend une photo · Prendre la photo »** apparaît. Prends la photo : elle arrive sur la page affichée du Mac (rognée, avec son texte), et la fenêtre du Mac se ferme toute seule. |
| Toutes les diapos d'un cours | Sur l'iPhone : **Mode cours › Cet appareil filme les diapos**. Garde le carnet ouvert sur le Mac : chaque diapo y arrive au fil du cours. |

Ça passe par la bibliothèque iCloud Drive commune : les deux appareils doivent avoir **Sidenotes ouvert sur le même carnet**. Compte quelques secondes. Une demande sans réponse est oubliée après 3 minutes. **Mises à jour du Mac** : la version Mac n'est refaite que quand c'est utile (pas à chaque version de l'iPad). Pour mettre à jour : télécharge le `Sidenotes-Mac.zip` de la dernière release « Sidenotes pour Mac » et remplace l'app dans Applications (tes carnets restent dans la bibliothèque).

<details>
<summary><b>macOS dit que l'app « est endommagée »</b></summary>

C'est la protection des apps téléchargées. Ouvre l'app **Terminal**, colle cette ligne, puis Entrée :

`xattr -dr com.apple.quarantine /Applications/Sidenotes.app`

Puis ouvre Sidenotes normalement.
</details>

### 🪟 Sur PC Windows : tes carnets copiés tout seuls

Sur ton PC, **Sidenotes pour PC** récupère tout seul les carnets de ton iPad, iPhone ou Mac, par le **même Wi-Fi**. Chaque carnet arrive en **PDF** (lisible partout, imprimable) et en **`.sidenotes`** (sauvegarde complète, réimportable sur l'iPad). Le PC sert à **garder et relire** tes carnets, pas à écrire dedans : l'encre d'Apple ne se modifie pas sous Windows.

| Il te faut | |
|---|---|
| Un PC | Windows 10 ou 11 (64 bits) |
| Le fichier | `Sidenotes-PC.zip`, dans la dernière release **« Sidenotes pour PC »** de la [page des versions](https://github.com/the-real-masked-developer/slidenotes/releases). Elle n'est refaite que quand l'app PC change : pas besoin de la remplacer à chaque version de l'iPad. |
| Le même Wi-Fi | Celui de la maison, ou le partage de connexion de ton téléphone. ⚠️ Les Wi-Fi d'école, d'université (eduroam) et publics **isolent les appareils** : ça n'y marche pas. |

1. Télécharge `Sidenotes-PC.zip`, fais **clic droit › Extraire tout…**, puis range `Sidenotes.exe` où tu veux (par exemple dans Documents).
2. Double-clique sur `Sidenotes.exe`. Windows affiche « Windows a protégé votre ordinateur » (l'app n'est pas signée par un éditeur payant) : clique sur **Informations complémentaires**, puis **Exécuter quand même**. Si le pare-feu demande l'accès au réseau, clique sur **Autoriser** (réseaux privés).
3. Sur l'iPad : **Réglages › Données › Partage avec ton PC**, active **Partager avec mes PC (même Wi-Fi)**. La première fois, l'iPad demande l'accès au **réseau local** : **Autoriser**.
4. Sur le PC, l'iPad apparaît dans **Tes appareils** en quelques secondes : clique sur **Jumeler**. Un code à 6 chiffres s'affiche sur le PC **et** sur l'iPad : s'il est le même, touche **Le code est le même** sur l'iPad.
5. C'est tout : la copie commence. Ensuite, dès que Sidenotes est **ouvert sur l'iPad** pendant que le PC est allumé, les carnets modifiés sont recopiés (une fois par minute).

| Bon à savoir | |
|---|---|
| **Sidenotes doit être ouvert sur l'iPad** | L'iPad ne laisse pas une app partager en arrière-plan. Ouvre Sidenotes quelques minutes à la maison : le PC rattrape tout. |
| **Où sont les carnets ?** | `Documents\Sidenotes\<nom de l'appareil>\`. Bouton **Ouvrir le dossier**, ou **Changer…** en bas de la fenêtre. Double-clique sur un carnet pour ouvrir son PDF. |
| **Rien n'est perdu** | Avant chaque remplacement, l'ancienne copie va dans le dossier `.versions` (les 5 dernières). Un carnet supprimé ou mis à la corbeille sur l'iPad **reste sur le PC**. |
| **Lancement avec Windows** | Coché d'office : Sidenotes pour PC démarre réduit avec Windows et copie tout seul. Décoche-le en bas de la fenêtre. Fermer la fenêtre arrête la copie. |
| **Sécurité** | Option coupée (par défaut) : l'iPad est invisible sur le Wi-Fi. Seuls les PC jumelés reçoivent quelque chose, tout est chiffré (AES-256), et la clé du PC est protégée par Windows. Pour retirer un PC : **Oublier**, sur l'iPad (*Réglages › Partage avec ton PC*) ou sur le PC. |
| **Mac** | Le Mac peut aussi partager ses carnets. Son jumelage dure jusqu'à la fermeture de l'app (pas de trousseau sans compte développeur Apple). |

### ⚠️ À savoir avec un compte Apple gratuit
- L'app **expire au bout de 7 jours** avec un compte gratuit si sa signature n'est pas renouvelée. Active le renouvellement automatique de Sideloadly et laisse son daemon actif sur ton PC ; l'appareil doit être détectable en Wi-Fi ou USB.
- Même si l'app expire ou est réinstallée, **tes carnets restent accessibles s'ils sont stockés hors de l'app** (voir [Tes données](#-tes-données--synchro-et-sécurité)).
- 3 apps installées de cette façon au maximum par appareil.

---

## 🚀 Premier lancement

L'app te demande **où ranger tes carnets** et, si tu veux, **tes sauvegardes** :

| Ligne | Ce que tu fais |
|---|---|
| **Bibliothèque** | Touche **Choisir…**, va dans **iCloud Drive** (synchro iPhone ↔ iPad) ou **Sur mon iPad**, **entre dans le dossier** voulu, puis touche **Ouvrir** en haut à droite. Tes carnets sont rangés **directement dans ce dossier**. |
| **Sauvegardes** (facultatif) | Même chose avec un autre dossier : chaque carnet y est copié automatiquement. |

Le chemin choisi s'affiche sous chaque ligne (par exemple *Sidenotes › Bibliothèque*). Touche **Terminer**.

**Exemple** : dans *Fichiers › Sur mon iPad*, crée un dossier « Sidenotes » avec deux sous-dossiers, « Bibliothèque » et « Sauvegardes ». Choisis le premier pour la bibliothèque, le second pour les sauvegardes. Tout se change plus tard dans *Réglages › Données*.

Sur ton **deuxième appareil**, choisis **le même dossier** de bibliothèque (dans iCloud Drive) : tu retrouves tout.

---

## 🎓 Une journée de cours avec Sidenotes

**Avant le cours**
1. **Nouveau carnet**. Donne-lui un titre (« Droit constitutionnel »), une couverture si tu veux, et un papier (blanc, granuleux ou crème ; ligné, quadrillé…).
2. Range-le dans un **dossier** (« Semestre 2 », avec une icône ⚖️ par exemple).

**Pendant le cours**
1. Une diapo importante ? Touche **📷**, vise : le contour violet montre la diapo détectée, puis déclenche.
   - Option **Auto** (activée par défaut) : la photo part toute seule quand la diapo reste immobile **environ 1 seconde**. Le cercle se remplit pendant ce temps.
   - **Touche la diapo à l'écran** : la mise au point se fait dessus, et c'est elle que l'app suit (pratique quand plusieurs écrans ou tableaux sont visibles).
   - **Sélection** : si une partie de la diapo est cachée (un élève, un objet) ou si tu ne veux qu'un morceau, active *Sélection*. Après la photo, trace le cadre uniquement à l'Apple Pencil. Les doigts servent à zoomer et déplacer la photo ; OK valide la zone. « Toute la photo » reste disponible sans Pencil.
   - La diapo arrive sur ta page **sans changer d'outil** : touche-la du doigt pour la déplacer ou la redimensionner.
     - L'app **suit la même diapo** d'une image à l'autre : elle ne saute plus vers le cadre de l'écran ou un tableau voisin.
     - Les **petits tremblements** et quelques images ratées (reflet, quelqu'un qui passe) ne remettent plus le compte à zéro.
     - Tant que **le téléphone bouge** (tu vises encore), la photo ne part pas.
   - **Pince** pour zoomer depuis le fond de l'amphi.
2. La photo arrive **sur ta page**, rognée, avec son texte retapé dessous. Pas assez de place ? Une page suivante est créée.
3. Écris tes remarques autour au **stylo**, surligne au **surligneur**.
4. Le texte de la diapo encombre ? Touche la photo, puis l'icône **texte** pour le masquer.

**Après le cours**
1. Une diapo pas claire ? Touche la photo, puis **✨ › Substituts** pour une explication plus simple et une analogie.
2. **⋯ › Flashcards › Générer** : 20 cartes sur le cours, puis révision.
3. **⋯ › Exporter › Goodnotes (bêta)** si tu centralises tes cours dans GoodNotes.

---

## 🎓 Diapos et notes (diapos automatiques + tes notes)

Pendant le cours, chaque diapo arrive **toute seule dans un cadre** de ta page, et tu écris tes notes **juste à côté**, alignées sur elle.

- **Dès la création, depuis la bibliothèque** : **＋ › Nouveau cours avec diapos** (ou appui long sur un dossier › *Nouveau cours avec diapos dans ce dossier*, ou *Nouveau carnet › Type de carnet › Cours avec diapos*). Choisis ta page (aperçu en direct) : le carnet s'ouvre sur une page à cadres prête.
- **Ou plus tard** : dans le carnet, **⋯ › Carnet › Diapos et notes…** (les mêmes réglages de rôle, de page et d'IA sont disponibles dès la création).
- **Sur l'iPad qui reçoit :** ouvre ton carnet, choisis **Diapos et notes › J'écris, les diapos arrivent › Commencer le cours**. Le bouton Mode cours indique l'état de la réception. Le carnet reste sur l'iPad.
- **Sur l'iPhone qui photographie : Caméra déportée.** Depuis l'accueil ou l'appui long sur l'icône Sidenotes, ouvre la **Caméra déportée**, puis sélectionne l'appareil affiché. Au premier jumelage, compare le code sur les deux écrans et confirme sur chacun ; valide le carnet de destination. La caméra s'ouvre. Tu peux reprendre le dernier carnet hors connexion, sans l'avoir dans ta bibliothèque iPhone. Les nouvelles photos restent dans une file locale jusqu'à confirmation de leur sauvegarde sur l'iPad ; si leur carnet est supprimé entre-temps, elles restent sur l'iPhone et tu choisis où les envoyer (autre carnet, Fichiers) ou de les supprimer. Une reconnexion au même carnet ne demande pas de nouveau code. La session réseau est reconstruite à la réouverture après verrouillage ; le carnet et les photos en attente restent associés. La caméra ne capture pas pendant le verrouillage. Une prise Auto interrompue avant remise de la photo peut être retentée au retour ; les photos déjà enregistrées restent dans la file. La capture locale reste disponible depuis le carnet.

**1. Comment tu travailles ?** (choix propre à chaque appareil)

| Rôle | Pour qui |
|---|---|
| **Je photographie seulement** | L'iPhone posé sur un support, face à l'écran : il envoie chaque diapo au carnet ouvert sur ton iPad. |
| **Je photographie et j'écris** | Un seul appareil : touche **📷** pour chaque diapo, elle va dans le cadre suivant. |
| **J'écris, les diapos arrivent** | L'iPad (ou le Mac) : les diapos de ton autre appareil remplissent tes cadres, l'une après l'autre. |

**2. Ta page** (l'aperçu montre la page à chaque choix) :

| Choix | Ce que tu obtiens |
|---|---|
| **Portrait** | Diapos **à gauche**, en colonne ; tes notes **à droite**, rangée par rangée. |
| **Paysage** | Diapos **en haut**, en rangée ; tes notes **en dessous**, colonne par colonne. |
| **1 à 4 diapos par page** | Les cadres remplissent la page, marges réduites au minimum : les diapos sont aussi grandes que possible. Zoome pour lire : la photo est gardée en pleine résolution, elle reste nette. |
| **Format** : 16:9, 4:3 ou Portrait | La forme des cadres. Une photo d'une autre forme s'y ajuste sans être coupée. |
| **Une seule diapo** | **Grande** : la diapo prend la moitié haute de la page, tes notes la moitié basse. **Compacte** : un cadre en haut à gauche, plus de place pour écrire. |
| **Notes : Stylet ou Clavier** | Clavier (proposé d'office si un clavier est branché) : outil **Texte**, touche la zone de notes d'une diapo, le texte s'y cale. Le stylet marche partout. |
| **Encadré violet autour des zones de notes** | Activé par défaut. Désactive-le pour écrire sur le papier sans teinte ni bord autour des notes (toutes les pages de cours de cet appareil). |

**Pendant le cours** :
- Chaque photo (📷, caméra du cours, autre appareil, galerie « comme diapos ») va dans le **cadre suivant** ; page pleine → une nouvelle page à cadres. Le texte de la diapo est lu (pour la recherche et l'IA) sans encombrer le cadre.
- **Glisse une diapo sur un autre cadre** : elles s'échangent. Lâchée ailleurs, elle revient dans son cadre.
- **Touche une diapo** : rogner (elle se réajuste au cadre), IA, **Sortir du cadre** (elle devient une photo libre) ; une photo libre d'une page à cadres peut **revenir dans un cadre**.
- Tu peux écrire et surligner sur les diapos.
- **Arrêter le mode cours** (même fenêtre) : les photos redeviennent libres ; les pages à cadres restent.

**Sur l'appareil qui photographie** :
- **Continu** : une analyse par seconde ; une nouvelle diapo est prise après deux observations cohérentes. L'app compare les détails du contenu, pas seulement la luminosité, pour limiter les captures parasites et reconnaître les changements de texte sur un même thème. La dernière photo réussie sert de référence ; les animations durables et les changements très discrets peuvent rester ambigus. Touche l'écran de projection pour verrouiller la cible ; si elle disparaît, l'app attend sans choisir le décor. Le menu Anti-bandes propose Auto (estimation), 50 ou 60 Hz ; essaie l'autre fréquence si des bandes persistent. Une personne qui passe ou reste devant une diapo déjà prise ne déclenche rien ; si elle cache une **nouvelle** diapo, une photo de secours est prise puis remplacée dès que la vue se dégage. Après 20 s sans toucher, l'écran s'assombrit pour la batterie : l'aperçu se fige et la caméra ralentit, mais la détection et les photos continuent ; touche pour le rallumer. Pour un cours long, branche l'iPhone si possible. **Pause** pendant les pauses du cours.
- **Quand je veux** : c'est toi qui prends la photo ; elle part **aussitôt** dans le cadre suivant.
- **Rogner** (activé ou non) : seule la diapo est gardée, ou la photo entière (tableau blanc, schéma au tableau…).
- L'appareil ne se verrouille pas pendant le mode cours.

**Notes de l'IA** (*Dans le volet* / *Désactivées*) : le bouton **✨ Volet IA** de la barre ouvre, à droite, le volet de la page affichée :
- les notes de l'IA des diapos (ou *Générer les notes de cette diapo*) ;
- une **conversation** : pose une question, l'IA répond en s'appuyant sur le texte des diapos ; tout est enregistré avec la page ;
- **⋯ du volet** : *Copier tout le volet*, *Exporter le texte…*, *Poser les notes dans la page*, *Effacer la conversation*.

**J'ai le PDF du prof** (même fenêtre) : chaque page du PDF devient une page avec son texte, et le volet IA marche aussi.

**La capture déportée n'exige plus iCloud, une bibliothèque partagée, Internet ni un réseau Wi-Fi commun.** Active le Wi-Fi et autorise le réseau local sur les deux appareils, reste à proximité et laisse Sidenotes ouvert pendant le cours. L'iPad reçoit et traite les photos dans son carnet, sans saut de page imposé ; si un geste est en cours ou la sauvegarde indisponible, la photo reste en attente côté iPhone. En cas de coupure, la reprise automatique conserve l'ordre et évite les doublons. La file est limitée à 500 photos / 512 Mio (32 Mio par photo) ; si l'enregistrement échoue, la caméra s'arrête pour permettre de réessayer la dernière photo, qui reste en mémoire tant que l'app n'est pas quittée de force. Pour vider une file vers un ancien carnet, réouvre ce carnet sur l'iPad. La synchronisation iCloud des bibliothèques reste indépendante et facultative. Les anciens carnets gardent leurs fiches « photo au-dessus » / « photo à gauche » telles quelles. La connexion Wi-Fi directe et la reprise sur deux appareils réels signés Sideloadly restent à vérifier.

## 🧰 Toutes les fonctions

### Bibliothèque (accueil)
- **❤️ Favoris** : bouton ⋯ d'un carnet ou d'un dossier › *Ajouter aux favoris*. Ils s'affichent **en haut de l'accueil**, avec un petit cœur rose.
- **Ranger par glisser-déposer** : **maintiens** un carnet ou un dossier, puis **glisse-le sur un dossier** (il s'entoure) et relâche. Un **dossier maintenu se soulève** simplement (il ne lance plus la sélection multiple) ; un carnet maintenu passe en sélection multiple, comme avant. Si l'élément glissé fait partie d'une sélection, toute la sélection part avec lui. Dans un dossier, une zone « Dépose ici pour sortir » apparaît en haut pendant le glissé.
- **En haut à droite, en un toucher** : 📁＋ **nouveau dossier**, ⬇︎📄 **importer un PDF**, 🃏 **flashcards** (choisis un carnet et révise sans l'ouvrir), puis ＋ (nouveau carnet, importer un .sidenotes) et ⚙️ Réglages. **⚙️ Réglages reste là aussi à l'intérieur d'un dossier.**
- **Dossiers et sous-dossiers** avec couleur et **icône au centre** : symboles d'études et de sciences, et tout un groupe **médecine vétérinaire** (patte, chien, chat, cheval, vache, chèvre, lapin, oiseau, poisson, tortue, bactérie, virus, cœur, cerveau, poumons, stéthoscope, tube à essai, fiole, seringue, pilules, perfusion, thermomètre, ECG, blouse, fiche de soin, sonde d'écho, radiographie…), tous en monochrome. Ou n'importe quel emoji.
- **Forme des dossiers** *(collection Horizons 2026)* : dans la fiche d'un dossier, choisis **Classique** (le dossier habituel), **Pochette** (rabat et bouton pression), **Onglets** (intercalaires qui dépassent), **Classeur** (dos et anneaux), **Galet** (tuile douce façon icône d'app), **Boîte** d'archives (le couvercle déborde juste un peu), **Suspendu** (dossier suspendu à sa tringle), **Accordéon** (trieur à soufflets), **Tiroirs** (meuble à deux tiroirs), **Porte-documents**, **Élastiques** (chemise à élastiques en coin) ou **Carnet** (couverture à élastique). L'icône se pose **directement sur la forme**, sans fond clair, au milieu de la silhouette et à la **même taille sur toutes les formes**. Les six formes occupent **exactement la même place** ; toutes les icônes (symboles Apple, pictogrammes vétérinaires et de sciences) ont la **même taille apparente**, celle des pictogrammes de sciences et sont **centrées sur leur dessin** (centrage optique : une icône asymétrique ne paraît pas décalée), d'une **seule couleur** sans tache. Les couleurs sont rangées par famille ; sur une couleur claire, l'icône passe en foncé pour rester lisible. Nouveau groupe d'icônes **Matières et passions** (microbe, fossile, montagne, soleil, puzzle, jumelles, trophée, cinéma, musique, sport, café…). **50 icônes de sciences** dessinées pour Sidenotes, monochromes comme les pictogrammes vétérinaires, en six groupes :
  - *Biologie* : microscope, ADN, cellule, neurone, mitochondrie, chromosome, globules rouges, boîte de Petri, pipette, champignon, germination, arbre phylogénétique ;
  - *Anatomie* : os, crâne, dent, rein, foie, estomac, intestin, colonne vertébrale ;
  - *Chimie* : erlenmeyer, bécher, ballon, molécule, benzène, bec Bunsen, entonnoir, tableau périodique, cristal, compte-gouttes ;
  - *Physique* : aimant, onde, prisme, pendule, pile, radioactivité, ressort, lentille ;
  - *Terre et univers* : planète, fusée, télescope, volcan, géologie, comète, sismographe ;
  - *Mathématiques* : compas, rapporteur, intégrale, pi, graphique.

  Et **40 icônes de plus** pour les autres matières, dans le même style, en cinq groupes :
  - *Animaux* : mouton, cochon, poule, lapin, souris, abeille, canard, fer à cheval ;
  - *Lettres et langues* : plume, livre ouvert, parchemin, lettres, lunettes, marque-page, traduction, crayon ;
  - *Histoire et société* : amphore, couronne, château, balance de la justice, marteau de juge, pyramide, pièces de monnaie, urne de vote ;
  - *Vie étudiante* : cahier, trombone, punaise, sac à dos, réveil, post-it, calculatrice, surligneur ;
  - *Arts et sport* : pinceau, violon, piano, ballon de foot, raquette, vélo, médaille, chaussure de course.
- **Créer au bon endroit** : appui long sur un dossier › *Nouveau carnet dans ce dossier* ou *Nouveau sous-dossier*. Dans un dossier, le bouton ＋ propose aussi *Nouveau sous-dossier*.
- **Carnets** en couvertures colorées, avec une **police de titre** au choix (14 polices soignées, toutes intégrées à l'iPhone/iPad : SF, New York, Avenir Next, Charter, Georgia, Didot, Noteworthy…).
- **Nouveau carnet** : une grande fenêtre avec **aperçu en direct** de la couverture et de la première page. Tout se choisit en **vignettes** : couleur, style, **étiquette du titre** et police de couverture, **type de page** (ligné par défaut, vierge, quadrillé, pointillé ou **écriture clavier**), couleur du papier, **orientation** (portrait/paysage) et **sens de défilement**.
- **Étiquette du titre de la couverture** : *Auto* (celle du style, comme avant), **Carte**, **Pastille**, **Étiquette** (à bagage), **Ruban**, **Cadre**, **Aucune** (titre seul), **Cartouche** ou **Pastille fine**. La collection Studio ajoute Édition, Silence, Colophon et Intervalle aux six couvertures historiques. **Collection Horizons 2026** *([voir la planche](docs/design/proposals/collection-2026.html))* :
  - six couvertures en plus : **Aurore** (halo lumineux sur fond profond), **Bauhaus** (formes géométriques sur papier), **Topographie** (courbes de niveau), **Arche** (fenêtre en arche, soleil levant), **Onde** (vagues superposées) et **Risographie** (trame de points et grain d'impression) ;
  - six étiquettes en plus : **Onglet**, **Tampon**, **Ticket**, **Post-it**, **Givre** et **Trait** ;
  - **40 couleurs** de couverture en plus, rangées en familles : *Sarcelle*, *Bleu lumineux*, *Terre radiante*, *Fruits et fleurs*, *Neutres doux*. Sur ces nouveaux styles, le titre prend automatiquement l'encre (claire ou foncée) la plus lisible sur le fond. Chaque vignette montre la couverture telle qu'elle sera ; se change aussi plus tard (*Personnaliser la couverture…* ou, dans le carnet, *⋯ › Carnet*). Le titre de la couverture reste **net à tous les zooms**.
- **Bouton ⋯ en haut à droite** de chaque carnet ou dossier : favori, renommer, **Personnaliser la couverture…** (couleur, style, étiquette et police en vignettes, avec aperçu), déplacer, supprimer. L'étoile des favoris est en haut à gauche.
- **Sélection multiple** : appui long sur un carnet, bouton ✓ en haut, ou glisser à deux doigts. Une barre **centrée en bas** affiche, dans l'ordre : le nombre d'éléments, **Tout**, **Déplacer**, **Options** (quand un seul dossier est choisi : favori, modifier, nouveau sous-dossier), **Supprimer** (en rouge, à droite) et **Terminer**. Sur iPhone, seules les icônes restent si la place manque.
- Dans les menus ⋯, **Supprimer / Mettre à la corbeille** est toujours **tout en bas**, séparé des autres actions.
- **📄 Importer un PDF** (bouton ⬇︎📄 en haut) : choisis le fichier, donne un titre, ajoute une **couverture** si tu veux, puis *Créer*.
  - **Chaque page du PDF devient une page du carnet**, sur laquelle tu écris au stylet, **nette à tous les zooms** (texte et schémas du PDF dessinés à la finesse de l'écran).
  - L'import se fait **en arrière-plan** avec sa progression (« Import des pages : 12 / 80 ») : même un gros PDF ne bloque pas l'app.
  - Les pages tournées sont remises à l'endroit ; une page abîmée est importée en image plutôt que perdue.
  - Le **texte du PDF** est lu pour la recherche, les flashcards et l'IA. **PDF scanné** (sans texte dedans) : le texte est lu sur l'image des pages (« lecture du texte 5 / 30 »).
  - Un PDF d'iCloud Drive pas encore téléchargé est rapatrié automatiquement. En cas de problème, un message dit pourquoi (PDF protégé par mot de passe, fichier illisible…).
- **Corbeille** : les carnets supprimés y restent **30 jours** (glisse vers la droite pour restaurer).
- **Tire vers le bas** pour récupérer les changements faits sur l'autre appareil.

### Le carnet
- **Ouverture animée** : le carnet s'agrandit depuis sa couverture (iOS 18 et plus).
- Les pages **défilent à la suite**, **vers le bas** ou **sur le côté** (au choix : *⋯ › Défilement des pages*, mémorisé par carnet). Pince pour zoomer, avec une encre toujours nette ; **pince fort pour dézoomer** et voir plusieurs pages d'un coup.
- **Pages de taille fixe** : une page garde toujours son format (A4). Une image, une photo ou un texte trop grand collé ou agrandi **s'adapte à la page** (réduit, ou remonté dedans) au lieu de l'allonger. Rien n'est coupé ni supprimé : un long texte rétrécit sa police pour tenir.
- **Onglets** : ouvre **plusieurs carnets** et passe de l'un à l'autre d'un toucher (bouton **＋** à côté des onglets, ou *⋯ › Ouvrir un autre carnet*). Le **＋** permet de **parcourir les dossiers et sous-dossiers**, de chercher dans toute la bibliothèque (les carnets venus d'un PDF ont une petite icône) ou d'**importer un PDF** depuis Fichiers, ouvert directement dans un nouvel onglet. L'onglet actif a la couleur de la barre des outils ; le reste de la ligne (accueil, onglets, recherche, export, options) est d'un lavande plus foncé. Sur iPhone, les onglets apparaissent dès que deux carnets sont ouverts.
- **Tirer pour ajouter une page** : arrivé à la dernière page, continue de tirer. Une icône se remplit ; **relâche quand elle est pleine** et une nouvelle page **comme la dernière** est créée (même papier, même couleur, même orientation ; page de cours avec les mêmes cadres).
- **Type de page retenu** : la première page est **lignée** par défaut. Si tu changes le type d'une page (ou ajoutes une page d'un autre type), **toutes les nouvelles pages du carnet** prennent ce type.
- **Portrait ou paysage** : *⋯ › Passer la page en paysage*, ou plusieurs pages d'un coup depuis le volet des pages. L'orientation est **retenue pour les nouvelles pages du carnet**.
- **Sur iPad** : l'Apple Pencil écrit, le doigt fait défiler. **Sur iPhone** : un doigt écrit, deux doigts font défiler. Réglable dans *⋯ › Dessiner avec le doigt*.
- **La barre du haut**, lavande unie aux couleurs du logo, sur deux lignes :

| Ligne | À gauche | Au centre | À droite |
|---|---|---|---|
| **Onglets** | 🏠 Accueil, puis les **onglets** façon navigateur (nom du carnet ; petite flèche ⌄ pour le renommer ; ✕ pour fermer ; ＋ pour un nouvel onglet) | | 🔍 Rechercher (iPad), 📄＋ **Ajouter une page**, ⤴ **Exporter en PDF**, ⋯ **Options** |
| **Outils** | ▤ Volet des pages | ✋ ✒️ 🧽 ➰ T | 🖼 **Galerie photo**, 📷 **Photographier une diapo** |

- Juste dessous, une **barre flottante** : **Annuler / Rétablir**, le **stylo** (bille, plume ou pinceau, selon ton choix), le **surligneur**, la **gomme**, les couleurs, le bouton **＋ couleurs** et les épaisseurs.
  - Les icônes du stylo et du surligneur sont dessinées (feutre, stylo bille, plume, pinceau), toutes à la même taille, et **prennent la couleur choisie**.
  - **Afficher / masquer la barre** : touche l'outil déjà choisi dans la barre du haut (par exemple ✒️ quand tu écris) ; elle glisse vers le haut et disparaît. Touche-le encore : elle redescend. Choisir un autre outil l'affiche toujours. Tes pages ne bougent pas.
  - Les options du stylo (type, stabilisation…) : touche l'icône du stylo **dans la barre flottante**.
- **Fenêtres maison** : les fenêtres du carnet (ajout de page, options, couleurs, outils) sont unies, lavande claire, sans flou.
- **On ne quitte le carnet que par 🏠** : pincer ou glisser depuis le bord ne ramène plus à l'accueil par erreur.
- **Ajouter une page** (📄＋) : le premier bouton, **Comme cette page**, ajoute juste après celle que tu regardes une page **identique** : même papier (clavier, ligné, quadrillé…), même couleur (noir compris), même orientation, et pour une page de cours, les mêmes cadres. Si le **mode cours** est actif sur le carnet, le deuxième bouton, **Page de cours**, ajoute une page à cadres même depuis une page ordinaire. Sinon, choisis un autre papier : la **couleur du papier** (blanc, granuleux, crème), puis le **type** (vierge, ligné, quadrillé, pointillé, écriture clavier), chacun avec un **mini aperçu** ; le type de la page actuelle est déjà entouré. On peut aussi importer une **Image** ou un **PDF** (ajouté après la page affichée).
- **Volet des pages** (icône ▤ en haut à gauche) : les pages **par deux**, en miniature.
  - Touche une page pour y aller ; **maintiens-la puis glisse-la** pour la déplacer : un **trait vertical** montre où elle sera déposée.
  - **Marque-pages** : touche le ruban 🔖 d'une page. Le bouton 🔖 en haut du volet n'affiche que les pages marquées.
  - **Sous chaque page**, son numéro avec une petite flèche ⌄ : ajouter une page avant / après, copier (puis *coller après*, même dans un autre carnet), dupliquer, pivoter, **déplacer vers un autre carnet**, exporter (PDF ou PNG), **ouvrir une copie dans un nouvel onglet**, **effacer la page** et **mettre à la corbeille** (en rouge, avec confirmation).
  - **Sélection** (cercle coché ✓) : coche plusieurs pages, ou *Tout sélectionner*, puis **Exporter**, **Pivoter** ou **Plus** (marquer, déplacer, dupliquer, type de page, supprimer).
- **Onglets** : la croix ✕ ferme le carnet **tout de suite**, comme dans GoodNotes : il est enregistré au moment de la fermeture. Pendant que tu écris, l'enregistrement se fait tout seul **après 20 minutes depuis la première modification** (clavier et tableaux enregistrés rapidement).
- **Tableaux** (icône ▦ dans la barre des outils) : **glisse le doigt sur la grille** pour choisir la taille, active ou non la **ligne d'en-tête** et choisis sa couleur. Touche un tableau (au doigt) pour le sélectionner : sa barre propose **en-tête**, **couleur de l'en-tête**, **couleur des bordures**, + ligne, + colonne, **Écrire**, pivoter, dupliquer, supprimer. Tire un coin pour le redimensionner. On peut en mettre sur **n'importe quelle page, couverture comprise**.
- **Mode Objet** (séparé du lasso) : touche une image, une photo, une zone de texte ou un tableau. Il est sélectionné, quel que soit l'outil :
  - **doigt posé sur l'objet** : c'est l'objet qui se déplace (la page ne défile pas) ; **doigt ailleurs** : les pages défilent normalement, l'objet reste sélectionné ;
  - **coins** : agrandir / réduire en gardant les proportions (une zone de texte grandit **avec son texte**, comme l'aperçu pendant le geste) ;
  - **milieu des côtés** : seulement plus large, ou seulement plus haut (une photo s'étire ; une zone de texte s'élargit ou s'allonge, son texte se réorganise **sans changer de taille**) ;
  - zone de texte sélectionnée : **A− / A+** dans la mini-barre pour la taille du texte (de 6 à 72 pt) ;
  - poignée ronde pour **pivoter** (crans de 15°), du côté opposé à la mini-barre.
  - La mini-barre et les poignées restent **toujours dans la page**, donc toujours touchables, même pour un objet collé au bord.
  - Touche ailleurs pour revenir à ton outil. Le **lasso**, lui, sert à entourer des traits (et ce qu'ils contiennent).
- **Annuler / Rétablir** : grisés quand il n'y a rien à annuler ; fonctionnent aussi pour ce que tu tapes au clavier.
  - **Raccourcis tactiles** : **2 tapes rapides à deux doigts** = annuler, **à trois doigts** = rétablir. Désactivable dans *⋯ › Carnet*.
- **Copier, couper, coller** : sélectionne n'importe quoi (photo de diapo, image, zone de texte, tableau, encre au lasso), puis **📄 Copier** ou **✂️ Couper** dans sa mini-barre. Pour coller : maintiens une zone vide de la page, puis touche **Coller**. Ça marche sur la même page, sur une autre page, dans **un autre carnet** (même onglet ou autre onglet), et **vers d'autres apps** (Notes, Mail, GoodNotes… reçoivent l'image et le texte). Une image ou un texte copiés depuis une autre app se collent aussi. Ce qui est collé arrive sélectionné : glisse-le à sa place. iOS peut demander une autorisation lors du collage depuis une autre application.
- **Icônes des objets toujours à la même taille** : la mini-barre et les poignées d'une photo, d'une image, d'un texte ou d'un tableau gardent la taille des icônes de la barre d'outils, quel que soit le zoom.
- **Barres flottantes** : gris chaud uni, pour qu'elles se distinguent de la page.
- **Bulles d'aide** : sur tablette, on ne peut pas survoler une icône. **Appuie longtemps** sur une icône pour voir son nom et à quoi elle sert.
- **Indicateur de page** en bas (« 3 / 12 ») : touche-le pour voir toutes les pages.

### Les outils

| Outil | Ce qu'il fait | Astuces |
|---|---|---|
| ✋ **Naviguer** | Défiler (un doigt) et zoomer (deux doigts) **sans écrire** | Visible **seulement** si « Dessiner avec le doigt » est activé et qu'aucun Apple Pencil n'a été utilisé (sinon le doigt fait déjà défiler). |
| ✒️ **Stylo** | **Stylo bille** (par défaut), **stylo plume** ou **stylo pinceau** | Pour changer de type, touche l'**icône du stylo à gauche des couleurs** (ou touche à nouveau l'outil ✒️). **8 couleurs** favorites, défilables. **Touche une couleur déjà choisie** pour la changer. **Touche une épaisseur déjà choisie** pour ajuster son curseur (mémorisé). Sur iPhone, une seule pastille d'épaisseur ouvre les trois choix. |
| 🖍 **Surligneur** | Trait **fluo** rond, cumulatif, sous l'encre manuscrite | Dans la **barre flottante**, entre le stylo et la gomme : un feutre dont l'icône prend **la couleur du surligneur choisi**. Un toucher pour surligner, encore un pour ses options (**stabilisation**, **« Lignes droites »**). Touche le stylo de la barre flottante pour revenir à l'écriture. 10 couleurs fluo, 5 épaisseurs. |
| 🧽 **Gomme** | **Partielle** (par défaut) ou *trait entier* | **Double-tap sur l'Apple Pencil** pour passer à la gomme et revenir. |
| ➰ **Lasso** | Sélectionner, déplacer, **redimensionner** | Deux icônes : **contour libre** ou **rectangle** en pointillés. Le choix est mémorisé et l'icône de l'outil change avec. Ou touche une image, un texte ou une photo. **Coins : agrandir ; milieu des côtés : étirer**, sans changer l'épaisseur des traits. Mini-barre : couleur, dupliquer, supprimer. |
| 🔤 **Texte** (ABC) | Zones de texte au clavier | Touche la page pour en poser une : ✥ déplace, ↔ élargit, ↕ allonge (place pour écrire). Couleur et taille (A− / A+) en bas. Arrivée en bas de la page, la police s'ajuste pour que tout tienne ; A+ remonte la zone pour garder la taille choisie. Sur une **page de cours** (diapos), la zone va presque jusqu'au bord de la page, comme les diapos. |
| △ **Formes** | Lignes, cercles, rectangles, triangles parfaits | Trace la forme, puis **garde le stylet immobile une demi-seconde**. |
| ┄ **Pointillés** | Trait en tirets | Dans les options du stylo. |

### Écriture au stylet : le moteur maison ✍️
Dans les **options du stylo** (touche l'icône du stylo à gauche des couleurs) :

| Réglage | Effet |
|---|---|
| **Moteur : GPen T** (par défaut) | Le **moteur d'écriture maison** trace les trois stylos et le surligneur. |
| **Lissage du trait** (0 à 100 %) | Stabilise le tremblement de la main sur une longueur de trait : **0 %** tracé brut, **45 %** (réglage de départ) tremblement gommé, **100 %** courbes très arrondies, comme dans GoodNotes. Les angles restent nets, les lettres rondes gardent leur taille, la pointe reste sous le stylet. |
| **Lignes droites** | Chaque trait devient une ligne droite, affichée en direct entre ton point de départ et la pointe. |

Le moteur maison (GPen T) :
- **réactif** : la pointe du trait reste sous le stylet. L'app utilise tous les points du stylet (jusqu'à 240 par seconde) et les points **anticipés** par iPadOS (au plus 25 ms d'avance, ils ne sont jamais enregistrés dans le trait). Le trait s'affiche dès que le stylet bouge, sans attendre l'image suivante, à **120 images par seconde** sur les écrans ProMotion (60 en *Autonomie maximale*) ;
- **toujours fluide, même sur un très long trait** : seule la fin du trait est recalculée à chaque image, le reste est figé ;
- **stabilisation** : le lissage agit sur quelques pixels de trait (jusqu'à 6 à 100 %), quel que soit le nombre de points ; un cercle tracé à la main devient bien rond, la partie déjà écrite se stabilise pendant que tu avances, la pointe ne bouge pas ; les vrais angles et les retours (le haut d'un « n ») restent nets ;
- trait **net pendant l'écriture**, à tous les zooms (plus de crénelage avant de lever le stylet) ;
- **stylo bille** régulier, **stylo plume** dont le trait s'élargit ou s'affine selon le sens (comme un bec biseauté), **stylo pinceau** qui s'épaissit en appuyant ; l'épaisseur de la plume suit la direction mesurée sur au moins 1,5 pixel de trait (et non plus entre deux points voisins), donc le bruit du capteur ne crée plus de petites irrégularités ;
- aperçu et trait final **identiques** : pendant le geste, le trait est dessiné par le même moteur de rendu que le trait posé (PencilKit), avec les mêmes points et la même épaisseur. Rien ne change quand tu lèves le stylet.

**Autres réglages** : **sensibilité à la pression** et **détection de l'inclinaison** du stylet, chacune désactivable, dans les options du stylo et dans *Réglages › Pages › Écriture au stylet*.

**Formes et traits droits** : trace, puis **garde le stylet immobile une demi-seconde**. Le trait devient une ligne droite, un cercle, un rectangle ou un triangle, tout de suite visible. **Sans lever le stylet**, comme dans Procreate, tu peux encore l'ajuster : pour une ligne, le départ reste fixe et la fin suit la pointe ; pour une forme, elle tourne et s'agrandit avec toi.

**Moteur** : GPen T est le seul mode de tracé proposé. Les anciennes écritures restent lisibles et modifiables ; pression et inclinaison restent réglables.

**Épaisseurs identiques** : l'épaisseur choisie est la même avec les deux moteurs et pour les trois stylos (bille, plume, pinceau) ; les pastilles montrent la vraie taille.

**Gribouiller pour effacer** : fais **au moins 4 allers-retours serrés** en zigzag par-dessus un mot ou un trait, et il disparaît (le gribouillage aussi). Un message « Effacé par gribouillage » s'affiche : **Annuler** remet tout. L'écriture normale (même liée ou rapide) n'est jamais prise pour un gribouillage. Désactivable dans les options du stylo (*Gribouiller pour effacer*).

**Épaisseurs** : une **échelle commune** à tous les stylos (le chiffre = l'épaisseur visible du trait, en points de page) :

| Pastille | 1 | 2 | 3 (standard) | 4 | 5 |
|---|---|---|---|---|---|
| Stylos | 0,5 | 0,8 | **1,2** (stylo 0,5 mm) | 2 | 3,5 |
| Surligneur | 5 | 9 | **14** | 20 | 30 |

Le **curseur** de la barre flottante va de **0,1 à 60 pt** pour les stylos (1 à 80 pour le surligneur), avec autant de précision sur les traits fins que sur les épais. Les pastilles montrent la **vraie taille du trait** au zoom actuel. Les épaisseurs ont été remises à cette échelle une fois.

**Surligneur** 🖍 :
- **il colore sans jamais masquer** : comme un vrai surligneur fluo, il se mélange en mode **« produit »** (*multiply*) : le papier prend la couleur, l'écriture et le texte des diapos restent **foncés et nets**, juste légèrement teintés. Ça marche aussi sur ce que tu as écrit avant, et pendant le geste ;
- sur le papier **Nuit**, il passe simplement **sous** l'écriture (le mode produit le rendrait invisible) ;
- avec la **gomme**, surligneurs et écriture s'effacent pareil ;
- **10 couleurs fluo** pour mémoriser avec un code couleur : jaune fluo, citron vert, vert fluo, cyan, bleu électrique, violet, magenta, rose fluo, orange fluo, ambre. Les pastels d'avant sont dans la palette **Surligneurs doux** ;
- pointe **ronde**, trait régulier ; les passages qui se chevauchent dans un même trait ne foncent pas ; les **exports PDF et PNG** ont le même rendu ;
- **économe** : ce mélange n'est calculé que sur les pages qui ont du surlignage ;
- interrupteur **Lignes droites**, et le maintien pour un trait droit.

Astuce mémoire : une couleur par type d'information (jaune = définitions, vert = exemples, rose = à retenir pour l'examen, bleu = dates et chiffres…).

### Pages « écriture clavier » ⌨️
Pour taper ton cours au clavier, comme dans un traitement de texte, tout en gardant le stylet pour annoter.

1. Ajoute une page **Écriture clavier** (bouton ＋), ou choisis ce type à la création du carnet.
2. L'outil **Texte** devient **Clavier** ⌨️ et la barre flottante devient une **barre clavier** :

| Bouton | Effet |
|---|---|
| **Styles** | Comme dans Word : **Titre**, **Sous-titre**, **Titre 1**, **Titre 2**, **Normal**, **Citation**, **Légende**. Chaque style est affiché avec son vrai rendu ; il s'applique au paragraphe du curseur. |
| **Police** | 14 polices soignées, chacune **affichée avec un aperçu** dans sa propre écriture |
| **− 14 +** et curseur | Taille du texte : **−/+** d'un point, **curseur** rapide dans la barre (6 à 96 pt), et **touche le chiffre** pour les **tailles prêtes** (10, 12, 14, 16, 18, 20, 24, 28, 32, 40, 48, 64) et un grand curseur. |
| **B I U S** | Gras, italique, souligné, barré |
| ● | Couleur du texte |
| ≡ | Alignement : à gauche, centré, à droite, justifié |
| ↕ | Interligne : simple, 1,2, 1,5, double |
| ▤ | Marges du paragraphe : normales, moyennes, larges |
| • | Liste à puces |

3. **Insérer** (dans la barre clavier) : **saut de page**, **saut de section**, et trois **tables des matières** (simple, détaillée, numérotée) construites à partir de tes titres.
4. **Arrivé en bas de la page, le texte continue tout seul sur la page suivante** (créée si besoin, elle aussi en écriture clavier). Si tu effaces du texte, la suite remonte.
5. Pour **annoter au stylet**, choisis simplement le stylo ✒️ : l'encre se pose par-dessus le texte. Reviens sur ⌨️ pour taper.
6. Les nouvelles pages du carnet sont aussi en écriture clavier, tant que tu ne changes pas de type.

La police et la taille de départ se règlent dans **Réglages › Pages › Écriture au clavier**.

### Couleurs et palettes 🎨
Le rond **＋** à côté des couleurs du stylo (ou un 2e toucher sur une couleur) ouvre la fenêtre des couleurs. En haut, le **bandeau de tes couleurs rapides** : fais-le défiler du doigt vers la gauche ou la droite.

| Tu veux… | Tu fais… |
|---|---|
| Choisir une couleur | **Touche-la** dans le bandeau : un anneau l'entoure. |
| Déplacer une couleur | **Maintiens-la**, puis glisse-la : elle grossit, ses voisines s'écartent et un **trait vertical** montre exactement où elle sera posée. Lâche : elle glisse à sa nouvelle place. |
| Retirer une couleur | **Maintiens-la et glisse-la vers le bas**, jusqu'à la zone rouge *Glisse ici pour retirer* : la zone se remplit, lâche. Ou bien **Modifier**, puis ⊖. Il reste toujours au moins une couleur. |
| Créer une couleur | Le **cercle en pointillés ＋**, à la fin du bandeau : sélecteur complet avec **pipette**. |
| Ajouter la couleur d'une palette | *Ajouter des couleurs d'une palette* : touche une couleur pour l'ajouter (une coche apparaît), touche-la encore pour la retirer. *Tout ajouter* prend toute la palette, sans doublon. |
| Changer la couleur choisie | *Modifier la couleur choisie* : sélecteur complet, avec **pipette** pour prendre une couleur à l'écran. |
| Réorganiser dans la barre flottante | **Appui long** sur une couleur, puis glisse-la : un **trait vertical** montre où elle sera déposée. |
| Changer toutes les couleurs d'un coup | Touche une **palette** : elle remplace toutes tes couleurs rapides. |
| Ajouter toutes les couleurs d'une palette | **Glisse la palette vers la droite** (*Ajouter*), ou **maintiens-la** : *Ajouter ses couleurs à l'accès rapide*. |
| Supprimer ou dupliquer une palette | **Glisse la palette vers la gauche** : *Supprimer* (palettes perso seulement) ou *Dupliquer*. |
| Créer ta palette | *Enregistrer ces couleurs comme palette*. |

Les palettes sont rangées en deux groupes : **Mes palettes** d'abord, puis les **palettes standards**. Chaque groupe en montre deux ; *Voir toutes* ouvre le reste.

**Couleurs par défaut** : 16 encres et 10 surligneurs aux tons 2026 (encres profondes, tons naturels, quelques couleurs vives). Si tu avais gardé les anciennes couleurs par défaut, elles sont remplacées ; tes couleurs personnalisées restent.

**Palettes intégrées** : *Encres 2026*, *Surligneurs fluo*, *Surligneurs doux*, *Essentiels*, *Terre & nature*, *Pastels calmes*, *Vif moderne*, *Nuit*, puis les collections d'encres 2026.

**Collection Horizons 2026** : huit palettes en plus.
- Six palettes d'encres : *Sarcelle 2026*, *Bleu lumineux 2027*, *Terre radiante 2028*, *Chromatique* (huit teintes régulières de même luminosité), *Éditorial* (encres d'imprimerie) et *Fruits et fleurs*. Chaque encre reste lisible sur papier blanc comme ivoire (contraste d'au moins 4,5:1).
- *Néon doux (nuit)* : encres claires pour le papier « Nuit ».
- *Surligneurs 2026* : dix teintes vives.

Une palette intégrée n'est jamais modifiée : si tu changes, ajoutes ou supprimes une couleur, **une palette personnelle est créée** (« Ma palette 1 »…). Si tu utilises déjà une palette personnelle, elle est modifiée directement.
- Les couleurs par défaut des stylos, surligneurs, couvertures et dossiers suivent les tendances 2026 : tons calmes et naturels, encres profondes.

### Ajouter du contenu (boutons 🖼 et **+**)
- **🖼 Galerie photo** (barre des outils) : ta galerie **dans Sidenotes**, si tu lui en donnes l'accès :
  1. la première fois, touche **Donner l'accès à toute la galerie** (iOS te le demande ; choisis *Autoriser l'accès complet*) ;
  2. coche **plusieurs photos** (elles sont numérotées dans l'ordre), ou **Aujourd'hui** pour ne voir que celles du jour (les diapos prises en cours avec l'appareil photo de l'iPhone) ;
  3. choisis **Diapos (texte lu)** ou **Images**, puis **Ajouter**.
  - Sans accès (ou si tu préfères), c'est le sélecteur d'iOS : une photo à la fois. Réglable dans *Réglages › Photo › Galerie*. Pour changer l'accès plus tard : *Réglages de l'iPad › Sidenotes › Photos*. Sidenotes ne lit que les photos que tu ajoutes.
  - Une image simple se touche ensuite : sa mini-barre propose **Lire le texte**, et elle devient une diapo (texte lu, notes en marge), à la même place.
- **Papier Nuit** : une page presque noire, pour écrire en couleurs claires. Les aperçus de papier montrent vraiment les lignes, les carreaux ou les points.
- **📄 PDF** (*＋ › Importer un PDF (après cette page)*) : les pages du PDF sont ajoutées **juste après la page que tu regardes**, dans l'ordre. L'import se fait en arrière-plan (progression en haut de l'écran) : tu peux continuer à écrire.
- **Pages** : vierge, lignée, quadrillée, pointillée, ou avec un autre papier (blanc, granuleux, crème). La page s'insère **après celle que tu regardes**.
- **Photo d'une diapo** : comme le bouton 📷.
- **Diapo depuis la galerie** : même traitement (rognage et texte).
- **Image (sans texte)** : une image simple, à placer au lasso.

### La photo de diapo
La photo est **ajustée à la page** : elle ne l'agrandit plus démesurément.

**Le texte sous la photo** (texte lu et notes de l'IA) s'adapte tout seul :
- sa taille suit celle de la photo (une petite photo a un petit texte) ;
- s'il est long, il **rétrécit** pour que la photo et son texte tiennent sur **une page** (jusqu'à 6 pt minimum ; zoome pour lire). **Aucun texte n'est coupé** : avec un texte vraiment très long, c'est la photo qui se réduit pour tenir dans la page ;
- la taille de base se règle dans *Réglages › Pages › Texte sous les photos* (11 pt par défaut, pour une photo pleine largeur).

**Régler la taille du texte d'une photo, indépendamment de la photo** : touche la photo pour la sélectionner, puis :

| Tu veux… | Tu fais… |
|---|---|
| Agrandir ou réduire le **texte de la diapo** | Tire la petite poignée **Aa** à droite du texte : vers le bas = plus grand, vers le haut = plus petit. La taille s'affiche pendant le geste. |
| Agrandir ou réduire les **notes de l'IA** | Même chose avec la poignée **✨** à droite des notes. |
| Régler précisément | Bouton **Aa** de la mini-barre : un curseur pour le texte, un pour les notes (5 à 48 pt). |
| Revenir au réglage automatique | Dans ce même panneau, active **Automatique**. |

La taille choisie reste la même si tu agrandis ou réduis la photo.

Juste après la photo, elle est **déjà sélectionnée** : tire un coin pour la redimensionner, glisse-la pour la déplacer, ou utilise sa mini-barre. Plus tard, touche-la (en mode Lasso) pour la sélectionner à nouveau.

**Corriger le texte lu** : touche simplement le **texte sous la photo** (au doigt, quel que soit l'outil), et tu écris **directement sur la page**, le curseur là où tu as touché. Pas de fenêtre intermédiaire.

**Retrouver ses options** : touche la diapo **du doigt** (sans faire défiler), même en écrivant au stylo : elle se sélectionne avec sa mini-barre. Quand tu la désélectionnes (✓ ou toucher ailleurs), tu retrouves ton outil.

**Taille du texte** : le texte de la diapo a la **taille de police du document** (*Réglages › Pages*). Agrandir la photo, ou étirer une zone de texte par le milieu d'un côté, **ne grossit pas le texte** : la zone change de taille et le texte se réorganise. Pour grossir le texte d'une zone : tire un **coin**, ou **A+** dans sa mini-barre.

La mini-barre :

| Icône | Action |
|---|---|
| 📝 | Afficher ou masquer le texte reconnu |
| ✂️ | **Rogner** à nouveau : déplace les 4 coins ou les 4 côtés, avec une loupe ; **Auto** recherche de nouveau la diapo dans la photo originale. Si le contour est incertain, ajuste les poignées. |
| I | **Modifier le texte** : fusionner les lignes coupées, relire la photo |
| ✨ | **Assistant IA** sur cette diapo |
| 🗑 | Supprimer |

**Couleurs d'origine** : la photo garde exactement ses couleurs ; seule la perspective est redressée. La retouche (lumière et contraste, jamais les couleurs) est **désactivée par défaut** : *Réglages › Appareil photo › Retoucher la photo*, ou bouton **Netteté** au rognage.

**Détection de la diapo** : l'app note chaque rectangle trouvé dans la photo (forme de diapo 16:9 ou 4:3, même vue de côté ; taille ; pas le cadre de la photo) et garde le meilleur. Un écran lointain (fond d'amphi) est mieux trouvé.

### Lecture du texte de la diapo 🔤
**Par défaut, le texte n'est pas affiché sous la photo** (il est quand même lu, pour la recherche, les flashcards et l'IA). Pour l'afficher : *Réglages › Photos de diapo › Afficher le texte de la diapo sous la photo*, ou pour un seul carnet *⋯ › Carnet › Texte de la diapo sous la photo*. Touche **📝** dans la mini-barre d'une photo pour l'afficher sur cette photo seulement.

**Texte des schémas** (diapo avec un schéma et du texte) : *Garder le texte des schémas* (désactivé par défaut) garde les étiquettes du schéma dans le texte affiché ; désactivé, seul le texte de la diapo est affiché. Dans les deux cas, tout reste enregistré.

L'app retape le texte de la diapo **sans rien perdre** et dans le bon ordre :
- le **titre** d'abord, puis le texte **colonne par colonne**, même quand un schéma occupe la moitié de la diapo ;
- les phrases coupées par la largeur de la diapo sont **recollées** (« proto- / oncogenes » donne « proto-oncogenes ») ;
- les **étiquettes et légendes du schéma** sont gardées dans une section grise **« Texte du schéma »**, et le numéro de diapo à la fin (« Diapo 12 »).

### Placement automatique des diapos 📐
Par défaut, **sur la page que tu regardes** :
- la photo se pose sous ce qu'il y a déjà sur la page, s'il reste de la place ;
- sinon, en haut de la page (par-dessus) : glisse-la où tu veux ;
- elle s'adapte à la page (jamais plus grande qu'elle).

Autres choix dans **Réglages › Photos de diapo › Placement** :

| Choix | Ce qui se passe |
|---|---|
| **Sur la page affichée** (défaut) | Comme ci-dessus. |
| **Sous le contenu, sinon nouvelle page** | Sous ce qu'il y a déjà ; une nouvelle page est ajoutée s'il n'y a plus de place. |
| **Une par page, à la suite** | Chaque photo va à la fin du carnet, sur sa propre page, en haut, pleine largeur. |

### Notes en marge automatiques ✨
**Désactivées par défaut** : active-les dans *Réglages › Notes de l'IA*, ou pour un seul carnet dans *⋯ › Carnet*. Une fois activées, après chaque photo de diapo, l'IA ajoute toute seule sous la photo des **notes en marge**, dans une **zone de texte** à part (fond lavande léger, liseré à gauche) :

| Note | Ce qu'elle contient |
|---|---|
| 🔍 **Complément d'information** | Contexte, définitions des notions clés, un exemple concret |
| 💡 **Réexpliqué simplement** | La même chose en plus clair, avec une analogie si elle aide |
| 📊 **Le schéma expliqué** | Seulement s'il y a un schéma, un graphique ou un tableau |
| ✅ **Correction** | La solution détaillée si la diapo contient un exercice ; sinon les erreurs ou imprécisions repérées |

- **Page aérée** : sur la page, chaque note ne montre que **l'essentiel**, en 2 à 4 puces courtes. Le **détail complet** se déplie dans la fiche de la photo (bouton **I**).
- **Une seule requête IA par photo**, quel que soit le nombre de notes : c'est économe en quota.
- **Couper les notes de l'IA pour un carnet** : *⋯ › Carnet › Notes de l'IA après chaque photo*. Ce choix ne vaut que pour ce carnet (le réglage général reste dans les Réglages).
- **La zone de notes est indépendante de la photo** : touche-la pour la sélectionner (*Poser les notes dans la page* du volet IA la sélectionne directement), puis glisse-la pour la **déplacer** : elle reste où tu la lâches. Tire un **coin** pour la redimensionner avec son texte, ou le **milieu d'un côté** pour l'élargir sans changer la taille du texte. **A− / A+** dans la mini-barre règlent la taille du texte.
- **C'est du texte normal** : avec l'outil **Texte**, touche la zone pour écrire, corriger ou effacer ce que tu veux, comme dans n'importe quelle zone (plus de symboles `**`, plus de fond coloré). Une zone posée avant le 15/12/2026 devient du texte normal dès que tu la touches avec l'outil Texte, sans perdre un mot. Si l'IA refait les notes de la photo, une zone que tu as **modifiée est gardée telle quelle** (les nouvelles notes sont dans le volet IA) ; une zone jamais modifiée est mise à jour **là où tu l'as placée**.
- **Près du bas de la page**, le texte est réduit automatiquement pour que tout tienne (jusqu'à 6 pt). Sur une page de cours, cela n'arrive qu'à 4 pt du bas (au lieu de 40 pt). Remonte la zone ou élargis-la : le texte reprend sa taille. **A+** remonte la zone juste assez pour garder la taille choisie.
- Le bouton 📝 de la mini-barre de la photo **affiche ou retire** la zone de notes ; s'il n'y a pas encore de notes, il les **génère**. Les réponses de l'**assistant IA** ajoutées à la page arrivent elles aussi dans des zones de ce type.
- Les anciennes notes en cartes (versions précédentes) passent dans une zone de texte au premier toucher du bouton 📝.
- Pour **régénérer** ou **supprimer une note** : mini-barre de la photo › **I** (texte de la diapo).
- **Quand la diapo contient un schéma**, au choix (*Réglages › Notes en marge › Quand un schéma est détecté*) :
  - **schéma refait à neuf** : l'app le redessine elle-même, en vectoriel et en couleurs, avec **le même texte** que la diapo. C'est net à tous les zooms et dans le PDF, et gratuit (même requête que les notes) ;
  - **explication détaillée** : la note « 📊 Le schéma expliqué » s'affiche en entier, étape par étape, jusqu'à ce qu'il faut retenir pour l'examen ;
  - **les deux** (par défaut).

  La liste grise des étiquettes brutes est alors masquée ; elle reste enregistrée, donc rien n'est perdu.
- Pour choisir les types de notes ou couper l'automatique : **Réglages › Notes en marge**.
- **Langue et niveau** (*Réglages › Personnaliser l'IA*) :
  - notes en **français** même si la diapo est en anglais (les termes techniques d'origine sont gardés entre parenthèses), en anglais, ou dans la langue de la diapo ;
  - ta **filière** (« Médecine, 3e année »…), pour que l'IA adapte le niveau et le vocabulaire.

 > **Gemini automatique** : Flash-Lite pour les diapos courantes et Flash pour les schémas, exercices et tâches complexes. Le routage préfère les modèles texte/vision avec offre gratuite vérifiée ; une limite peut provoquer une reprise sur l'autre gamme Gemini. Les quotas réels varient selon le projet ; consulte Google AI Studio. Aucun autre fournisseur n'est utilisé automatiquement.
>
 > **Quota Gemini gratuit** : utilise un projet Google AI Studio non facturé. Le compteur de l'app est local, pas un relevé de quota. En mode « Compte ChatGPT », les notes ne sont pas automatiques : génère-les depuis la photo.

### Le compagnon 📎
Un **petit trombone avec des yeux** (sans fond), dans tes carnets : par défaut **à gauche, dans le vide à côté de la page** (contre le bord gauche s'il n'y a pas de place).

| Tu veux… | Tu fais… |
|---|---|
| Le déplacer | **Glisse-le** du doigt où tu veux : il reste là, dans tous tes carnets (position retenue). |
| Les options de la dernière diapo | **Touche-le** : décrire la diapo (notes de l'IA), afficher ou masquer son texte lu, corriger le texte, rogner, poser une question à l'IA, **aller à la diapo**. Sans diapo récente : *Photographier une diapo*. |
| Répondre à sa bulle | Après une nouvelle diapo (prise, lue depuis la galerie, ou reçue de l'iPhone), il demande parfois **« Tu veux décrire cette diapo ? :) »**. Touche la bulle : mêmes options. |
| Moins de bulles | La bulle n'apparaît pas tout le temps : **au plus une toutes les 2 minutes**, et elle disparaît toute seule après 8 secondes. Pour n'en avoir aucune : dans ses options, coupe *Bulles de temps en temps*. |
| Le voir faire une figure | De temps en temps (**pas souvent** : une fois toutes les 4 à 8 minutes environ), il fait une figure de quelques secondes : **danse disco** (une mini boule disco descend au-dessus de lui et tourne en projetant ses reflets ; avec ses petits bras, il pointe le ciel puis le sol), **yoga** (il déroule son tapis devant lui avec ses petits bras, saute dessus et fait un **salut au soleil** pendant qu'un petit soleil se lève, puis le tapis se réenroule), ou **chenille** (il bascule, son fil se **déroule à plat sur le sol**, rampe quelques pas et revient, puis **se réenroule** en trombone). Pour en voir une tout de suite : touche-le › **Fais une figure !** |
| Plus de figures | Coupe *Petites figures de temps en temps* dans ses options, ou dans *Réglages › App › Compagnon*. Si « Réduire les animations » est activé sur l'iPad, il n'en fait jamais. |
| L'afficher ou le cacher | **Réglages › App › Compagnon** (en haut) : *Afficher le compagnon*. Aussi dans un carnet : *⋯ › Carnet › Compagnon*, ou dans ses options : *Masquer le compagnon*. |

Il est économe : aucune animation en continu, juste un clignement des yeux de temps en temps, une figure de quelques secondes de temps en temps, et un petit saut quand il parle. Il se cache quand le volet des pages ou le volet IA est ouvert.

### Menu **⋯** (en haut à droite)
- **Cette page** : assistant IA, texte de la page, papier, dupliquer, supprimer.
- **Flashcards**, **page de couverture** (activer ou désactiver).
- **Exporter** : Goodnotes (bêta), PDF, PNG, carnet Sidenotes.
- **Rechercher** dans tout le carnet (diapos, zones de texte, réponses IA), **renommer**.

### Qualité pédagogique des réponses IA

Les prompts communs à Gemini et ChatGPT distinguent le cours, les compléments et les incertitudes. L'explication détaillée couvre les notions et mécanismes, conserve les termes d'origine, valeurs, unités et conditions utiles ; la transcription reste dans la langue source. Les flashcards visent un rappel actif par notion et respectent les préférences de langue. Le contexte OCR n'est plus coupé à 4 000 caractères ; les variantes éditées et retranscrites sont distinguées. Les réponses JSON restent compatibles avec les anciens carnets. Un refus de taille du fournisseur reste explicite. Une seule requête par diapo hors reprises ; les schémas vectoriels ne nécessitent pas de génération d'image payante. Qualité réelle à vérifier.

### Flashcards
1. **⋯ › Flashcards › Générer**.
2. Choisis les **pages** (actuelle, tout le carnet, ou une plage), le **nombre de cartes** (5 à 60) et des **consignes** si tu veux (« surtout les définitions », « niveau examen »…).
3. Le **coût** s'affiche avant de valider.
4. **Révision** : touche la carte pour la retourner, puis **Je sais** ou **À revoir**. À la fin, tu peux revoir seulement les cartes ratées.
5. Les cartes se **modifient** à la main, et le paquet s'**exporte** vers Anki ou Quizlet.

> Pour l'instant, l'IA lit le texte des diapos, tes zones de texte et les réponses IA, mais **pas ton écriture manuscrite**.

---

## ⚙️ Les réglages

Les réglages sont rangés en **onglets** en haut de l'écran :

| Onglet | Contenu |
|---|---|
| **Photo** | Flash, capture automatique, retouche de l'image, **accès à la galerie**, placement des diapos |
| **Pages** | Valeurs de départ des nouveaux carnets : papier, écriture au clavier (police, taille), moteur graphique, **mesure d'énergie** (manuelle ou **automatique**), **autotest du rendu** |
| **IA** | Fournisseur (Gemini par défaut), clés, notes en marge, images, coûts |
| **Données** | Emplacement de la bibliothèque (iCloud Drive), sauvegardes, **partage avec ton PC** (Wi-Fi, appareils jumelés) |
| **App** | **Compagnon** (afficher ou masquer, bulles), mises à jour, icône, thème |

### ⚡ Mesurer la consommation (Normal ou Metal)

Pour savoir quel moteur graphique use le moins ta batterie, l'app peut se mesurer elle-même, sans Mac :

1. Débranche l'iPad, fixe la luminosité et active le mode Avion (sinon le Wi-Fi fausse la mesure).
2. **Réglages › Pages › Mesure d'énergie** : choisis la durée (5, 15 ou 30 min) puis **Lancer la mesure**.
3. Ferme les réglages et **écris normalement** (toujours la même page pour comparer).
4. À la fin, un bandeau « Mesure d'énergie terminée » apparaît. Tu peux aussi arrêter plus tôt avec **Arrêter et créer le rapport**.
5. **Partager le dernier rapport** (ou Fichiers › Sur mon iPad › Sidenotes › Mesures d'énergie) : un fichier texte à envoyer à ChatGPT ou Claude.
6. Change le **moteur graphique** (même rubrique), rouvre le carnet et refais la même mesure.

| Ce que contient le rapport | Pourquoi |
|---|---|
| Batterie au début et à la fin, perte par heure | Le chiffre final, mais iPadOS le donne par paliers : il faut plusieurs mesures |
| Processeur de l'app (% d'un cœur) | Le plus précis sur 15 min : moins il y en a, moins l'app consomme |
| Mémoire, température, mode économie d'énergie | Pour repérer une mesure faussée (iPad chaud, économie activée) |
| Activité graphique Metal (travaux GPU/s, affichages/s) | Ce que fait réellement le moteur Metal ; « aucune » en mode Normal |
| Relevés toutes les 10 s | Le détail, à ouvrir dans un tableur (séparateur « ; ») |

Le rapport signale ce qui fausse la comparaison : iPad en charge, luminosité changée, moteur changé, arrêt anticipé, passage en arrière-plan. La mesure elle-même ne coûte presque rien (un relevé toutes les 10 s).

#### 🪄 Mesure automatique : tu ne touches à rien

Pour comparer les deux moteurs **à travail strictement égal**, l'app peut écrire elle-même :

1. Débranche l'iPad, fixe la luminosité, active le mode Avion.
2. **Réglages › Pages › Mesure automatique** : choisis la durée par moteur (5, 10 ou 15 min) puis **Lancer la mesure automatique**.
3. Les réglages se ferment. Un carnet « Mesure d'énergie automatique » s'ouvre et l'app y écrit toute seule, à la vitesse d'une main, toujours la même page. **Ne touche à rien** : un bandeau en haut indique la phase et le temps restant, avec un bouton **Arrêter**.
4. L'ordre est **Normal → Metal → Metal → Normal** : la chauffe de l'iPad et la baisse de la batterie pèsent autant sur chaque moteur. Chaque phase repart d'une page vide.
5. À la fin, le carnet de test est **supprimé**, ton moteur habituel est remis, et un bandeau « Mesure automatique terminée » apparaît.
6. **Partager la mesure automatique** (même rubrique) : un tableau Normal / Metal / écart (processeur, travaux de la carte graphique, images, batterie, température, mémoire), suivi des relevés.

| Durée choisie | Durée totale | Conseil |
|---|---|---|
| 5 min par moteur | ≈ 12 min | Pour essayer |
| 10 min par moteur | ≈ 22 min | Bon compromis |
| 15 min par moteur | ≈ 32 min | Le plus fiable pour la batterie |

L'écran reste allumé pendant la mesure (pas de veille automatique). Si l'app passe en arrière-plan ou si tu touches **Arrêter**, la mesure s'arrête proprement et le rapport indique ce qui a été mesuré.

### 🩺 Autotest du rendu (vérifier le moteur Metal sur ton iPad)

Les tests automatiques sur GitHub tournent sur un iPad **simulé**, qui ne sait pas exécuter le moteur Metal. L'autotest vérifie donc, **sur la carte graphique de ton iPad**, ce que GitHub ne peut pas vérifier :

1. **Réglages › Pages › Autotest du rendu** › **Lancer l'autotest**.
2. Garde l'app ouverte environ 30 s (une barre indique la vérification en cours).
3. Lis le résumé (par exemple « 22 réussis · 0 échec »), puis **Partager le rapport d'autotest** pour l'envoyer à ChatGPT ou Claude.

| Ce qui est vérifié | Comment |
|---|---|
| **Repos** | Pendant 3 s sans rien toucher, l'app ne doit rien demander à la carte graphique (sinon elle use la batterie pour rien) |
| **Trait en direct** | Le trait dessiné par la carte graphique est comparé pixel par pixel à un calcul de référence fait par le processeur, en cours de geste et à la fin |
| **Surligneur, gomme, lasso, cache des pages, miniatures** | 20 vérifications précises (couleurs exactes, ordre des couches, mode sombre, mémoire libérée, aucun travail en double) |
| **Temps mesurés** | Temps d'une image du trait en direct (le budget est de 8,33 ms à 120 images/s) et d'une page surlignée, avec la carte graphique et avec le processeur |

Bon à savoir :

- L'autotest dessine **uniquement des images de test** : tes carnets ne sont ni lus ni modifiés, et le rapport ne contient ni tes notes ni tes images.
- Il fonctionne quel que soit le moteur choisi (Normal ou Metal) : il teste directement les pièces du moteur Metal.
- Il n'est pas disponible pendant une mesure d'énergie (il fausserait les relevés).
- Un **échec** n'abîme rien : envoie simplement le rapport, il indique la vérification et la ligne en cause.
- Le rapport est aussi dans **Fichiers › Sur mon iPad › Sidenotes › Autotests du rendu**.

---

## 🤖 L'assistant IA et ce qu'il coûte

Il propose cinq actions : **décrire** les images et schémas, des **compléments** d'information, des **substituts** (explication plus simple, analogie, schéma redessiné), des **idées d'illustrations**, et une **question libre**. Chaque réponse peut être **ajoutée à la page**.

Trois modes utilisables et un mode historique, dans **Réglages › Assistant IA** :

| Mode | Prix | Images générées | Ce qu'il faut |
|---|---|---|---|
| **GitHub Models (historique)** | Service retiré | ❌ | Ancien réglage conservé ; ne plus utiliser. |
| **Google Gemini** (par défaut) | **Gratuit** dans les limites Free Tier de ton projet | ❌ pour les modèles texte | Clé d'un projet Google AI Studio non facturé. |
| **Mon compte ChatGPT** | **Inclus** dans ton abonnement | ❌ | Un raccourci iOS à créer une fois. Le guide est dans les Réglages. |
| **API OpenAI** | **Payant à l'usage** : ≈ 0,015 € par action, ≈ 0,04 € par image | ✅ | Une clé API (platform.openai.com) |

- Chaque bouton affiche son prix : « Gratuit », « Inclus » ou « ≈ 0,015 € ».
- En mode API, l'app affiche le **coût réel** de chaque réponse et le **total du mois**. Tu peux fixer un **plafond mensuel**.
- Une clé API facultative permet d'activer **seulement les images** tout en restant en mode gratuit pour le reste.
- La photo et le texte de la diapo ne sont envoyés **que quand tu lances une action**.
- Si un modèle devient indisponible, l'app peut essayer un autre modèle du même fournisseur. Les choix automatiques Gemini restent limités aux modèles texte/vision dont l'offre gratuite a été vérifiée ; le catalogue et la saisie manuelle restent disponibles. Aucun basculement automatique vers l'API OpenAI payante.

### Choisir les modèles (texte et images)
Dans **Réglages**, chaque modèle se choisit dans un **vrai sélecteur** :
- la liste est **récupérée directement chez le fournisseur** (Google, OpenAI, GitHub) avec tes clés, et **actualisée chaque jour** : les nouveaux modèles apparaissent tout seuls ;
- pour chaque modèle : son nom, son prix (gratuit, ou estimation) et s'il sait lire la photo de la diapo ;
- une recherche, un bouton **↻ Actualiser**, et un champ **« Autre »** pour taper un nom à la main ;
- **Images** : choisis le fournisseur (**OpenAI** ou **Google Gemini**) puis le modèle. Chez Google, la génération d'images n'est souvent pas comprise dans le quota gratuit (voir ai.google.dev). « Redessiner un schéma » reste réservé à OpenAI.

### Obtenir la clé Gemini gratuite
1. Ouvre **[Google AI Studio](https://aistudio.google.com/apikey)** et connecte-toi avec ton compte Google.
2. Touche **Get API key › Create API key** et copie la clé (elle commence par « AIza »).
3. Dans **Réglages › Assistant IA**, choisis **Google Gemini** et colle la clé.

> Ne lie pas de carte bancaire au projet Google : tu restes dans la formule gratuite, sans risque de facture. En formule gratuite, Google peut utiliser tes contenus pour améliorer ses modèles.

### Ancien mode GitHub Models
Le service est retiré depuis le 30/07/2026 selon la [documentation GitHub](https://docs.github.com/en/github-models). Les anciennes préférences sont conservées ; choisis Gemini ou ChatGPT. L'application n'utilise plus GitHub Models en secours automatique.

---

## 📘 Continuer dans GoodNotes

### Nouveau carnet Goodnotes (bêta)

Dans ton carnet, ouvre **⋯ › Exporter › Goodnotes (bêta)**, confirme puis ouvre le fichier `.goodnotes` dans Goodnotes comme un nouveau carnet. L’export est local, sans compte ni API, et ne modifie pas les pages originales. Les traits et surligneurs sont des objets Goodnotes ; les images et zones de texte non pivotées peuvent être modifiées. Le fond PDF reprend le vrai papier Sidenotes jusqu’aux bords ; les tableaux, légendes, pages clavier, schémas et pages contenant des objets pivotés restent dans ce fond pour préserver leur rendu. Les traits utilisent une largeur constante par segment visible, le surligneur une transparence de 50 %, et la décoration des zones IA peut différer. Le prototype a été validé sur appareil (7/7) et le fichier produit par l’encodeur Swift s’ouvre sur la tablette de l’utilisateur. L’export réel depuis Sidenotes doit encore être testé. Garde le PDF et le `.sidenotes` pour les documents importants. Les métadonnées cachées, conversations IA, flashcards et historique ne sont pas transférés.

### PDF

Choisis **PDF** dans le même menu ou touche le bouton d’export dans la barre du haut. Le fichier généré s’ouvre dans un aperçu natif : défile et zoome pour vérifier les pages, puis **Partager** pour l’enregistrer ou l’envoyer. **Fermer** quitte l’aperçu sans partage. Le PDF peut toujours être importé manuellement dans Goodnotes. L’ancienne fonction d’envoi des seules nouvelles pages a été supprimée à ta demande ; la sélection manuelle de pages reste possible.

Ce qu'il faut savoir :
- Le PDF contient un **sommaire** (onglet « Plan » de GoodNotes), avec une entrée par page titrée par la diapo.
- Le papier ligné ou quadrillé te permet de continuer à écrire dans GoodNotes.
- Tes traits Sidenotes arrivent comme une **image** dans GoodNotes : tu peux écrire par-dessus, mais pas les modifier. C'est le cas de tout PDF importé dans GoodNotes.

**Autres exports** : **PDF**, **PNG** (une image par page) et **Carnet Sidenotes** (`.sidenotes`, modifiable et réimportable).

---

## 🔐 Tes données : synchro et sécurité

**Objectif : ne jamais rien perdre, sans y penser.**

| Protection | Ce qu'elle fait |
|---|---|
| **Bibliothèque dans iCloud Drive** | Tes carnets vivent **hors de l'app** : ni une suppression ni une réinstallation ne les touche. |
| **Réinstallation transparente** | L'emplacement est mémorisé dans le **trousseau** de l'iPhone, qui survit à la suppression de l'app. À la réouverture, tout revient, réglages compris. Au pire, l'app te demande **une fois** de resélectionner le dossier. |
| **Une page = un fichier** | Écrire sur des pages différentes sur l'iPhone et l'iPad en même temps ne crée **jamais** de conflit. |
| **Fusion automatique** | Si la **même page** est modifiée des deux côtés, les deux versions sont **fusionnées** : traits, textes, images et photos des deux appareils sont gardés. |
| **Synchro en direct** | Les changements de l'autre appareil apparaissent en quelques secondes, avec le message « Mis à jour depuis l'iPad ». |
| **Présence** | « Aussi ouvert sur l'iPad » s'affiche sous le titre du carnet. |
| **Page protégée** | Une page supprimée d'un côté pendant que l'autre la modifie est **conservée**. |
| **Conflits iCloud** | Deux appareils modifiés hors ligne : les versions sont détectées et fusionnées. |
| **Appareils pas à jour** | Un appareil resté sur une version plus ancienne (le Mac, par exemple, mis à jour à part) ouvre en **lecture seule** les carnets créés ou modifiés par une version plus récente, avec un bandeau : il ne réécrit jamais ce qu'il ne connaît pas. Mets-le à jour pour les modifier. Protection active à partir de cette version : mets le Mac à jour une fois avec elle. |
| **Corbeille** | 30 jours pour restaurer un carnet. |
| **Copie sur ton PC** | Avec Sidenotes pour PC, chaque carnet est aussi copié en PDF et en `.sidenotes` sur ton PC Windows, avec ses anciennes versions ([Sur PC Windows](#-sur-pc-windows--tes-carnets-copiés-tout-seuls)). |
| **Sauvegardes `.sidenotes`** | Archive des carnets modifiés dans le même cycle de 20 minutes que l'enregistrement, avec la **version précédente**. Les copies manuelles horodatées sont indépendantes de la rotation. Le dossier se règle dans *Réglages › Sauvegardes* ; choisis-en un hors de l'app. |

**Choisir un dossier** (bibliothèque ou sauvegardes) : dans la fenêtre Fichiers, **entre dans le dossier** (touche-le), puis touche **Ouvrir** en haut à droite. La bibliothèque est rangée **directement dans ce dossier**, sans sous-dossier caché. Astuce : crée d'abord un dossier vide « Sidenotes » dans iCloud Drive.

**Avant une mise à jour** : Sidenotes crée une copie externe distincte de la bibliothèque, vérifie les tailles et les médias référencés, puis bloque le partage du lien de mise à jour dans l'app en cas d'erreur. Ce contrôle ne garantit pas la présence des fichiers manquants avant la copie. Si les accès au trousseau, à la caméra ou aux dossiers changent, l'app signale les écarts détectables après installation. Les clés API ne sont pas exportées. Une installation lancée directement depuis Sideloadly contourne cette sauvegarde préalable : fais une sauvegarde dans l'app avant.

**Enregistrement courant et sauvegardes** : l'échéance unique de 20 minutes commence au premier changement, sans compteur d'objets. Le même cycle enregistre le carnet et, si activée, son archive automatique. Clavier, tableaux et écritures techniques nécessaires conservent leurs protections. Fermer un onglet, quitter le carnet, perdre le focus ou franchir les seuils de batterie 5 % et 1 % (si iOS les signale) avance l'échéance. Le bouton à côté de Pages enregistre le carnet et crée une copie manuelle horodatée dans « Sauvegardes manuelles », même si les archives automatiques sont désactivées. Réglages permet aussi de sauvegarder manuellement tous les carnets. Ces fichiers ne tournent pas avec les deux versions automatiques. Une extinction brutale, une fermeture forcée ou un crash peuvent perdre les modifications encore en mémoire. Les copies avant mise à jour restent indépendantes.

**Restaurer une sauvegarde** : *Mes carnets › + › Importer un carnet*, puis choisis le fichier `.sidenotes`.

---

## 🛟 Problèmes fréquents

<details>
<summary><b>Caméra déportée : l'iPhone ne se connecte plus à l'iPad / « Carnet non choisi »</b></summary>

1. Sur l'iPhone, touche **Reconnecter** : l'iPad propose à nouveau le carnet ; accepte-le sur l'iPad.
2. Des photos prises pour **un autre carnet** sont gardées à part sur l'iPhone (section *Photos en attente pour d'autres carnets*). Touche le menu ⋯ de la ligne pour les **envoyer dans le carnet ouvert**, les **garder dans Fichiers** ou les **supprimer**. Quand tu acceptes un nouveau carnet, l'iPhone te propose aussi « Envoyer aussi les photos en attente dans ce carnet ».
3. Toujours bloqué : **Oublier** l'iPad sur l'iPhone, puis reconnecte-toi et compare le code ; il suffit d'oublier d'un seul côté.
4. Seule une photo **pas encore enregistrée sur l'iPhone** empêche de changer de carnet : réessaie-la ou abandonne-la d'abord.
</details>

<details>
<summary><b>Caméra déportée : des photos attendaient un carnet qui a été supprimé</b></summary>

Rien n'est perdu : les photos restent sur l'iPhone.
1. Sur l'iPad, ouvre **un autre carnet** en réception (« J'écris, les diapos arrivent »), puis touche **Reconnecter** sur l'iPhone.
2. L'iPhone affiche « Carnet supprimé sur l'iPad » (ou « dans la corbeille ») à côté des photos concernées.
3. Choisis : **Envoyer ce carnet et les photos en attente** (dans le carnet ouvert), **Garder dans Fichiers** (*Fichiers › Sur mon iPhone › Sidenotes › Photos en attente › nom du carnet*), ou **Supprimer**.
4. Le carnet est seulement dans la corbeille ? **Restaure-le** sur l'iPad et rouvre-le en réception : les photos partent toutes seules.
</details>

<details>
<summary><b>Mode cours : une diapo est décalée par rapport aux autres (surlignages à côté du texte)</b></summary>

C'est une diapo **libre** (collée, ou sortie de son cadre) qui a glissé, souvent sous la paume pendant l'écriture au stylet. Depuis le 14/12/2026, la main posée ne déplace plus rien (RG-175). Pour la remettre en place :
1. Touche la diapo avec l'outil Objet, puis le bouton **Mettre dans un cadre** (icône cadre en pointillés) : elle reprend le premier cadre libre de la page.
2. Ou maintiens-la d'un doigt et lâche-la **au centre** du cadre voulu.

Ton écriture et tes surlignages restent à leur place : une fois la diapo revenue dans son cadre d'origine, ils retombent sur le texte.
</details>

<details>
<summary><b>L'app a planté : comment aider à trouver la cause ?</b></summary>

Depuis le 14/12/2026, l'app range un rapport dans **Fichiers › Sur mon iPad (ou iPhone) › Sidenotes › Diagnostics** (fichiers « Plantage … » ou « Blocage … », souvent le lendemain : iOS les livre en différé). Tu peux aussi aller dans **Réglages › Confidentialité et sécurité › Analyses et améliorations › Données d'analyse** et chercher les lignes qui commencent par « Sidenotes ». Partage le fichier : il ne contient pas tes notes.
</details>

<details>
<summary><b>Mode cours : trop de photos, ou des diapos manquées</b></summary>

Touche 🎛 (*Sensibilité de la capture*) dans l'écran de la caméra du cours.
- **Trop de photos** (animations, puces qui apparaissent une à une) : déplace le curseur vers *Peu sensible*.
- **Diapos manquées** (petites modifications de texte) : déplace-le vers *Très sensible*.

Regarde la jauge pendant quelques diapos pour placer le seuil entre « même diapo » et « nouvelle diapo ». **Réglage d'origine** annule tout.
</details>

<details>
<summary><b>L'écriture au stylet ne paraît pas fluide ou tremble</b></summary>

1. **Profil d'énergie** : en *Autonomie maximale*, le trait s'affiche à 60 images par seconde. *Équilibré* ou *Performance* l'affichent à 120 sur les iPad ProMotion.
2. **Tremblement** : monte le **Lissage du trait** (options du stylo) vers 60–80 %. Les angles restent nets et la pointe reste sous le stylet.
3. **Pages très surlignées en mode Normal** : le trait en cours y demande plus de calcul. Le mode Metal 4 (Réglages › Pages) est fait pour ces pages.
4. Fais une **mesure d'énergie** (Réglages › Pages) pendant que tu écris et envoie le rapport : il montre si l'iPad chauffe ou si l'app est très sollicitée.
</details>

<details>
<summary><b>Mesure d'énergie : « Batterie : non disponible » ou batterie qui ne bouge pas</b></summary>

iPadOS donne le niveau de batterie par paliers : sur 15 min, il peut ne baisser que de quelques points, voire pas du tout. Compare surtout la ligne **Processeur de l'app** et l'**activité graphique**, et refais chaque mesure deux fois. Si l'iPad était branché, le rapport l'indique : la batterie n'est alors pas interprétable. Si la mesure s'arrête au bout de quelques secondes avec « Mesure trop courte », relance-la et laisse-la tourner.
</details>

<details>
<summary><b>Mode cours : « Caméra en pause » s'affiche</b></summary>

Une autre app utilise la caméra (FaceTime, appareil photo), Sidenotes est en Split View / Slide Over, ou l'iPhone est trop chaud. La caméra reprend toute seule dès que la cause disparaît : repasse Sidenotes en plein écran, ferme l'autre app, ou laisse l'iPhone refroidir (hors du soleil, sans coque, branché sur un chargeur lent). Les photos déjà prises sont conservées. Si le message « Caméra arrêtée par le système » reste affiché, quitte puis rouvre la caméra.
</details>

<details>
<summary><b>Mode cours : l'iPhone tiendra-t-il tout le cours ?</b></summary>

Pose l'iPhone et ne le touche plus : après 20 s l'écran s'assombrit, l'aperçu se fige et la caméra ralentit, mais chaque nouvelle diapo est toujours prise. L'iPhone ne se verrouille pas tant que la caméra du cours est ouverte (s'il se verrouille, la caméra s'arrête : iOS ne permet pas de filmer écran verrouillé). Pour plus de 2 h, branche-le si possible. L'autonomie réelle reste à mesurer sur ton iPhone (test COURS-12).
</details>

<details>
<summary><b>L'app ne s'ouvre plus / « n'est plus disponible »</b></summary>

C'est l'expiration de 7 jours du compte Apple gratuit. Renouvelle sa signature avec Sideloadly ou réinstalle-la par-dessus, sans supprimer l'app, avec le même compte Apple et le même identifiant d’application. Les carnets stockés dans iCloud Drive restent accessibles si leur dossier est intact.
</details>

<details>
<summary><b>Après réinstallation, la bibliothèque est vide</b></summary>

L'app te propose « Retrouve ta bibliothèque ». Choisis le dossier **Sidenotes Library** dans iCloud Drive et tout revient. Sinon : *Réglages › Bibliothèque › Changer de dossier*.
</details>

<details>
<summary><b>Je ne vois pas les changements faits sur l'iPad</b></summary>

iCloud met parfois quelques secondes, voire une minute, à recopier. Dans un carnet, l'app vérifie toutes les 4 secondes. Dans la bibliothèque, **tire vers le bas**. Vérifie que les deux appareils utilisent bien le même dossier (*Réglages › Bibliothèque*).
</details>

<details>
<summary><b>Sur iPhone, mon doigt écrit quand je veux défiler</b></summary>

Touche **✋ Naviguer**, en premier dans la barre d'outils : un doigt fait alors défiler, deux doigts zooment, et rien ne s'écrit. C'est l'outil actif à l'ouverture d'un carnet sur iPhone. Pendant que tu écris (✏️), tu peux aussi défiler avec **deux doigts**.
</details>

<details>
<summary><b>Sur PC : mon iPad n'apparaît pas dans « Tes appareils »</b></summary>

Vérifie dans l'ordre :

1. Sur l'iPad, **Sidenotes est ouvert** (pas en arrière-plan) et *Réglages › Données › Partage avec ton PC* affiche « Visible sur ton Wi-Fi ».
2. Le PC et l'iPad sont sur le **même Wi-Fi**, et ce n'est pas un Wi-Fi d'école, d'université ou public (ils isolent les appareils). Essaie à la maison, ou avec le partage de connexion de ton téléphone.
3. Sur l'iPad : *Réglages de l'iPad › Confidentialité et sécurité › Réseau local* : **Sidenotes** doit être activé.
4. Sur le PC : le réseau Wi-Fi doit être réglé en **réseau privé** (*Paramètres › Réseau et Internet › Wi-Fi › ton réseau › Réseau privé*), et le pare-feu doit autoriser Sidenotes.
</details>

<details>
<summary><b>Sur PC : « jumelage à refaire »</b></summary>

L'iPad a oublié ce PC (bouton **Oublier**, ou réinstallation de l'app ; sur Mac, à chaque fermeture de l'app). Clique sur **Jumeler** et compare le code. Les carnets déjà copiés restent sur le PC.
</details>

<details>
<summary><b>Sur PC : Windows bloque Sidenotes.exe</b></summary>

« Windows a protégé votre ordinateur » : clique sur **Informations complémentaires**, puis **Exécuter quand même**. Si ton antivirus le met en quarantaine, restaure-le : l'exe est compilé par GitHub à partir du code de ce dépôt.
</details>

<details>
<summary><b>Sur Mac : « Sidenotes ne peut pas être ouvert » ou « est endommagé »</b></summary>

macOS se méfie des apps qui ne viennent pas de l'App Store. Essaie dans l'ordre :

1. **Clic droit sur Sidenotes › Ouvrir**, puis **Ouvrir**.
2. **Réglages Système › Confidentialité et sécurité**, tout en bas : **Ouvrir quand même**.
3. Si macOS dit encore « endommagé » : ouvre l'app **Terminal**, colle `xattr -dr com.apple.quarantine /Applications/Sidenotes.app`, appuie sur Entrée, puis relance Sidenotes. Cette commande retire seulement l'étiquette « téléchargé sur Internet ».
</details>

<details>
<summary><b>Sur Mac, mes clés d'IA ont disparu</b></summary>

C'est normal sur Mac : elles restent en mémoire jusqu'à la fermeture de l'app (voir [Sur Mac](#-sur-mac-la-même-app)). Ressaisis-les dans *Réglages › Assistant IA*. Sur iPhone et iPad, elles restent enregistrées dans le trousseau.
</details>

<details>
<summary><b>Une page ancienne est plus longue que les autres</b></summary>

Les pages ont maintenant une taille fixe. Une page qui s'était allongée avant (photo ou encre posées plus bas) **garde sa longueur** pour ne rien cacher. Remonte ce qui dépasse (touche-le et glisse-le) : la page reprend sa taille normale.
</details>

<details>
<summary><b>Mon carnet « Écriture clavier » ne me laisse pas taper sur la première page</b></summary>

Corrigé : à l'ouverture, ses pages vierges redeviennent de vraies pages clavier. Choisis l'outil **Abc** (⌨️) et touche la page.
</details>

<details>
<summary><b>La diapo est mal recadrée</b></summary>

Touche la photo, puis ✂️ : déplace les coins (la loupe aide), ou touche **Auto** pour revenir à la détection, ou **Tout** pour garder la photo entière.
</details>

<details>
<summary><b>Le texte reconnu a des lignes coupées</b></summary>

Touche la photo, puis l'icône **I**, puis **Fusionner les lignes**.
</details>

<details>
<summary><b>« Limite gratuite GitHub Models atteinte »</b></summary>

C'est le quota journalier gratuit. Réessaie plus tard, ou passe temporairement en mode *Compte ChatGPT* dans les Réglages.
</details>

<details>
<summary><b>La photo de la diapo est surexposée ou floue</b></summary>

Garde le **flash désactivé** (il se reflète sur l'écran ; c'est le réglage par défaut). **Touche la diapo** à l'écran pour faire la mise au point, et utilise le **zoom** plutôt que de te rapprocher en biais.
</details>

---

## 🛠 Pour les curieux : comment c'est fait

**Énergie** : [`docs/AUDIT_ENERGIE_RENDU.md`](docs/AUDIT_ENERGIE_RENDU.md) décrit ce qu'il faut changer pour que l'option *Moteur graphique › Metal* rende toute l'app ultra économe en batterie tout en restant fluide (120 Hz au stylet, netteté intacte). Depuis le lot RTI-08, le trait en direct du mode Metal ne crée plus de texture ni de tampon à chaque image : il réutilise une petite réserve bornée, vidée en arrière-plan. Depuis RTI-09 et RTI-10, le trait en direct et l'affichage gardent aussi leur liste de ressources GPU (« ensemble de résidence ») d'une image à l'autre et ne la mettent à jour que si elle change. Il donne le contrat du mode Metal, l'architecture cible tout-GPU, un plan en cinq lots et les mesures à faire. Il analyse aussi pourquoi le mode Metal actuel n'économise pas encore.

**Tests** : la batterie de tests de l'app est dans [`docs/TESTS.md`](docs/TESTS.md) : un **test rapide** (≈ 20 min, à faire à chaque nouvelle version) et une **campagne complète** (≈ 2 h), avec un journal où noter les résultats. Une partie des vérifications tourne toute seule à chaque compilation. La campagne iPad simulé compile une seule fois les binaires de test puis les répartit en quatre groupes indépendants de durées voisines (compagnon/couvertures, dessin/barre avec les tests d'encre, mode cours, clavier/volets), sans retirer de scénarios. Les attentes des tests guettent l'état réel de l'écran plutôt que des pauses fixes, quand la pause ne fait pas partie du scénario. La validation globale exige la réussite de chaque groupe ; les groupes en échec sont relançables indépendamment.

100 % natif Apple : **SwiftUI**, **PencilKit** (encre), **Vision** (détection de la diapo et lecture du texte, sur l'appareil), **Core Image** (redressement et netteté), **AVFoundation** (caméra), **PDFKit**.

```
Sidenotes/
├── App/            Point d'entrée, synchro au retour dans l'app
├── Models/         Données : carnets, pages, éditeur, bibliothèque
├── Services/       Caméra, vision, IA, export, synchro, sauvegardes, stockage
└── Views/          Écrans : bibliothèque, carnet, lasso, flashcards, réglages…
```

| Fichier clé | Rôle |
|---|---|
| `Models/NotebookEditorModel.swift` | Le carnet ouvert : pages, encre, outils, lasso, photos, annuler / rétablir, synchro en direct |
| `Views/NotebookCanvas.swift` | Toile PencilKit unique pour tout le carnet ; seules les pages visibles sont chargées |
| `Services/SyncEngine.swift` | Une page = un fichier, fusion à 3 voies, conflits iCloud, présence |
| `Services/StorageManager.swift` | Emplacement de la bibliothèque (iCloud Drive / appareil), mémorisé dans le trousseau |
| `Services/CameraService.swift` | Caméra, détection en direct, capture auto, zoom, exposition |
| `Services/Quality/SlideCaptureEngine.swift` | Décision de la prise automatique en cours (nouvelle diapo, secours, meilleure vue), comparaison limitée à la partie visible, cadence du capteur ; testée par scénarios simulés |
| `Services/QuadDetector.swift`, `ImageProcessor.swift`, `TextRecognizer.swift` | Détection, redressement, lecture du texte |
| `Services/ShapeSnapper.swift` | Reconnaissance des formes (« trace et maintiens ») |
| `Services/OpenAIClient.swift`, `AIText.swift`, `ShortcutBridge.swift`, `Pricing.swift` | IA : GitHub Models, API OpenAI, compte ChatGPT via Raccourcis, coûts |
| `Services/PageExporter.swift` | PDF (avec sommaire) et PNG, même rendu qu'à l'écran |

**Sidenotes pour PC** (`pc/`) : C# / .NET 8. `Sidenotes.Core` (sans dépendance) cherche les appareils par une requête mDNS (Bonjour), jumelle par comparaison de code (P-256, engagement), puis copie en session chiffrée AES-256-GCM. L'interface est en WPF (`Sidenotes.PC`), l'exe autonome est compilé par un runner Windows GitHub. Le protocole est décrit dans [`docs/design/PARTAGE_PC.md`](docs/design/PARTAGE_PC.md) ; les mêmes vecteurs de test (`tests/vectors/share-v1.json`) sont vérifiés côté Swift et côté C#, et un faux iPad teste le PC de bout en bout. Côté Apple : `Services/LocalShareServer.swift` et `Services/ShareCrypto.swift`.

**Organisation du projet** : l'app est développée à deux IA (Claude et ChatGPT), qui suivent les mêmes règles ([`AGENTS.md`](AGENTS.md)) et partagent une mémoire commune dans [`docs/memory/`](docs/memory) (vision et préférences, décisions, travaux en cours).

**Compiler** : trois compilations séparées. `build-ipa.yml` : l'app iPhone / iPad, à chaque modification de l'app (release « Sidenotes 1.0.N », celle que lit la mise à jour de l'app). `build-mac.yml` : la version Mac, seulement à la demande (*Actions › Compiler l'app Mac › Run workflow*), release « Sidenotes pour Mac ». `build-pc.yml` : l'app PC, seulement quand `pc/` ou le protocole change, release « Sidenotes pour PC ». Les releases Mac et PC ne sont jamais marquées « latest » : la mise à jour de l'iPad ne les voit pas. Pour l'iPad, `build-ipa.yml`. Un Mac GitHub génère le projet avec [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`project.yml`), puis compile sans signature. Un runner Linux récupère et vérifie l'archive et ses empreintes SHA-256 avant la publication depuis `main`. Sideloadly signe et installe ensuite l'IPA avec ton identifiant Apple depuis ton PC. Les actions de compilation utilisent Node.js 24 et sont épinglées à des commits précis ; Dependabot propose les mises à jour chaque semaine, sans fusion automatique. Node.js ne fait pas partie de l'app iOS.

---

## 📝 Journal des versions

- 17/12/2026 — **Couleurs rapides : glisser-déposer réparé et bandeau tout neuf.** Dans la fenêtre des couleurs, maintenir une couleur pour la déplacer soulevait toute la palette et ne faisait rien : c'est corrigé. Les couleurs sont maintenant dans un **bandeau qui défile** : touche pour choisir ; maintiens puis glisse pour déplacer (les voisines s'écartent, un trait montre la place, la couleur glisse jusqu'à sa nouvelle place) ; glisse vers le bas pour retirer ; ＋ pour créer. Nouveau : *Ajouter des couleurs d'une palette*, une par une ou *Tout ajouter*, sans doublon. Dans la barre flottante, la couleur déposée glisse maintenant jusqu'à sa place (avant, une autre couleur semblait repartir en arrière).

- 16/12/2026 — **Six nouvelles formes de dossier** (Suspendu, Accordéon, Tiroirs, Porte-documents, Élastiques, Carnet) et **40 nouvelles icônes** (animaux, lettres et langues, histoire et société, vie étudiante, arts et sport). Les icônes n'ont plus de fond clair (la boîte perd son étiquette) et ont la même taille, un peu plus grande, sur toutes les formes ; sur le classeur, l'icône est au milieu.

- 16/12/2026 — **Icônes de dossier homogènes** : les six formes de dossier occupent la même place (la pochette et la boîte étaient plus petites) ; le couvercle de la boîte ne déborde plus que légèrement ; toutes les icônes ont la même taille apparente (celle des pictogrammes de sciences : rien n'est agrandi, les symboles Apple sont un peu plus petits) et sont centrées sur leur dessin (centrage optique) ; les pictogrammes vétérinaires (virus, vache, chèvre, cheval, bactérie, échographe) n'ont plus de taches de la couleur du dossier là où leurs parties se chevauchaient.

- 16/12/2026 — **Mesure d'énergie automatique** (Réglages › Pages) : l'app écrit elle-même la même page avec le moteur Normal puis Metal (ordre Normal → Metal → Metal → Normal), sans que tu touches l'iPad, puis supprime le carnet de test et crée un rapport comparatif (processeur, carte graphique, batterie, température).

- 16/12/2026 — **Autotest du rendu** (Réglages › Pages) : en 30 s, l'app vérifie sur la carte graphique de ton iPad le moteur Metal (trait en direct comparé pixel par pixel à un calcul de référence, surligneur, gomme, lasso, cache des pages, miniatures, repos sans travail inutile) et mesure quelques temps. Le rapport se partage en un geste. Ces vérifications ne pouvaient pas tourner sur GitHub, faute de vraie carte graphique.

- 16/12/2026 — **Correction : diapo cachée à plus de la moitié** (RG-182). Quand quelqu'un cachait plus de la moitié de l'écran, la capture automatique restait bloquée : ni nouvelle diapo, ni recherche d'une vue dégagée. Elle décide maintenant avec la partie visible. Tests automatiques et compilation sur GitHub rendus plus fiables (CI-10).

- 16/12/2026 — **Correction : clichés en double de la même diapo** (RG-181). Avec l'iPhone en caméra déportée et quelqu'un devant l'écran, une photo arrivait environ chaque seconde. Les photos d'amélioration remplacent désormais la précédente au lieu de s'ajouter, et un frein évite les rafales quand quelqu'un est devant. Les nouvelles diapos sont toujours prises.

- 16/12/2026 — **Mode cours : sensibilité de la capture réglable** (RG-180). Une jauge en direct montre le changement perçu, un curseur règle le seuil, et le bouton *Réglage d'origine* remet le comportement de départ. Les protections (prof masqué, bandes, écran noir) restent actives.

- 16/12/2026 — **Écriture au stylet plus fluide, plus stable et plus belle** (RG-179). Le trait suit mieux la pointe : points anticipés par iPadOS, affichage immédiat, 120 images par seconde en Équilibré. La stabilisation agit sur une longueur de trait (tremblement gommé, angles nets, lettres rondes intactes). L'épaisseur de la plume ne tremble plus. Valable en mode Normal et Metal.

- 15/12/2026 — **Texte de l'IA modifiable et marges du mode diapo** (à vérifier sur iPad) :
  - **Zones clavier du mode diapo corrigées** : quand une ligne tapée devenait plus longue que la zone de notes (le bloc en L autour d'une diapo), tout le texte glissait vers la gauche et s'écrivait **par-dessus la diapo**. Le texte reste maintenant dans sa zone, à droite puis sous la diapo, quelle que soit sa longueur. Ton texte n'était pas perdu : il réapparaît à sa place (RG-178).
  - **Le texte de l'IA posé dans la page est du texte normal** (*Poser les notes dans la page*, *Poser dans la page*, notes posées sous une photo) : plus de symboles `**` quand tu écris dedans, plus de fond coloré. Avec l'outil Texte, tu le corriges, le complètes ou l'effaces comme n'importe quel texte. Les zones posées avant deviennent du texte normal dès que tu les touches avec l'outil Texte, sans perdre un mot. Si l'IA refait les notes d'une photo, une zone que tu as modifiée n'est jamais écrasée (RG-176).
  - **Mode diapo : le texte va presque jusqu'au bord de la page.** Sur les pages de cours, une zone de texte se pose, se déplace et s'élargit jusqu'à 4 pt du bord (au lieu de 20 pt), et son texte ne rapetisse plus à 40 pt du bas. Les pages ordinaires et les zones déjà posées que tu ne touches pas ne changent pas (RG-177).

- 14/12/2026 — **Plantage du moteur Metal et diapos déplacées par la main** (à vérifier sur iPad) :
  - **Plantage corrigé (moteur Metal 4)** : l'app pouvait s'arrêter net quelques secondes après une photo ou un défilement, quand iPadOS libérait en arrière-plan l'image du fluo. Aucune donnée n'était perdue ; c'est le rapport de plantage que tu as envoyé qui a permis de trouver la cause (RG-174). Le moteur Normal n'était pas concerné.
  - **La paume ne déplace plus les diapos** : pendant que tu écris, surlignes ou gommes au stylet, la main posée sur une diapo ne la fait plus glisser (ni n'ouvre le menu Coller). Si une diapo était déjà « tenue » par la paume, elle reprend sa place exacte dès que le stylet touche l'écran. Pour déplacer une diapo au doigt, lève le stylet un court instant (moins d'une seconde) avant (RG-175).

- 14/12/2026 — **Corrections suite à tes retours** (à vérifier sur iPad/iPhone) :
  - **Mode diapo** : après avoir ajouté des pages, la photo suivante continue **à la suite de la dernière diapo** au lieu d'aller sur la nouvelle page (RG-157). Le **volet IA reste fermé** au démarrage du cours (RG-155).
  - **Volets** : un simple toucher sur le carnet, en dehors du volet des pages, le ferme (RG-156).
  - **Caméra déportée** : le message « Le carnet de destination a changé » ne bloque plus. Les photos en attente pour l'ancien carnet restent sur l'iPhone, à part : tu peux les envoyer dans le nouveau carnet ou les supprimer. « Oublier » fonctionne même si un seul appareil a oublié l'autre (RG-158).
  - **Plantage après une photo** : calculs de la caméra protégés contre les valeurs hors limites ; en cas de plantage, un rapport est gardé dans *Fichiers › Sidenotes › Diagnostics* pour comprendre la cause (RG-159).
  - **Fluo (Metal)** : effacer un surlignage après avoir fait défiler n'affiche plus de rectangle blanc autour des marques (RG-160).
  - **Stylet** : au relevé, le cercle de survol ne saute plus brièvement ailleurs (RG-161).
  - **Diapos et images** : une photo libre (par exemple une diapo coupée puis collée) ou une image lâchée **au centre d'un cadre libre** s'y insère ; l'image devient une diapo et son texte est lu (RG-162). **Tiens une diapo d'un doigt et fais défiler de l'autre** pour l'emmener plus loin (RG-163).
  - **Volet des pages** : la page affichée est entourée en violet, les pages cochées en **bleu** (le bleu l'emporte si c'est la même page) ; dans *Plus*, **Supprimer est tout en bas** (RG-164/165).
  - **Bibliothèque** : un dossier maintenu se glisse sans lancer la sélection, nouvelle barre de sélection centrée et lisible, Réglages accessibles dans les dossiers (RG-166/167/168).
  - **Photos en attente et carnet supprimé** : si le carnet de destination est supprimé (sur l'iPad, sur l'iPhone via la synchronisation, ou les deux), l'iPad le signale à l'iPhone. Les photos restent sur l'iPhone, marquées « Carnet supprimé » ou « dans la corbeille » : envoie-les dans le carnet ouvert, **garde-les dans Fichiers** (*Sidenotes › Photos en attente*) ou supprime-les. Les photos de secours d'un carnet effacé définitivement sont, elles aussi, rangées dans Fichiers. Rien n'est supprimé sans ton accord (RG-169).
  - **Volet IA** : les réponses s'affichent proprement : titres, puces, gras, tableaux, code et formules simples (H₂O, x², ½) au lieu des symboles « ## », « ** », « | » ou « $ » ; la copie, l'export et les pages compilées sont aussi sans symboles (RG-170).
  - **Fermer un volet ne fait plus défiler le carnet** : à l'ouverture ou à la fermeture du volet IA (ou des pages à côté), et en tournant l'iPad, tu restes sur la même ligne avec le même zoom (RG-171).
  - **Volet des pages** : le défilement marche aussi quand le doigt part d'un aperçu de page ; pour réordonner, maintiens l'aperçu puis glisse (RG-172).
  - **Notes de l'IA posées dans la page** : *Poser les notes dans la page* (volet IA) sélectionne tout de suite la zone. Elle **reste où tu la lâches** (elle ne remonte plus toute seule quand tu touches ailleurs). **Tire un coin** : la zone et son texte grandissent ensemble ; **A− / A+** dans la mini-barre (et dans la barre de l'outil Texte) règlent la taille du texte. Valable pour toutes les zones de texte (RG-173).

- 13/12/2026 — **Mesure d'énergie intégrée** (Réglages › Pages) : 5, 15 ou 30 min de relevés (batterie, processeur, mémoire, température, activité graphique Metal), puis un rapport texte à partager pour comparer les moteurs Normal et Metal.

- 13/12/2026 — Metal expérimental (RTI-10) : l'affichage (compositeur) et le surligneur gardent eux aussi leur liste de ressources GPU d'une image à l'autre ; les surfaces d'écran utilisent la liste fournie par le système. Liste vidée en arrière-plan et quand la mémoire manque. Rendu identique, mode Normal inchangé. Essais iPad nécessaires.

- 13/12/2026 — Metal expérimental (RTI-09) : pendant l'écriture, la carte graphique garde la même liste de ressources d'une image à l'autre au lieu d'en reconstruire une à chaque image ; elle n'est mise à jour que si elle change. Rendu identique, mode Normal inchangé. Essais iPad nécessaires.

- 13/12/2026 — Metal expérimental (RTI-08) : pendant l'écriture, le trait en direct réutilise ses textures et un seul tampon par geste au lieu d'en recréer à chaque image ; moins de travail du processeur et de la mémoire à chaque trait. Rendu identique ; réserve vidée en arrière-plan et quand la mémoire manque. Mode Normal inchangé. Essais iPad nécessaires.

- 13/12/2026 — RG-152/153 (candidat) : nouveau moteur de prise automatique des diapos (caméra déportée et iPad). Une personne devant l'écran, les bandes de rafraîchissement et l'écran noir ne déclenchent plus de photo ; une diapo masquée reçoit une photo de secours, remplacée dès que la vue se dégage, sans rafale. En veille, aperçu figé et caméra ralentie ; reprise automatique si la caméra est interrompue ou si l'iPhone chauffe ; plus de minuterie qui réveille l'app toutes les 5 s. À vérifier sur appareil (COURS-12, 38 à 43).

- 13/12/2026 — RG-150/154 : les avertissements et révisions des photos de cours, ainsi que l'ordre de superposition des photos (premier plan / arrière-plan), sont de nouveau conservés quand on ferme et rouvre un carnet. Les anciens carnets restent lisibles.

- 13/12/2026 — RG-151 (candidat) : interface plus sobre en batterie, apparence identique : halos du fond et flou derrière les photos calculés une fois au lieu d'à chaque image, clignement du compagnon coupé en économie d'énergie ou pendant un geste, sablier de lecture borné ; en profil Endurance, le tracé Metal reste à 60 images/s. Autonomie à mesurer sur iPad.


- 12/12/2026 — RG-146 (candidat) : capture de secours, recherche d'une meilleure vue, contrôle heuristique du cliché et rognage post-photo ; les prises incertaines sont conservées et signalées. Le meilleur secours peut être envoyé à la diapo suivante ou à la fin du cours ; une vue complémentaire peut être conservée si elle révèle une autre portion de texte. Les avertissements restent accessibles dans Texte de la diapo. Validation sur appareil nécessaire.

- 12/12/2026 — RG-145 (candidat) : poignées sur les quatre côtés, redétection Auto depuis l'original avec classement des contours, confirmation du rendu avant fermeture. À vérifier sur iPhone/iPad.

- 12/12/2026 — RG-144 (candidat) : verrouillage de cible du cours, correction de perspective pour la comparaison, réglage anti-bandes Auto/50/60 Hz ; à vérifier sur appareil. Le mode Auto est une estimation, pas une mesure de fréquence.

- 12/12/2026 — RG-143 (candidat) : détection automatique des diapos à 1 analyse/s, comparaison locale plus fine et confirmation sur deux observations ; validation sur iPhone nécessaire.

- 12/12/2026 — RG-142 : sécurisation du volet Pages et miniatures moins gourmandes ; remise plus directe des points du Pencil au moteur Metal expérimental. Validation sur iPad nécessaire.

- 12/12/2026 — Metal expérimental : réutilisation directe des tuiles d'encre déjà calculées et suppression des copies GPU de raster complet.

- 12/12/2026 — Metal expérimental : conservation du fond déjà affiché pendant le surlignage et retrait des anciens aperçus de forme hors écran.

- 12/12/2026 — Metal expérimental : index des pages denses dissocié des textures visibles, sécurité des régions et suppression d'une copie graphique inutile dans l'aperçu de sélection.

- 12/12/2026 — Metal expérimental : calcul des tuiles limité à la région visible et sa marge, sans reconstruire systématiquement le reste de la page.

- 12/12/2026 — Metal expérimental : composition de pages stables également après masquage d'encre, précision des pixels et vérification de l'ordre des calques.

- 12/12/2026 — Metal expérimental : assemblage régional du papier, des PDF, des objets et annotations dans une même passe GPU sur les pages stables ; repli pendant l'édition et en cas de ressources insuffisantes.

- 12/12/2026 — Metal expérimental : publication progressive des régions visibles, priorité de rendu adaptée au défilement et recadrage des surfaces.

- 12/12/2026 — Metal expérimental : fusion des surlignages actifs et déjà validés dans une passe pour les régions admissibles.

- 12/12/2026 — Metal expérimental : aperçu de sélection en couches et plan d'encre GPU ; PNG de copie généré à la demande.

- 12/12/2026 — Metal expérimental : transfert direct des couvertures de surlignage admissibles vers le facteur permanent, sans raster intermédiaire.

- 12/12/2026 — Metal expérimental : index spatial de la gomme objet, avec tests de contact précis préservés.

- 12/12/2026 — Metal expérimental : formes et droites du surligneur sur GPU, conservation des facteurs exacts pendant les ajouts.

- 12/12/2026 — Metal expérimental : sélection lasso mixte et gomme objet régionalisée. Mode Normal et carnets inchangés ; essais iPad nécessaires.

- 12/12/2026 — Metal expérimental : aperçu GPU du surligneur libre, avec repli de référence. Essais iPad nécessaires.

> Candidat de migration non livré : toolchain Swift 6 et .NET 10 LTS ; préparation incrémentale des surlignages et moteur Metal 4 hors écran en validation. Les versions diffusées restent inchangées jusqu'à validation intégrale.

| Date | Nouveautés |
|---|---|
| 12/12/2026 | **RTI-05/06/07 (candidat)** : couverture de gomme calculée directement sur GPU pour les chemins admissibles, facteurs de surlignage fusionnés et affichés dans un calque recadré, ancien niveau de zoom conservé et miniatures du volet Pages réutilisant l'encre GPU. Repli de référence et Normal conservés ; tests iPad nécessaires. |
| 12/12/2026 | **RG-141 (candidat)** : pour les ajouts Metal admissibles, le trait et l'image précédente restent visibles jusqu'au nouveau rendu confirmé ; le secours PencilKit n'est plus préparé systématiquement. Jusqu'à quatre traits en attente, mode Normal inchangé. Flash à vérifier sur iPad. |
| 12/12/2026 | **RTI-02 → RTI-03 (candidat)** : transfert des textures finales de l'écriture Metal directement dans le cache GPU sans raster intermédiaire du trait dans le fournisseur ; dernière queue réelle confirmée et sous-tuiles alignées. Le rendu de secours reste disponible et préparé. |
| 12/12/2026 | **RTI-05 (candidat)** : le lasso d'encre peut calculer ses contacts sur GPU Metal 4 et les masques persistants des traits opaques sont appliqués par shader avant fusion, avec repli de référence. Les carnets et le mode Normal restent inchangés. |
| 11/12/2026 | **RTI-03/04/05 (candidat)** : cache d'encre GPU visible avec repli exact, réutilisation des facteurs de surlignage en cours de geste, masque transitoire R8 appliqué sur GPU et contour vectoriel du lasso dans Metal. Retrait de l'aperçu du stylet au reçu de rendu plutôt qu'à un délai arbitraire. Le transfert final direct de RTI-02 et la validation physique restent à faire. |
| 11/12/2026 | **RG-140 — écriture Metal plus lisse (candidat)** : courbes cubiques, anticrénelage des contours renforcé et cadence demandée jusqu'à 120 i/s sur écran compatible pendant le geste Metal, même en profil Équilibré. Le mode Normal et les carnets restent inchangés. Nouveau test iPad requis. |
| 11/12/2026 | **RTI-02 — tracé Metal activé** : lorsque Metal 4 (expérimental) est sélectionné sur un iPad compatible, le stylo bille, la plume et le pinceau GPen T utilisent un aperçu GPU incrémental pendant l'écriture. Le trait final reste PencilKit. Le mode Normal, les surligneurs et les formes contraintes gardent leur fonctionnement actuel. Repli automatique si le matériel, le budget ou la géométrie ne permettent pas le rendu. Fidélité et autonomie à vérifier sur appareil. |
| 11/12/2026 | RTI-03 (candidat technique) : cache GPU d'encre par tuiles, réutilisation des régions intactes, ajout local des traits stabilisés et colorisation directe de leurs textures. Le rendu visible et les carnets restent inchangés jusqu'à validation de la fidélité et du handoff ; correction d'un conflit de nom dans les tests RTI-02. |
| 11/12/2026 | RTI-02 (candidat technique) : nouveau noyau de tracé GPU à couverture régionale, préfixe stabilisé conservé et pointe remplaçable. Correction de la compilation RTI-A1. L'aperçu PencilKit actuel reste actif ; raccordement au rendu visible et mesure de fidélité encore nécessaires. |
| 09/12/2026 | Rush to Idle A1 (candidat) : le mode Metal garde PencilKit natif sur les pages d'encre seule ; les points stabilisés du stylo GPen T ne sont plus recréés à chaque aperçu. Composition et masques inchangés lorsqu'ils sont nécessaires. Validation iPad en attente. |
| 09/12/2026 | **Collection Horizons 2026** (validée sur la planche, intégrée à l'app) : 6 couvertures (Aurore, Bauhaus, Topographie, Arche, Onde, Risographie), 6 étiquettes (Onglet, Tampon, Ticket, Post-it, Givre, Trait), 40 couleurs de couverture et de dossier en 5 familles, 5 formes de dossier (Pochette, Onglets, Classeur, Galet, Boîte), un groupe d'icônes *Matières et passions*, **50 icônes de sciences** dessinées pour Sidenotes (biologie, anatomie, chimie, physique, Terre et univers, mathématiques) et 8 palettes (6 d'encres lisibles sur blanc et ivoire, une de nuit, une de surligneurs). Rien n'est retiré. Planche : `docs/design/proposals/collection-2026.html`. **Plan « Metal économe »** (pour les développeurs, `docs/AUDIT_ENERGIE_RENDU.md`) : ce qu'il faut changer pour que l'option Metal rende l'app ultra économe et fluide. Le mode Metal actuel coûte probablement plus que le rendu natif pour écrire ; le plan propose une architecture tout-GPU en cinq lots. Aucun changement de l'app dans ce plan. |
| 09/12/2026 | Caméra déportée : bouton de capture en lavande foncé, texte et icône blancs pour rester lisibles sur iPhone (RG-135). |
| 09/12/2026 | Progression automatique en mode cours et caméra déportée ; pincement et choix des objectifs disponibles dans tous les modes photo (RG-133). À vérifier sur appareil. |
| 09/12/2026 | Sélection des photos sans déplacement parasite et trombone sans ressort au lâcher (RG-132/134). À vérifier sur appareil. |
| 08/12/2026 | Refonte Swift 6 / Metal 4 — intégration du candidat validé (143 XCTest réussis), optimisations de rendu et mémoire, correction des découpes de gomme, du clavier, du collage et des crashs PDF. Metal 4 reste expérimental ; la version normale est sélectionnée par défaut. Publication après validation du commit final. |
| 08/12/2026 | RG-131 (candidat) — Correctif du crash Swift 6 à l'ouverture des couvertures et pages PDF ; affichage vectoriel par tuiles conservé. |
| 08/12/2026 | M10.2 (candidat) — Collage contextuel via la commande native iPadOS, sans changer l'emplacement choisi ni les types de contenu acceptés. |
| 08/12/2026 | M10.1 (candidat) — Correction de compilation Swift 6 du test de collage, sans modification de l'application. |
| 08/12/2026 | M10 (candidat) — Stabilisation du premier toucher des pages clavier et fermeture du clavier du titre par Terminé. Contrôles de sélection et de collage adaptés au simulateur récent. |
| 08/12/2026 | M09 (candidat) — Stabilisation de la réutilisation des traits et des tuiles ; vérification des découpes successives avec le rendu réellement affiché. |
| 08/12/2026 | M08.3 (expérimental) — Réutilisation des empreintes de traits masqués, repli au remontage des calques, relevés mémoire locaux au début et à la fin de l’activité. Validation iPad en attente. |
| 08/12/2026 | M08.2 (expérimental) — L'encodage des commandes Metal quitte le thread principal ; les commandes obsolètes sont refusées avant soumission. Mode Normal inchangé, tests en cours. |
| 08/12/2026 | M08 (expérimental) — Moins de préparation PencilKit répétée, calques Metal bornés et adaptation à la mémoire disponible. Mode Normal et qualité de référence préservés ; validation en cours. |
| 08/12/2026 | RG-130 — Candidat : les fragments de traits partiellement gommés utilisent le même masque dans les deux moteurs et dans les exports ; le dernier fragment doit disparaître sans reprendre le stylo. Tests et validation iPad nécessaires. |
| 08/12/2026 | M07 (expérimental) — Le moteur Metal ne réserve plus le GPU pendant l’attente d’une surface de présentation ; tests de jointures ajoutés. Mode Normal inchangé, mesures iPad encore nécessaires. |
| 08/12/2026 | RG-129 — La caméra conserve son aperçu lors de la rotation de l’iPad ; le déclencheur reste à droite en paysage et en bas en portrait. Correctif du quasi-gel, à vérifier sur appareil. |
| 08/12/2026 | RG-128 — Correction de compilation de la reconnexion ; un statut de jumelage absent est refusé. |
| 08/12/2026 | RG-128 — Appareils jumelés même hors ligne, reconnexion du même appareil malgré un ancien canal réseau bloqué, protection des photos lors d'un changement de destination. Validation physique nécessaire. |
| 08/12/2026 | RG-127 — Diapos et notes : mêmes réglages dans le carnet et à la création ; Caméra déportée ouvre directement le jumelage sans carnet local. Validation physique nécessaire. |
| 08/12/2026 | RG-126 — Nouveau candidat gomme partielle : stabilisation des traits modifiés entre gestes successifs. Le test sans rechargement complète RG-123 ; validation iPad nécessaire. |
| 08/12/2026 | RG-125 — Caméra déportée accessible directement depuis l'accueil, commandes lisibles, validation en haut, déclencheur adapté à la tablette. Validation physique nécessaire. |
| 08/12/2026 | RG-124 — Reprise réseau après verrouillage, conservation de la destination et de la file ; validation physique nécessaire. |
| 08/12/2026 | #85 — Mode photo déporté : envoi direct iPhone–iPad, carnet exclusivement sur l'iPad possible, jumelage chiffré une fois, file persistante et confirmation durable. Ancienne caméra locale conservée. Validation physique nécessaire. |
| 08/12/2026 | RG-119 à 123 : papier propre à chaque page, retour à l'outil précédent après une page clavier, réordre préservant la page active, ciblage sous la barre fixe et découpes partielles successives. Gestes de sélection clavier Apple inchangés. Validation iPad requise. |
| 08/12/2026 | RG-117/118 : moins de recalculs inutiles pendant l'écriture et le surlignage ; conservation du bitmap lorsque le zoom ne change pas sa résolution réelle. Qualité des traits et réglages inchangés, autonomie à mesurer sur iPad. |
| 08/12/2026 | Validation de la livraison : test de création d'une page de cours fiabilisé (défilement jusqu'au réglage des notes), marge de temps du groupe compagnon augmentée. Aucun changement de l'application. |
| 07/12/2026 | Consolidation : branche principale unique, compilation et tests complets avant publication. |
| 07/12/2026 | RG-111–116 : optimisations ciblées de l'écriture, des objets, du focus et de la bibliothèque, sans changement des outils ni des fichiers. |
| 07/12/2026 | RG-105–110 : observation des pages persistées, OCR/IA, sélection et lasso ciblés ; invalidations du catalogue et benchmarks P2. |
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
| 07/12/2026 | RG-93 : conserver le ratio des cadres de cours lors de la sauvegarde et de la réouverture. |
| 07/12/2026 | RG-93 : les diapos du mode cours gardent exactement les mêmes cadres, même après rognage ; les anciens cahiers s'alignent à l'ouverture sans modifier les photos. À vérifier sur iPad. |
| 07/12/2026 | RG-92 : conserver le dessin effacé à la levée du Pencil, dans les deux modes de gomme ; attendre le rendu natif avant de le réafficher. |
| 07/12/2026 | RG-91 : correction du rafraîchissement après effacements successifs en mode gomme normale (à vérifier sur iPad). |
| 07/12/2026 | **#61 (candidat RG-82)** : une page photo ou IA n'est validée qu'après écriture de ses médias et confirmation de sauvegarde ; en cas d'erreur, l'éditeur reste ouvert, et Réessayer reprend la même page sans doublon. |
| 06/12/2026 | **#61 (candidat RG-81)** : copier, couper, coller et dupliquer une sélection avec images ou diapos exigent tous les fichiers nécessaires ; si un fichier manque ou ne peut être écrit, le contenu d'origine reste intact. |
| 06/12/2026 | **#61 (candidat RG-80)** : captures et conversions en diapos vérifient les deux fichiers avant d'ajouter la photo ; un rognage échoué ne modifie pas les réglages de la photo. L'image source d'une conversion est conservée pour l'annulation. |
| 06/12/2026 | **#61 (candidat RG-79)** : insertion, collage et notes IA avec images libres exigent une écriture réussie avant ajout à la page ; message explicite en cas d'échec. Formats et qualité d'encodage inchangés. |
| 06/12/2026 | **#61 (candidat RG-78)** : si une page d’encre est illisible ou attend iCloud, le carnet bloque temporairement l’édition et propose de réessayer la lecture. Aucun remplacement par une page vierge ; sauvegarde native refusée tant que l’encre n’est pas lisible. Validation iPad requise. |
| 06/12/2026 | **#61 (candidat, protection de l’encre)** : une sauvegarde native ou une fusion distante refuse un fichier d’encre illisible ou incompatible avec son empreinte connue. Les formats existants restent lisibles ; validation CI et iCloud requise. |
| 07/12/2026 | RG-89 : les pages vierges indépendantes ne déclenchent plus une fausse modification d’encre ; l’effacement réel reste enregistré. |
| 07/12/2026 | **#61 (candidat RG-89)** : historique des seules modifications, sauvegarde ciblée, mises à jour locales du texte et des miniatures, moins d'allocations du rendu. Aucun changement de format ou de design. |
| 07/12/2026 | **#61 (candidat RG-88)** : règles de pagination, transformations, caches, réglages, sauvegarde et synchronisation confiées aux composants dédiés ; une seule reconstruction après création de plusieurs pages clavier. |
| 07/12/2026 | **#61 (candidat RG-87)** : état de l’encre, sélection, texte, sauvegarde, présence et traitements photo/IA isolés ; pipeline de rognage commun, aucune modification volontaire de l'interface ni des formats. |
| 07/12/2026 | **#61 (candidat RG-86)** : fiabilisation des tests de création de carnet et de dessin sur simulateur chargé ; aucun changement volontaire de l'interface ni des données. |
| 07/12/2026 | **#61 (candidat RG-85)** : layout, historique, caches et préférences isolés ; libération ciblée des images et écriture des seuls réglages modifiés. |
| 07/12/2026 | **#61 (candidat RG-84)** : réorganisation interne de l'éditeur, de la bibliothèque, du rendu et des calculs par responsabilités ; aucun changement volontaire de l'interface ni des formats des carnets. |
| 07/12/2026 | **#61 (candidat RG-83)** : le défilement ne parcourt plus toutes les pages du carnet et un trait ne relance que sa miniature ; ancien chemin de saisie natif retiré, anciennes encres toujours prises en charge. |
| 06/12/2026 | **#59 (validation RG-77)** : test de choix du papier et de la couverture plus précis pendant le défilement du formulaire ; aucune modification de l’application ni des choix proposés. |
| 06/12/2026 | **#59 (correctif candidat RG-75)** : zones tactiles distinctes pour Cours et Photo ; priorité aux extrémités fixes de la barre. Aucun changement de données ou de maquette. Validation CI et iPad requise. |
| 06/12/2026 | **#59 (correctif compilation)** : découpage technique de la bibliothèque, sans modification de l'interface ni des gestes ; nouvelle compilation requise. |
| 05/12/2026 | **#59 (candidat, consolidation)** : déplacer aussi un tableau en mode Texte via sa poignée ; la police du carnet est respectée par les styles intégrés. Annulation de geste et sécurité des données renforcées. |
| 05/12/2026 | **#59 (candidat, étape 4)** : sélection multiple par balayage à deux doigts dans la bibliothèque et le volet Pages ; corbeille animée par glisser-déposer, dossiers restaurables avec leur contenu. Les dossiers restent dans la corbeille jusqu'à suppression définitive confirmée ; les carnets supprimés seuls gardent la durée de 30 jours. Tests et appareil requis. |
| 05/12/2026 | **#59 (candidat, étape 3)** : maintien-déplacement tableau hors texte, police/taille propres au carnet, gomme partielle plus robuste. Tests et appareil requis. |
| 05/12/2026 | **#59 (candidat, étape 2)** : barre fixe validée V2, disquette, collage par appui long. Tests et appareil requis. |
| 05/12/2026 | **#59 (candidat, étape 1)** : moteur GPen T seul, déplacement des pages par identifiants stables, gribouillage plus accessible, insertion de tableau sans changer d'outil, retrait de la palette générique sur image/tableau. En attente de compilation et validation sur iPad. |
| 05/12/2026 | **Correctif crash éditeur (candidat)** : stabilisation de l'ouverture des carnets neufs et existants, sans modification de l'interface ni des données. Validation sur iPad réel nécessaire. |
| 05/12/2026 | **Correctif création (candidat)** : un seul interrupteur « Afficher bordures et fonds des notes » ; création du carnet complet en un enregistrement initial, ouverture après fermeture du formulaire, possibilité de réessayer l'enregistrement sans dupliquer le carnet. |
| 05/12/2026 | **#55 (candidat)** : Prune directement comme icône principale, plus de dialogue d'icône lors de la configuration ; contrôle UIKit de collage couvrant toute sa zone, prise en charge du texte UTF-8. Ancien défaut Lavande devient Prune ; Lavande reste disponible. |
| 05/12/2026 | **#55 (candidat)** : première configuration protégée pendant le changement d’icône, notification de collage protégée contre une ancienne animation ; test de collage avec vérification après réouverture. |
| 05/12/2026 | **#55 (candidat)** : bouton Coller natif iOS, transfert asynchrone du texte, des images et des objets Sidenotes ; test de collage conservé. |
| 05/12/2026 | **#55 (candidat)** : écriture clavier en L indépendante par emplacement en portrait, texte conservé pendant les déplacements de diapos et à l'export. Le texte complet reste modifiable dans la fenêtre du bloc si la place devient insuffisante. Les anciennes notes libres restent conservées ; une zone simple unique déjà dans le bloc peut être reprise au premier toucher. Paysage inchangé. |
| 05/12/2026 | **#55 (candidat)** : afficher/masquer ensemble fond et bordures des notes par carnet ; personnalisation fine par bloc au maintien. Maintenir une image ou diapo puis glisser, ou sélectionner puis déplacer comme avant. Les notes ne suivent pas les diapos. Format 4 : les anciens clients ouvrent les carnets mis à jour en lecture seule. Contrôle sur appareil requis. |
| 05/12/2026 | **#55 (candidat)** : profils énergétiques manuels dans Réglages › App, aperçu du papier et de sa couleur, réinitialisation des préférences d'affichage/capture/stylet sans effacer les données. Fréquences de traitement expérimentales ; aucun gain énergétique mesuré. |
| 05/12/2026 | **#55 (candidat)** : échéance unique de 20 minutes sans compteur, copie manuelle horodatée du carnet ou de tous les carnets, seuils batterie 5 % et 1 %. À vérifier sur iPad ; contrôle complet de rétention et sauvegarde des métadonnées bibliothèque restant à faire. |
| 05/12/2026 | **#55 (candidat)** : fond des zones de notes en L en portrait, cadres de diapos inchangés ; texte des schémas masqué par défaut sans supprimer l'OCR ; clarification des valeurs de départ des nouveaux carnets. Édition clavier en L et réglages par bloc encore à compléter. |
| 05/12/2026 | **Courbe du stylet (#55)** : courbe lissée sans cassure, bouton Réinitialiser (défaut global du carnet, ou linéaire d'usine dans Réglages). |
| 05/12/2026 | **Grande plume (#55)** : correction locale des surépaisseurs aux angles au-delà de 14 pt, y compris les points voisins. Segments droits et courbes douces inchangés. À vérifier sur appareil. |
| 05/12/2026 | **Réorganisation des diapos (#55)** : glisser une diapo dans un cadre insère la photo et décale les autres, même entre pages de cours ; les zones de notes restent à leur place. À vérifier sur appareil. |
| 05/12/2026 | **Sélection photo (#55)** : cadre tracé uniquement au Pencil, zoom et déplacement aux doigts, coordonnées stables de la photo, protection contre les callbacks photo après fermeture. À vérifier sur appareil. |
| 05/12/2026 | **Cours et caméra (#55)** : arrêt du mode cours sur la page courante seulement, croix d'effacement du titre et fermeture explicite du mode photo. À vérifier sur appareil. |
| 05/12/2026 | **Édition (#55)** : ABC ne déplace plus les tableaux ; texte gardé dans la page, références du glissé de miniatures stabilisées. À vérifier sur appareil. |
| 05/12/2026 | **Sauvegardes (#55)** : 10 min ou 500 modifications validées ; enregistrement immédiat aux transitions critiques et à 5 % de batterie hors charge, si le système le permet. Archives espacées à 10 min, deux générations conservées. À vérifier sur appareil. |
| 05/12/2026 | **Fiabilité des tests** : retour aux quatre groupes précédemment validés, démarrage stable et vérification des interrupteurs ; les 35 tests et les optimisations de compilation et de contrôle utiles sont conservés. Aucun changement de l'app. |
| 05/12/2026 | **Compagnon** : masquage depuis ses options directement appliqué à l'état d'affichage, sans attendre la fermeture animée du menu. Validation sur appareil à faire. |
| 05/12/2026 | **Surligneur et gomme (candidat #52)** : fusion au premier plan Multiply/Screen, cercle de gomme vide et aperçu continu, repère logique commun, conservation et synchronisation des masques d'effacement. Nettoyage des anciens chemins de composition. Compilation et vérification iPad à confirmer. |
| 05/12/2026 | **Tests automatiques plus rapides** : les quatre groupes de tests sur iPad simulé ont maintenant des durées voisines (avant, le plus long durait jusqu'à trois fois plus que les autres et fixait l'attente), les tests d'encre ne mobilisent plus une machine à eux seuls, et des pauses fixes sont remplacées par l'attente de l'état réel. Mêmes tests, mêmes vérifications, mêmes captures. Aucun changement de l'app. |
| 05/12/2026 | **Tests plus efficaces** : la compilation de l'IPA ne se déclenche plus pour les modifications exclusivement liées aux tests d'interface ou aux scripts PC ; chaque suite Python est exécutée une seule fois dans son workflow. Attente du premier écran adaptée à l'état réel. Couverture et contrôles de publication conservés. |
| 05/12/2026 | **Validation du surligneur sur PNG** : test de transparence corrigé pour distinguer le bleu système d'iOS du bleu RVB pur, avec comparaison au fond de référence en clair et sombre. Aucun changement de rendu ni des données. |
| 04/12/2026 | **Réconciliation des retours iPad avec le mode cours** : les correctifs #46 et les nouveautés Mac/PC et cadres de cours sont réunis dans une version candidate ; tests parallèles adaptés au nouveau mode. Les carnets sauvegardés par la nouvelle app emploient le format 3 : mets à jour tes autres appareils pour les modifier. |
| 05/12/2026 | **La nouvelle page ressemble à la précédente** : page clavier → page clavier, page noire → page noire, quadrillé paysage → quadrillé paysage, page de cours → page de cours avec les mêmes cadres. Partout : tirer après la dernière page, *Ajouter une page avant / après* (volet des pages), *Comme cette page*. **Page de cours** dans *Ajouter une page* quand le mode cours est actif. Les autres papiers restent au choix. L'**encadré violet** des zones de notes devient optionnel. |
| 04/12/2026 (10) | **Mode cours repensé : les pages à cadres.** Dès la création (*Nouveau carnet › Cours avec diapos*) ou plus tard. **Mode photo** sur l'accueil (et appui long sur l'icône) : l'iPhone qui photographie démarre la caméra du cours en un geste. Tu choisis le rôle de l'appareil (photographier, photographier et écrire, écrire), puis ta page avec un aperçu : portrait (diapos à gauche, notes à droite) ou paysage (diapos en haut, notes dessous), 1 à 4 diapos, format 16:9, 4:3 ou portrait, grande ou compacte. Chaque diapo va dans le cadre suivant, marges réduites pour qu'elle soit aussi grande que possible ; on l'échange avec une autre en la glissant, on peut la rogner, écrire dessus, la sortir du cadre. **Sécurité** : un appareil pas à jour (le Mac, par exemple) ouvre ces carnets en lecture seule au lieu d'effacer ce qu'il ne connaît pas. |
| 04/12/2026 (9) | **Compilations séparées** : une modification de l'app iPhone / iPad ne recompile plus le Mac ni le PC. La version Mac est refaite à la demande, l'app PC seulement quand elle change ; chacune a sa propre release (« Sidenotes pour Mac », « Sidenotes pour PC »), sans toucher aux mises à jour de l'iPad. |
| 04/12/2026 (8) | **Sidenotes pour PC (Windows)** : une app pour ton PC qui trouve tout seul ton iPad, iPhone ou Mac sur le même Wi-Fi et y copie chaque carnet en PDF et en `.sidenotes`, avec les anciennes versions. Sur l'iPad : *Réglages › Données › Partage avec ton PC* (coupé par défaut), jumelage par un code à comparer, tout est chiffré. `Sidenotes-PC.zip` sur la page de la version. |
| 04/12/2026 (7) | **Mac : bibliothèque retenue d'un lancement à l'autre.** Le Mac retrouve ton dossier iCloud Drive sans le redemander. La souris écrit directement (« Dessiner avec le doigt » activé d'office sur Mac). Les clés d'IA y restent en mémoire seulement : le trousseau du Mac est réservé aux apps signées par un compte développeur Apple. La compilation vérifie aussi que l'app Mac s'ouvre bien. |
| 04/12/2026 (6) | **Sur Mac, photos prises avec l'iPhone ou l'iPad** : 📷 sur le Mac envoie une demande ; un bandeau « Prendre la photo » apparaît sur l'iPhone / l'iPad ouvert sur le même carnet, et la photo arrive sur la page affichée du Mac. La caméra du Mac n'est pas utilisée. |
| 04/12/2026 (5) | **Sidenotes sur Mac** : la même app, compilée aussi pour Mac (`Sidenotes-Mac.zip` sur la page de la version, à côté de l'IPA). Même bibliothèque iCloud Drive que l'iPad. |
| 04/12/2026 | **Tests iPad en parallèle** : compilation commune, quatre groupes de tests, vérification des scénarios exécutés et diagnostics séparés. Aucun changement de l'application ; efficacité et exécution sur GitHub à confirmer. |
| 04/12/2026 | **Collection Studio (#46)** : quatre couvertures (Édition, Silence, Colophon, Intervalle) et deux étiquettes (Cartouche aux coins légèrement arrondis, Pastille fine), sélection validée sur maquette. Les modèles précédemment proposés et refusés ne sont pas inclus ; les six styles historiques restent disponibles. Rendu natif à vérifier. |
| 04/12/2026 | **Retours v1.0.125 (#46, étape groupée)** : surligneur 40 % par défaut, accès direct à son opacité, lasso Pencil avec option clavier par carnet, images sur trois plans et PNG transparents, curseur d'attaque et transition de contact, couverture stable, polices de l'appareil et personnalisation de couverture. Candidats à compiler puis vérifier sur iPad. |
| 04/12/2026 | **Explorateur Fichiers (#46)** : présentation native unifiée pour les dossiers et les imports, sans dossier de départ forcé. Correction candidate du volet vide ; à vérifier sur iPad/iPhone. Les dossiers enregistrés et autorisations restent inchangés. |
| 04/12/2026 | **Retours v1.0.125 (#46, étape 1)** : dézoom sans création de page parasite ; maintien-glisser déplace le groupe de pages sélectionnées dans son ordre. À compiler et vérifier sur iPad. |
| 04/12/2026 (4) | **Yoga du compagnon** : il déroule son tapis devant lui avec ses petits bras, saute dessus et fait un vrai **salut au soleil** (mains jointes, bras vers le ciel, pince avant, dos plat…) pendant qu'un petit soleil se lève ; le tapis se réenroule à la fin. |
| 04/12/2026 (3) | **Figures du compagnon plus élaborées** : danse **disco** avec une mini boule disco qui descend et tourne, et ses petits bras qui pointent en rythme ; la **chenille** déroule vraiment son fil à plat sur le sol, rampe, puis se réenroule en trombone. |
| 04/12/2026 | **Autonomie (#42)** : enregistrement par lots (10 s / 30 opérations / changement de scène), archives complètes espacées de 2 min, file persistante des archives en attente et générations indépendantes. À vérifier sur appareil. |
| 04/12/2026 (2) | **Le compagnon fait des figures** : de temps en temps (pas souvent), il danse, fait du yoga ou se déplie en chenille pour marcher. « Fais une figure ! » dans ses options pour en voir une ; désactivable (*Réglages › App › Compagnon*). |
| 04/12/2026 | **Retours iPad (#44)** : volet Pages collé sous la barre fixe, plume GPen T aux angles aigus (correction locale), curseur de survol Apple Pencil dimensionné à la mine sur matériel compatible, correction des tuiles PDF après zoom extrême de la couverture. À vérifier sur iPad. |
| 04/12/2026 | Contrôle du surligneur avant livraison : mesure du pixel central sur le raster complet et vérification de la géométrie et de l'opacité après stockage. Aucun changement de rendu dans cette étape de diagnostic. |
| 03/12/2026 (20) | **Nouvelles icônes** pour le stylo bille, la plume, le pinceau et le surligneur (d'après tes modèles), toutes à la même taille et **à la couleur choisie**, dans la barre flottante. **Barre flottante masquable** : touche l'outil actif de la barre du haut pour la faire remonter ou redescendre, avec une animation. |
| 03/12/2026 (19) | **Fiabilité clavier et stylet** : transfert du curseur après une courte pause de frappe, historique conservé lors de la création de pages clavier, protection du dessin sous les options. À valider par les tests de la livraison groupée. |
| 03/12/2026 (18) | **Goodnotes (bêta)** : nouvel export `.goodnotes` (traits, surligneurs, images et zones de texte compatibles modifiables), papier Sidenotes en fond PDF. Aperçu PDF avant partage, ancienne option nouvelles pages supprimée. À vérifier sur appareil. |
| 03/12/2026 (17) | **Mises à jour avec Sideloadly** : détection des nouvelles releases, sauvegarde externe et partage du lien IPA vers le PC ; renouvellement automatique de signature géré par Sideloadly. À vérifier sur appareil. |
| Retours #40 (calques) | Quatre actions d'ordre des objets dans leur mini-barre, ordre persistant et export PDF/PNG ; Goodnotes bêta garde les objets à ordre personnalisé dans le fond. À vérifier sur iPad. |
| Retours #40 (interactions) | Options non modales, reprise GPen T depuis objet, appui long coller/lien, tableaux et photos sur clavier, animation du volet. À vérifier sur iPad. |
| Retours #40 (mines et palettes) | Quatre mines, plage nominale jusqu'à 300 pt, onze collections d'encres et animation des couleurs. À vérifier sur iPad. |
| Retours #40 (formes et surligneur) | Surligneur uniforme dans un même geste, opacité réglable, attaque plume large adoucie, polygones mieux reconnus, volet sous la barre et sortie d'objet sur autre page. À vérifier sur iPad. |
| Retours #40 (en cours) | Retrait de l'ancien moteur d'écriture ; Natif et GPen T conservés. Le Pencil ne défile plus lorsque les panneaux bloquent l'encre. À vérifier sur iPad. |
| 03/12/2026 (calibration en cours) | GPen T : mesure optique de plusieurs largeurs, aperçu nominal au zoom et rafraîchissement regroupé. À vérifier sur iPad. |
| 03/12/2026 (lissage en cours) | GPen T : lissage adaptatif des courbes et transitions de pression plus progressives, tests supplémentaires. À vérifier sur iPad. |
| 03/12/2026 (correctif en cours) | GPen T : aperçu des stylos par le même moteur que l'encre enregistrée, taille minimale revue, bille constante, levée sans pression artificielle. À vérifier sur iPad. |
| 03/12/2026 (16) | **GPen T (expérimental)** : troisième moteur au choix, mines par type, stabilisation locale, aperçu vectoriel, maintien haptique, lasso au moindre contact et surligneur sous l'encre, passages cumulatifs, même sans lever le Pencil. À vérifier sur iPad. |
| 03/12/2026 (15) | **Couverture** : choix de l'**étiquette du titre** (carte, pastille, étiquette, ruban, cadre, ou aucune) avec aperçu ; **titre net** à tous les zooms (il était pixellisé). **Galerie dans Sidenotes** : donne l'accès à toute ta galerie, ajoute plusieurs photos d'un coup, filtre « Aujourd'hui ». **Compagnon** : sans fond, à gauche dans le vide à côté de la page par défaut, reste où tu le poses ; interrupteur en haut de *Réglages › App* et dans *⋯ › Carnet*. |
| 03/12/2026 (14) | **Surligneur** : nouvelle icône (feutre biseauté avec son trait), **à la couleur du surligneur choisi** ; il passe dans la **barre flottante**, entre le stylo et la gomme. |
| 03/12/2026 (13) | **Le compagnon 📎** : un petit trombone avec des yeux, sur le bord de l'écran, déplaçable. Après une nouvelle diapo, il propose de temps en temps « Tu veux décrire cette diapo ? :) » ; touche-le (ou la bulle) pour les options de la diapo. Se masque d'un toucher, bulles désactivables. |
| 03/12/2026 (12) | **Pages de taille fixe** : ce qui est collé ou agrandi s'adapte à la page au lieu de l'allonger. **Étirer** une photo ou une zone de texte (poignées au milieu des côtés) ; zones de texte plus hautes, texte réorganisé sans changer de taille. **Défiler avec un objet sélectionné** (doigt sur l'objet = il se déplace). Mini-barre et poignées toujours touchables, même au bord de la page. La photo arrive **sur la page affichée**, avec ses **vraies couleurs** (retouche désactivée par défaut, et sans toucher aux couleurs). Par défaut : **pas de notes de l'IA ni de texte sous la photo** (réglable partout, aussi par carnet), choix pour le **texte des schémas**. **Meilleure détection des diapos**. **Dézoom plus large** pour voir plusieurs pages. Corrigé : un carnet « Écriture clavier » n'ouvrait pas la zone d'écriture sur sa première page. |
| 03/12/2026 (11) | **Mode cours** : l'iPhone (ou l'iPad seul) prend chaque nouvelle diapo tout seul (mode continu, sans doublon, écran assombri) ou **quand tu veux**, avec ou sans **rognage** ; chaque diapo devient une **fiche** (photo au-dessus, ou photo à gauche et texte modifiable à droite) qui arrive sur l'iPad pendant que tu écris (« Nouvelle diapo reçue · Voir »). **Volet IA** à droite : notes de l'IA et questions-réponses par page, copiables et exportables, sans encombrer la page ; désactivable. Le PDF du prof marche aussi. |
| 03/12/2026 (10) | **Corrigé : un toucher sur un carnet ouvrait la sélection multiple** (et pouvait bloquer le glisser des pages et des couleurs) ; corrigé aussi : un trait pouvait être interrompu quand l'écran se mettait à jour pendant l'écriture. **Copier / couper / coller** tout le contenu (photos, images, textes, tableaux, encre), entre pages, carnets et autres apps. **Annuler à 2 doigts, rétablir à 3 doigts** (2 tapes). **Notes de l'IA activables par carnet**. **Icônes des objets à taille constante** quel que soit le zoom. Tests de non-régression automatiques à chaque compilation. |
| 03/12/2026 (9) | **Corrigé : des traits disparaissaient en écrivant**. L'écriture liée ou rapide était parfois prise pour un « gribouillage pour effacer » ; la détection exige maintenant de vrais allers-retours serrés, un message s'affiche (Annuler remet tout) et la fonction est désactivable. **Épaisseur identique pendant et après l'écriture** : l'aperçu du moteur maison est dessiné par le même moteur de rendu que le trait final. **Notes de l'IA dans une zone de texte** déplaçable et redimensionnable, police ajustée seulement pour tenir dans la page. |
| 03/12/2026 (8) | **Texte et notes d'une photo redimensionnables à part** : poignées à droite du texte de la diapo et des notes de l'IA, et bouton **Aa** de la mini-barre (curseurs, ou *Automatique*). La taille choisie ne change plus quand tu redimensionnes la photo. |
| 03/12/2026 (7) | **Import de PDF réparé et renforcé** : il pouvait ne rien faire sans prévenir (fichier iCloud pas téléchargé, deux sélecteurs de fichiers sur le même écran) ou bloquer l'app sur un gros PDF. Maintenant : import en arrière-plan avec progression, pages remises à l'endroit, page abîmée gardée en image, texte lu même sur un PDF scanné, messages clairs. **Pages PDF nettes à tous les zooms** (dessinées par tuiles à la finesse de l'écran). |
| 03/12/2026 (6) | Corrigé : **texte sous les photos beaucoup trop gros** qui allongeait la page démesurément. Il suivait la taille des pages clavier, qu'une erreur (corrigée) pouvait faire doubler. Maintenant il a son propre réglage, suit la taille de la photo et rétrécit tout seul s'il est long, pour tenir sur une page sans jamais couper de texte. |
| 03/12/2026 (5) | **Moteur d'écriture PenEngineV3** : toujours fluide même sur un très long trait (seule la fin du trait est recalculée), pointe sans aucun retard, courbes lissées, trait net, plume au bec biseauté, attaque douce du pinceau et de la plume, aucun temps d'arrêt au premier trait, rien ne tourne quand tu n'écris pas. **Surligneur** : **10 couleurs fluo** (les pastels restent dans *Surligneurs doux*), mode **« produit »** comme un vrai fluo : il colore le papier et teinte l'écriture sans jamais la masquer, à l'écran comme à l'export. |
| 03/12/2026 (4) | **Pages clavier** : curseur de taille du texte dans la barre et tailles prêtes ; corrigé : choisir *Titre* (ou un autre style) agrandissait la ligne à chaque fois et revenait sur *Normal*. **Moteur maison PenEngineV3, par défaut** : aucune latence, vrai lissage qui arrondit les courbes (0 % = brut, 100 % = très arrondi), trait net pendant l'écriture, les trois stylos (bille, plume, pinceau) passent par lui. **Épaisseurs** : échelle commune à tous les stylos (1,2 pt = standard), de 0,1 à 60 pt. |
| 03/12/2026 (3) | Corrigé : toucher le bouton **⋯** d'un carnet ou d'un dossier n'active plus la sélection multiple et ne referme plus son menu. |
| 03/12/2026 (2) | **Corrections après tes essais** : texte lisible dans la fenêtre *Nouveau carnet* (même en mode sombre) ; **aperçus de couverture et couleurs** qui réagissent enfin au toucher ; **explorateur de dossiers** qui ne plante plus sur iPad (premier lancement et Réglages) ; premier lancement avec **Bibliothèque et Sauvegardes** côte à côte et le chemin choisi affiché ; le choix attend la fin d'une sauvegarde au lieu d'échouer. **Écriture** : trait **net pendant l'écriture** (plus de crénelage), épaisseurs identiques entre moteurs et stylos, **Natif** par défaut. **Glisser pour ranger** : couleurs de la barre flottante et pages du volet avec un trait qui montre où déposer ; carnets et dossiers de l'accueil à glisser sur un dossier. **Favoris** : petit cœur rose. |
| 03/12/2026 | **Tout s'appelle Sidenotes** : identifiant de l'app, fichiers `.sidenotes`, dossiers. ⚠️ Supprime l'ancienne app avant d'installer celle-ci (c'est une nouvelle app pour iOS). **Choix des dossiers corrigé** : la bibliothèque est rangée exactement dans le dossier choisi. **Nouveau carnet** : grande fenêtre avec aperçus. **Accueil** : ⋯ en haut à droite, couverture personnalisable en vignettes. **＋ des onglets** : dossiers, sous-dossiers, recherche, import de PDF. **Mode Objet** séparé du lasso : déplacer, redimensionner, **pivoter** images, photos, textes et tableaux. **Tableaux** : taille au glissé, en-tête et couleurs, bordures, sur toutes les pages. **Moteur** : sélecteur Natif / PenEngineV1, trait visible pendant l'écriture, formes ajustables sans lever le stylet, mine jusqu'à 0,1 pt, 5 épaisseurs + curseur, pression et inclinaison dans les options du stylo. Nouvelles **couleurs 2026**. **Annuler / Rétablir** réparés (aussi au clavier) et grisés quand inutiles. **Page clavier** : plus de retour en arrière en tapant vite ; sauts de page, de section, tables des matières. **Photo** ajustée à la page. **Ajouter une page** : « Comme cette page », juste après. Barres flottantes grises, onglet actif mis en valeur. **Croix d'onglet et enregistrement façon GoodNotes** (enregistré à la fermeture et 3 s après chaque modification). |
| 02/12/2026 | L'app s'appelle maintenant **Sidenotes**. **Moteur d'écriture maison** : interrupteur de stabilisation (curseur grisé quand c'est éteint), aperçu et trait final identiques, stylo bille et plume, lignes droites, pression et inclinaison désactivables, mine jusqu'à 0,2 pt, épaisseurs affichées à leur vraie taille. **Formes au maintien** réparées (aussi en tracé natif), **gribouiller pour effacer**. **Surligneur** à pointe ronde. **Accueil** : appui long = sélection multiple (supprimer, déplacer), confirmations au centre de l'écran, options par le bouton ⋯ de chaque carnet. **Tableaux** façon Word. **Volet des pages** : pages par deux, marque-pages et filtre, options sous chaque page (ajouter avant/après, copier/coller, déplacer vers un autre carnet, exporter, ouvrir une copie, effacer, corbeille). **Onglets** : barre unie, croix pour fermer avec confirmation. **Page clavier** : thèmes d'écriture (et les tiens), curseurs d'interligne et de marges avec repères, icônes B/I/U qui montrent l'état du texte sélectionné ; corrigé : le texte qui semblait s'effacer. **Couvertures** : six styles. **Photo** : la diapo touchée à l'écran est suivie, mode *Sélection* pour une diapo en partie cachée, plus de lasso imposé après la photo. Icônes : lasso en pointillés, texte « ABC ». Corrigés : plantage de l'outil Texte, image sur la page de garde. **Batterie** : synchro adaptative (toutes les 15 s quand tu es seul sur le carnet, 4 s si un autre appareil l'a ouvert, 30 s en mode Économie d'énergie), présence écrite toutes les 45 s, détection de la caméra ralentie en mode Économie d'énergie. |
| 02/12/2026 | **Détection des diapos plus stable** : suivi de la même diapo, tolérance aux petits tremblements et aux images ratées, contour lissé, détection de secours, capture automatique après environ 1 seconde d'immobilité (et jamais quand le téléphone bouge). |
| 01/12/2026 | Fiabilité pédagogique (à tester) : flashcards sur tout le contenu par lots, progression enregistrée à chaque réponse, choix explicite de GitHub en secours, délai maximal des Raccourcis, lecture OCR et recadrage protégés contre les résultats obsolètes, catalogue par fournisseur et cache de miniatures borné. |
| 01/12/2026 | Sauvegardes : sous-dossier Sauvegardes également si un dossier de carnet est sélectionné ; les erreurs de reconnaissance et de recadrage sont affichées. |
| 01/12/2026 | Fiabilité (à tester) : protection des écritures échouées en mémoire, versions iCloud conservées, duplication PDF complète, contrôles d'import/export, médias conservés après suppression pour Annuler. Choisir la bibliothèque comme dossier de sauvegarde crée un sous-dossier Sauvegardes ; le snapshot avant mise à jour nécessite toujours un dossier distinct. |
| 01/12/2026 | Données (correctif à tester) : sélection du dossier depuis la bibliothèque, retour aux réglages, sauvegardes non concurrentes et erreurs affichées ; copie vérifiée avant le changement d'emplacement. Ferme le carnet avant les opérations de données ; depuis l'assistant IA, les réglages restent accessibles mais ces opérations sont réservées à l'accueil. |
| 01/12/2026 | Identité : signature de marque « Make knowledge yours. » validée (documentation). |
| 01/12/2026 | **Encre** : le trait stabilisé est maintenant enregistré par l'iPad lui-même (même épaisseur et même pression qu'à 0 %), puis lissé : pour corriger les traits qui s'affinent ou disparaissent au relâchement (à vérifier sur appareil). **Accueil** : boutons directs (dossier, PDF, flashcards), **icônes vétérinaires** pour les dossiers. **Pages clavier** : **styles** façon Word, aperçu des polices, barre clavier maison. **Papier Nuit** et aperçus de papier lisibles. **Couleurs** : cercle ＋, mode Modifier (supprimer, réorganiser), palettes perso/standards, balayage pour supprimer ou dupliquer, réorganisation dans la barre flottante. **Diapo glissée sur une autre page** : elle s'y rattache et reste sélectionnable. **Image de la galerie** : ajoutée sans lecture du texte, option *Lire le texte* ensuite ; l'outil ne change plus. ✋ visible seulement sans Apple Pencil. **Capture automatique activée** et flash éteint par défaut. |
| 01/12/2026 | **Barre du haut lavande** aux couleurs du logo, avec de **vrais onglets** (renommer par la petite flèche), Accueil 🏠, export PDF et options plus grandes. Galerie et appareil photo à droite des outils, gomme à côté du stylo. **Fenêtres maison** unies (ajout de page visuel avec aperçus, options, couleurs). **Couleurs et palettes** : pipette, ajout, suppression, palettes qui remplacent les couleurs rapides, copie personnelle automatique. **Texte de diapo modifiable directement sur la page**, diapo touchée au doigt = ses options. Texte à taille fixe quand on redimensionne. **Pages clavier** : retour à la ligne automatique. Corrigé : aperçu du trait trop épais, traits qui pouvaient disparaître, page décentrée au dézoom, sortie du carnet par pincement ou glissement. |
| 01/12/2026 | **Réactivité** : chaque page a désormais sa propre toile d'encre. L'objectif est de limiter le coût d'un trait dans les gros carnets et de conserver une encre nette au zoom ; mesures sur appareil à réaliser. |
| 01/12/2026 | **Pages et documents** : **onglets** pour ouvrir plusieurs carnets, **volet des pages** à gauche (sélection multiple, exporter, pivoter, supprimer, glisser pour réorganiser), pages **paysage**, défilement **vertical ou horizontal**, **tirer pour ajouter une page**, type de page retenu pour les nouvelles pages (ligné par défaut). **Stabilisation en temps réel** (filtre adaptatif, points anticipés, 0 % = tracé natif) et enregistrement plus léger (seules les pages modifiées sont réécrites : pas d'à-coup en écrivant). **Écriture clavier** : nouveau type de page avec barre clavier (police, taille, gras, italique, souligné, barré, couleur, alignement, interligne, marges, puces) et passage automatique à la page suivante. **14 polices** soignées, aussi pour les couvertures. **Accueil** : favoris, création de carnets et sous-dossiers directement dans un dossier. **Réglages en onglets**. **Import PDF** : depuis l'accueil (nouveau carnet découpé page par page, couverture en option) ou dans un carnet (pages ajoutées après la page affichée). |
| 01/12/2026 | Nouveaux outils d'écriture : **écriture lissée** avec curseur de stabilisation (0 à 100 %), **stylo bille par défaut** (plume et pinceau au choix depuis l'icône de l'outil), surligneur avec stabilisation et **lignes droites**, **gomme partielle par défaut**, **lasso libre ou rectangle**, **8 couleurs** défilables, barre du haut fixe et **barre flottante** (annuler/rétablir + réglages de l'outil), bouton **galerie photo**, **bulles d'aide** par appui long. **Corrigé** : la mini-barre et les poignées d'une photo qui vient d'être prise ne réagissaient pas au toucher. **Nouveau** : toucher le texte reconnu d'une diapo l'ouvre pour le modifier. |
| 01/12/2026 | Infrastructure de compilation modernisée : actions Node.js 24, versions épinglées, contrôle de l'archive après transfert et mises à jour de dépendances proposées automatiquement. |
| 01/12/2026 | Distribution gratuite initiale : versions automatiques, updater natif et sauvegarde avant installation (PR #1, parcours d'installation remplacé le 03/12/2026). |
| 30/11/2026 | Images IA : passage à **gpt-image-2.6 Flare** (gpt-image-1 a été arrêté par OpenAI) et nouveaux tarifs (≈ 0,04 € par image). **Modèles auto-réparants** : si un fournisseur arrête un modèle (gpt-5 le 11/12/2026, par exemple), l'app essaie automatiquement le suivant et retient celui qui marche. |
| 01/12/2026 | **Apparence** : icône Lavande par défaut, Prune et Porcelaine sélectionnables, thème système/clair/sombre (compilation et test appareil à valider). |
| 01/12/2026 | **iPad** : correction du plantage au premier lancement quand on choisit le dossier de la bibliothèque. |
| 01/12/2026 | La barre d'outils ne laisse plus passer le toucher vers la page ; **palettes de couleurs personnelles** ; couleurs par défaut modernisées ; **curseur d'épaisseur** mémorisé (toucher deux fois une épaisseur). |
| 01/12/2026 | Nouvel outil **✋ Naviguer** : sur iPhone, on défile au doigt sans écrire (actif par défaut à l'ouverture d'un carnet). |
| 01/12/2026 | Gemini : **choix automatique Flash / Flash-Lite** selon la tâche, réserve de quota et nouvel essai automatique (à valider). |
| 01/12/2026 | **Schémas** : redessinés à neuf avec le même texte, et/ou expliqués en détail, étape par étape. |
| 01/12/2026 | Lecture du texte améliorée : titre, colonnes, phrases recollées, texte du schéma conservé à part (aucune perte). Réglages « Langue des réponses » et « Ma filière ». |
| 01/12/2026 | Notes en marge aérées (l'essentiel sur la page, le détail dans la fiche) et **placement automatique** : une diapo par page, à la suite, toujours au même endroit. |
| 01/12/2026 | **Notes en marge automatiques** après chaque photo : complément d'information, réexplication pédagogique, schéma expliqué, correction. |
| 30/11/2026 | Sélecteur de modèles (texte et images) avec liste à jour chez chaque fournisseur ; images possibles avec Google Gemini. |
| 30/11/2026 | **Google Gemini** devient le mode d'IA par défaut. |
| 30/11/2026 | Nouveau mode d'IA **Google Gemini**, gratuit avec une clé Google AI Studio. |
| 30/11/2026 | Animations partout, légères et sobres : le carnet s'ouvre en s'agrandissant depuis sa couverture (iOS 18+), apparition en cascade des carnets et des pages, pastille d'outil qui glisse, photo qui se pose en douceur, texte qui apparaît après la lecture, poignées et mini-barre du lasso, flashcards qui partent sur le côté, icônes qui rebondissent. Le réglage « Réduire les animations » de l'iPhone est respecté. |
| 30/11/2026 | Maquettes de l'app dans ce README. |
| 30/11/2026 | Première version complète : photos de diapo posées sur la page, carnet façon GoodNotes, lasso avec redimensionnement, papiers, dossiers à icône, flashcards, IA (gratuite, compte ChatGPT ou API), synchro iCloud avec fusion des sessions simultanées, exports GoodNotes / PDF / PNG, compilation automatique. |

### GPen T — moteur expérimental
GPen T est le seul moteur de tracé proposé ; les anciens dessins restent compatibles. GPen T utilise quatre épaisseurs personnalisables par type de stylo. Onze nouvelles collections d'encres sont intégrées, sans modifier les palettes personnelles. L'aperçu indique la largeur nominale à l'échelle du carnet (ou signale s'il est réduit pour tenir dans le panneau) ; la plume et le pinceau varient ensuite selon l'appui et l'orientation. Le lissage des stylos tient compte de plusieurs points voisins et des angles ; les variations de pression sont filtrées selon le temps pour limiter les à-coups. La plage nominale proposée est de 0,6 à 300 points pour les stylos (environ une demi-page A4, à vérifier sur appareil) ; la bille garde une épaisseur constante, la plume et le pinceau restent expressifs. Le surligneur conserve la couleur de l'encre manuscrite et les gestes distincts se superposent et s'intensifient ; repasser sans lever le Pencil garde la même opacité. L'opacité est réglable de 10 à 85 %. Le lasso sélectionne l'objet entier dès qu'il en touche une partie. Les performances et la fidélité visuelle restent à mesurer sur appareil.

- **Marges clavier par page :** règle la largeur de la zone de texte dans la barre clavier, indépendamment des styles de paragraphe. Le réglage est enregistré avec la page, avec redistribution du texte et annulation/rétablissement.

- **Correctif du surligneur (en cours, #41)** : le moteur vectoriel conserve la règle d'opacité même quand PencilKit fournit un masque après stockage. Les portions gommées restent masquées. À vérifier en CI puis sur appareil.

- **04/12/2026 — Surligneur #41 :** conserver l'identification du surligneur lorsque PencilKit transforme son type interne à l'enregistrement. Les stylos opaques gardent leur rendu ; la règle d'opacité du surligneur reste identique après réouverture. Validation CI et iPad nécessaire.

- **Survol Apple Pencil** : sur les iPad/Pencil compatibles et lorsque l'aperçu du système est activé, le cercle suit la pointe avant contact. Il indique la largeur nominale des stylos/surligneur et de la gomme bitmap au zoom courant ; la plume et le pinceau dépendent aussi du geste, la gomme objet a un repère indicatif. Aucun tracé ni enregistrement au survol.

- **Correction du zoom de couverture (#44)** : les tuiles PDF sont liées à la taille consolidée de la page, et renouvelées après un changement de zoom. Le pincement ne modifie pas le format du papier. Vérification sur iPad encore nécessaire.

- **Survol (#44, rendu validé)** : disque plein sans bordure, couleur exacte sélectionnée (stylo opaque, surligneur teinté avec minimum visuel de 35 % ; gomme grise à 55 %). Diamètre au zoom, repère minimal 2 pt pour les mines subpixel. L'opacité du trait enregistré ne change pas.


- 04/12/2026 — Volet Pages : joint directement à la barre fixe, sans espace ni chevauchement, indépendamment de la barre flottante ; validation iPad en attente.


**Calques et export Goodnotes (bêta)** : une nouvelle image est placée devant le texte et l'encre et peut franchir ces plans avec les commandes d'ordre. Les PNG transparents restent transparents. Nouveau rendu candidat #52 : le surligneur passe au-dessus de toute la page (Multiply clair, Screen sombre) ; aucune réécriture des annotations originales. Goodnotes natif sur les pages claires simples conserve l'éditabilité, avec une différence de rendu possible. Pour les compositions complexes, les éléments concernés et l'encre recouverte peuvent être intégrés au fond PDF de l'export. Le carnet Sidenotes d'origine reste intégralement modifiable. Le rendu pendant un tracé, la gomme et la qualité au zoom doivent être vérifiés physiquement.

**#55 — Retours d'édition** : utilise Objet/Lasso pour déplacer un tableau, ABC pour le texte. Les zones de texte restent dans la page et leurs commandes utilisent sa taille réelle, y compris en paysage. Les références du glissé des miniatures restent fixes pendant le geste.

**#55 — Cours et caméra** : arrêter le mode cours transforme uniquement la page courante en page normale, libère ses photos sans les déplacer et conserve toutes les autres pages. Les nouvelles pages sont normales tant que le mode est arrêté. En photo simple, la croix quitte la caméra et le déclencheur capture ; la sélection se valide sur la photo figée. Dans Mode photo, « Terminer » attend la photo en cours avant de fermer, et « Rognage auto » nomme le recadrage. La croix du champ Renommer efface le titre sans valider le changement.

**Réorganiser les diapos** : glisse une diapo seule avec Objet vers le cadre souhaité. Les diapos intermédiaires se décalent dans l'ordre des cadres, sans déplacer l'encre ni les zones de texte. Une diapo lâchée hors cadre retourne au sien ; « Sortir du cadre » la rend libre. Les cadres réservés aux captures en cours ne sont pas déplacés.

- #55 : Corbeille fixe accessible même vide, confirmation avant vidage, accès direct à la sélection multiple et au mode cours, aide par appui long des boutons de bibliothèque. Le sélecteur PDF propose Documents plutôt que l'emplacement des sauvegardes.

- Mode cours : Multiple conserve les photos en attente dans une galerie ; OK les insère dans les cadres successifs. Les captures déjà envoyées en mode cours peuvent aussi être retirées depuis la galerie sans supprimer l’encre ni les notes libres.

**Courbe de pression** : lissage automatique entre les points. Réinitialiser dans le carnet reprend le défaut défini dans Réglages ; dans Réglages revient à la diagonale d'usine. Linéaire reste disponible. Appliquer enregistre, Annuler ne modifie rien. Anciens traits inchangés.

### Ticket #55 — intégration (5 décembre 2026)
Sauvegarde manuelle de la bibliothèque : dossier complet horodaté, réglages et dossiers inclus, distinct du dossier source ; restauration en choisissant ce dossier. Les copies manuelles et avant mise à jour ne sont pas purgées. Les archives créées par cette version utilisent le format d’archive 2 (lecture des archives 1 maintenue). Prune est désormais intégrée comme icône principale au paquet, sans dialogue au premier lancement. Les anciens choix alternatifs Prune/Porcelaine sont conservés. Une installation utilisant l'ancienne icône principale Lavande passe à Prune à la mise à jour ; iOS ne distingue pas un ancien choix explicite de Lavande du défaut. Lavande reste sélectionnable dans Réglages. Validation appareil nécessaire.

**Création de carnet** : dans le formulaire Cours avec diapos et le mode cours, une seule commande « Afficher bordures et fonds des notes » masque ou réaffiche les zones ensemble ; l'appui long par bloc conserve ses options individuelles. En cas d'échec d'enregistrement, le formulaire affiche l'erreur et Réessayer reprend le même carnet, sans duplication. Ne pas supprimer l'application en cas d'erreur.


**Enregistrement d'une page photo ou IA** : si une erreur apparaît après Valider, garde l'éditeur ouvert et réessaie lorsque le stockage est accessible. Ne supprime pas les fichiers du carnet. La synchronisation sur un second appareil reste à vérifier.

### Candidat d’intégration RG-90
Réunit les protections RG-76/78–82 et les optimisations RG-83–89 : l’encre indisponible bloque l’édition, les médias sont écrits avant publication de leurs références, et l’historique et la sauvegarde restent différentiels. Validation conjointe en CI et sur appareil nécessaire avant publication stable.

**Gomme normale — RG-91 :** un trait effacé doit disparaître immédiatement et rester invisible après la levée du Pencil, sans reprendre le stylo. La correction conserve le rendu de la page entre les effacements, puis remet la toile native à jour au changement d’outil. Vérification sur appareil nécessaire.

**RG-92 — Gomme et plume :** après effacement, le dessin final reste affiché à la levée du Pencil, même lors du retour au stylo. Le retour à la toile native est conditionné à la fin de son rendu ; si elle n’est pas prête, la composition reste visible. À vérifier sur iPad avec le scénario signalé.

**RG-93 — Diapos alignées :** le modèle du cours fixe la taille et la position des cadres ; une photo de proportions différentes est centrée sans étirement ni nouveau rognage. Les anciens cadres valides sont réalignés à l'ouverture, les photos libres et notes restent en place.

**RG-94 — Enregistrement ciblé :** les modifications courantes sont suivies par page, sans comparer tout le carnet à chaque sauvegarde lorsque la référence est confirmée. Les cas complexes et les reprises conservent une vérification complète. À vérifier sur iPad.

**RG-95 — Reprise d’enregistrement :** un journal local protège l’encre et les informations associées d’une interruption entre leurs écritures. Une divergence inattendue est conservée et signalée, sans remplacement automatique. À vérifier sur appareil.

**RG-96 — Réactivité :** les écritures des nouvelles photos de cours et la consultation périodique de la synchronisation utilisent une file d’E/S dédiée ; le placement est vérifié après enregistrement. À vérifier sur iPad.

**RG-97 — Sauvegarde ciblée jusqu’au stockage :** les pages concernées sont retrouvées par UUID et seules leurs données sont examinées en régime courant. À vérifier sur iPad.

**RG-95 — Consolidation :** le journal local utilise un format binaire compact ; si une reprise exige une vérification, le carnet reste lisible mais protégé des modifications.

**RG-97 — Synchronisation :** les dates des fichiers modifiés sont suivies lors de leur écriture, pour éviter de reparcourir tout le carnet à chaque enregistrement et préserver la détection des modifications distantes.

**RG-95 — Conflit de synchronisation :** la fusion d'un dessin doit désormais confirmer à la fois son fichier et ses métadonnées ; si une version ne peut être vérifiée, le conflit reste conservé.

**RG-98 — Synchronisation de l’écriture :** une version vérifiée du dessin peut être utilisée même si les fichiers iCloud arrivent dans le désordre. Les exports refusent un dessin annoncé mais indisponible plutôt que produire une page vide. Des copies d’encre de récupération restent conservées ; à vérifier sur appareil.

**RG-99 — Enregistrement sans interrompre l’écriture :** la sauvegarde courante d’une seule page d’encre utilise une file dédiée. Les opérations complexes conservent la vérification de sécurité. À vérifier sur iPad.

**RG-100 — Sauvegardes de plusieurs pages :** l’enregistrement courant des notes, objets, texte et tableaux peut utiliser la file dédiée, avec reprise d’un lot interrompu. À vérifier sur iPad.

**RG-101 — Entretien du stockage :** les anciennes révisions locales devenues inutiles sont conservées au moins 30 jours après leur détection, puis peuvent être supprimées. Sur iCloud, seules des copies locales déjà envoyées sont libérées ; aucune suppression des révisions distantes. Le quota iCloud ne diminue pas du seul fait de cette éviction. À vérifier sur appareil.

**RG-100/101 — Sécurité :** les lots interrompus conservent leurs données ; le nettoyage protège aussi les pages orphelines et ne supprime que des révisions locales valides.

**RG-100/101 — Sécurité de reprise :** si un autre appareil a modifié une page après une interruption, le journal reste disponible et la page distante n'est pas remplacée automatiquement. Un enregistrement différé pendant un geste est reprogrammé.

**RG-102 — Reprise des sauvegardes :** une différence de représentation du même dossier ne doit plus empêcher la récupération d'un lot interrompu. Les vérifications d'intégrité et de conflit restent en place. À vérifier sur iPad.

**RG-103 — Bibliothèque :** les tris et regroupements des carnets et dossiers sont réutilisés tant que la bibliothèque n'a pas changé. Aucun changement de présentation.

**RG-104 — Fluidité :** les objets d'une page disposent d'observations ciblées, sans modifier l'apparence ni le comportement des outils.

- P2 (candidat) : observations locales des pages et des traitements photo, catalogue à invalidations ciblées ; tests et protocole de performance RG-105–108. Aucun changement d'interface ni de format.

**P2.2 (candidat) :** les modifications courantes de pages et d'objets actualisent moins de composants, les observateurs et caches de pages supprimées sont libérés, le classement de la bibliothèque est ajusté sans refaire tous les tris. L'apparence, les gestes et le format des carnets restent inchangés. Validation iPad et mesures de fluidité/autonomie encore requises.

**Validation technique :** les mises à jour stables sont publiées seulement après compilation, contrôle des fichiers et campagnes de tests automatiques du même commit. Le test sur iPad réel reste nécessaire. [Détails CI](docs/CI_MODULES.md).

- Validation de la distribution : correction de la configuration de transfert des binaires XCTest, couverture inchangée.


### Migration Swift 6 — candidat non livré (08/12/2026)
Correction des frontières de concurrence des caches, de l'export et des menus, sans modification volontaire des carnets ou de l'interface. Compilation et tests à confirmer sur GitHub.

Les contrôles de rendu Metal 4 distinguent le simulateur et les appareils compatibles. Le mode expérimental conserve les rasters régionaux d'encre déjà calculés pour éviter leur recopie dans des surfaces Metal ; les facteurs de surlignage restent calculés par Metal. Le mode Normal reste le réglage par défaut. La fluidité et l'autonomie doivent être vérifiées sur iPad.

- Migration Swift 6 (candidat non livré) : séparation de la caméra matérielle et de l'interface, correction des notifications de galerie. Validation iPad nécessaire.

- Migration Swift 6 : protection des retours vidéo/capture obsolètes lors de la reprise, tests supplémentaires (candidat non livré).

- Migration Metal 4 (candidat non livré) : surfaces graphiques partagées, budget mémoire global, facteurs de surlignage et index de zones modifiées. Validation nécessaire avant activation.

- Migration Metal 4 : option expérimentale dans Réglages > Pages pour comparer le surlignage incrémental et le rendu natif. Désactivée par défaut avant validation sur iPad, avec repli automatique. Aucun changement de carnet.

- Validation Metal : le rendu natif désactivé ne crée pas de ressources Metal ; tests de révision, réutilisation des tuiles et budget ajoutés (candidat non livré).

- Migration Metal 4 (non livrée) : ordonnanceur global des travaux graphiques et préparation de la présentation directe des annotations. Le rendu de référence reste disponible.

- Migration Metal 4 (non livrée) : gestionnaire commun des textures d'encre, de surlignage et de masque ; compositor direct préparé pour validation.

- Moteur expérimental : Réglages > Pages > Moteur graphique, choisir Normal ou Metal 4 (expérimental), puis fermer et rouvrir le carnet. Le moteur Normal reste le réglage par défaut. En mode Metal, l'aperçu des stylos GPen T opaques est maintenant incrémental sur GPU (RTI-02), avec repli PencilKit. Le candidat RG-140 lisse les courbes et contours et demande jusqu'à 120 i/s sur écran compatible pendant le geste Metal ; le profil manuel conserve son échantillonnage. Le dessin final conserve son format PencilKit ; le cache GPU régional est maintenant présenté aussi sur une page d'encre seule, avec repli natif, et dans le plan composé lorsque les masques ou les surlignages l'exigent. La source exacte des tuiles reste rasterisée par PencilKit pour les suffixes ou reconstructions ; le transfert final RTI-02 vers le cache est raccordé pour les gestes admissibles, sans raster intermédiaire dans ce fournisseur ; le rendu de secours devient paresseux pour les ajouts admissibles (base affichée ou vide), avec remplacement des calques au double reçu GPU/drawable ; les ouvertures et cas non admissibles gardent la référence, validation physique à faire. Le lasso d'encre de taille significative peut utiliser la géométrie GPU et les masques persistants opaques sont appliqués au trait sur GPU lorsque leur géométrie est admissible ; repli canonique et autres objets conservés. La gomme partielle peut appliquer directement sa couverture vectorielle dans la passe GPU et réutilise le cache d'encre lors du passage en composition. Les facteurs des surligneurs vectoriels admissibles sont calculés et fusionnés sur GPU, puis présentés dans un calque recadré par page ; les formes contraintes, le surligneur actif et la géométrie canonique de gomme objet restent sur leur chemin de référence. Au zoom, le niveau de rendu précédent est conservé si le contenu ne change pas, avec priorité aux tuiles visibles et regroupement des changements de résolution. Les miniatures du volet Pages peuvent réutiliser l'encre GPU après deux secondes de regroupement, sans modifier le contenu du carnet ou l'export. Certains chemins complexes restent natifs ; à valider sur iPad avant livraison stable.

- Validation du moteur graphique : protections contre les anciennes images GPU et tests supplémentaires de gomme/ressources (candidat non livré).

- Moteur Metal expérimental (non livré) : cache d'encre par régions, réutilisation des tuiles intactes et aperçu GPU incrémental pour les stylos opaques GPen T. Repli natif sans changement de carnet.

- Moteur expérimental : acquisition des surfaces Metal hors interface, annulation des demandes dépassées et suppression du rendu de secours quand la présentation est confirmée (candidat non livré).

- Moteur expérimental : présentation régionale des annotations, tuiles intactes et zone visible uniquement (candidat non livré).

- Moteur expérimental : réutilisation bornée des allocations GPU et budgets adaptatifs préparés (candidat non livré).

- Moteur expérimental : réglage des ressources selon mémoire, température, mode économie d'énergie et activité ; suspension des travaux secondaires pendant l'écriture (candidat non livré).

- Moteur expérimental : protections supplémentaires contre les travaux inutiles pendant un geste et les budgets dépassés, tests de réutilisation mémoire. Candidat non livré.

- Validation du candidat Metal : maintien du test de débordement clavier dans la campagne Swift 6.

- 09/12/2026 — RG-136 (candidat) : le défilement Metal évite de recréer une surface GPU pour une image d'encre déjà prête et ne démarre pas le cache Metal de surlignage sur une page sans surligneur. Aucune réduction de résolution ; tests et confirmation sur iPad nécessaires.

- 09/12/2026 — CI-05 : après des délais d'attente intermittents du simulateur, les tests de l'interface sont répartis en groupes plus courts. Les mêmes scénarios et les mêmes contrôles de publication restent obligatoires ; aucun changement de l'application.

- 09/12/2026 — CI-06 : les tests attendent l'accueil réellement utilisable après lancement en évitant les recherches d'accessibilité redondantes. Vérification du carnet après fermeture/réouverture inchangée ; aucun changement visible de l'application.

- CI-06a : une correction des tests déclenche également la vérification IPA pour permettre la livraison du commit exact, sans contournement de la validation.

- CI-06b : correction de compilation de deux attentes dans les tests de démarrage, sans modification de l'application ni réduction des contrôles.

### Volet IA des diapos et notes (RG-137, RG-155)
En mode Diapos et notes, le volet est **fermé au démarrage du cours** (depuis le 14/12/2026) ; ses réponses sont mises en forme (titres, puces, gras, tableaux, formules simples) au lieu d'afficher les symboles markdown, et l'ouvrir ou le fermer ne fait pas défiler le carnet : touche le bouton IA pour l'ouvrir à droite, aligné avec celui des pages. Le bouton IA est placé juste avant Diapos et notes : il ouvre ou ferme le volet, même pendant un cours. La croix permet aussi de le fermer pour retrouver toute la largeur d'écriture. Touche ailleurs dans le carnet pour revenir à toutes les diapositives. Si toutes sont déjà affichées, ce toucher ferme le volet. Le premier toucher après sélection ne ferme donc pas le volet ; le bouton Toutes réinitialise seulement le filtre. Quatre onglets : retranscription du texte original par IA, explication détaillée adaptée à « Personnaliser l'IA », compléments utiles et corrections. Touche une diapo pour filtrer, ou une carte du volet pour revenir à son emplacement. La conversation reste accessible en bas. Le réglage de génération automatique reste indépendant ; générer les contenus manquants utilise le fournisseur choisi. Dans les options, « Compiler les notes en fin de carnet » permet de choisir plusieurs catégories et de créer des pages clavier éditables pour toutes les diapos sans nouvelle requête. Le contenu non généré est indiqué et les sources sont conservées. Mets à jour les autres appareils avant d'éditer un carnet contenant une retranscription IA : les anciennes versions le protègent en lecture seule.
- 09/12/2026 — RG-137 (candidat) : nouveau volet IA permanent, navigation par diapo et compilation en notes clavier ; validation CI et iPad requises.

- 09/12/2026 — RG-137a : correction d'une déclaration Swift dupliquée dans le nouveau volet IA ; validation intégrale toujours requise.

- 09/12/2026 — RG-137b : le volet IA peut être fermé pendant un cours ; toucher ailleurs dans le carnet désélectionne la diapo et réaffiche tous les résultats.

- 09/12/2026 — RG-137c : toucher ailleurs réinitialise le filtre puis ferme le volet au toucher suivant ; si Toutes est déjà affiché, le volet se ferme directement.

- 09/12/2026 — CI-07 : stabilisation des tests du formulaire de création lors des lenteurs du simulateur ; aucune modification visible de l'application ni réduction des vérifications de sauvegarde.

- 09/12/2026 — CI-08 : les tests d'interaction IA initialisent le mode de navigation au doigt indépendamment du test de dessin ; recherches d'accessibilité redondantes réduites dans le test de réordre. Aucun changement de comportement de l'application.

- 09/12/2026 — RG-138 : la trame de la couverture Risographie reste dans son rectangle imprimé, avec les mêmes points et le même grain ; la fiche de dossier laisse davantage d'espace autour de l'aperçu Boîte. Collection Horizons et volet IA conservés.
- 09/12/2026 — RG-139 : le papier et l'encre utilisent la même hauteur en mode cours, notamment quatre diapos 4:3 ; les anciens carnets et leurs annotations restent intacts. Validation sur iPad requise.

- 12/12/2026 — Metal expérimental : fond papier uni fusionné avec le facteur de surlignage dans le drawable existant, contrôle d'identité du transfert final R8. Autres fonds et mode Normal inchangés.

- 12/12/2026 — RG-148 : cadrage guidé par la diapo suivie, vérification plus fine du cliché, détection des bandes progressives, réduction des recherches de contours au repos. Fusion et révisions expérimentales désactivées avant validation v7 ; CI et appareil requis.

- 12/12/2026 — RG-149 : correction de la compilation de l'écran caméra en mode cours, sans changement visible ni retrait du moteur RG-148.

- 15/12/2026 — IA #87 (candidat) : prompts pédagogiques multi-fournisseurs, contexte OCR intégral, JSON portable, priorité Gemini 3.5 Flash-Lite / 3.8 Flash avec offre Free Tier vérifiée, quotas par projet, aucun secours inter-fournisseur automatique. Intégration et validation réelle à confirmer.
