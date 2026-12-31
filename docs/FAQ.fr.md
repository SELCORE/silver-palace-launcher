# Lanceur Silver Palace pour Mac : questions fréquentes

[English](FAQ.en.md) · [한국어](FAQ.ko.md) · [日本語](FAQ.ja.md) · [简体中文](FAQ.zh-Hans.md) · [繁體中文](FAQ.zh-Hant.md) · [ไทย](FAQ.th.md) · **Français** · [Deutsch](FAQ.de.md) · [Español](FAQ.es.md) · [Русский](FAQ.ru.md) · [Português (Brasil)](FAQ.pt-BR.md) · [Bahasa Indonesia](FAQ.id.md)

Cherche ton problème. Chaque réponse donne la cause, la solution et le réglage concerné (lanceur 0.5.0). Ouvre les réglages avec le bouton **Réglages** de l'écran principal ou ⌘,. Il y a sept onglets : **Général**, **Graphismes**, **Jeu** et **Stockage** pour tous les jours, **Dépannage**, **Avancé** et **Expérimental** pour le dépannage. Les réglages peu utilisés sont repliés sur une ligne, clique dessus pour les ouvrir. Tu ne sais pas par où commencer ? Appuie sur **Dépannage > Réparer automatiquement**, puis sur **Vérifier seulement**. Si ça ne suffit pas, signale le problème ou demande sur [Discord](https://discord.gg/y9mxJv2ctT).

- [Avant de commencer](#avant-de-commencer) (9)
- [Installation et téléchargement](#installation-et-téléchargement) (18)
- [Mises à jour](#mises-à-jour) (8)
- [Démarrer et quitter](#démarrer-et-quitter) (14)
- [Connexion et compte](#connexion-et-compte) (7)
- [Affichage et graphismes](#affichage-et-graphismes) (21)
- [Manette, commandes et son](#manette-commandes-et-son) (13)
- [Langue](#langue) (4)
- [Performances, chaleur et mémoire](#performances-chaleur-et-mémoire) (8)
- [Wine et réglages avancés](#wine-et-réglages-avancés) (8)
- [Utiliser le lanceur](#utiliser-le-lanceur) (4)
- [Signaler et demander de l'aide](#signaler-et-demander-de-laide) (7)

## Avant de commencer

### 1. C'est quoi ce lanceur ? Il est officiel ?

Non. C'est un lanceur gratuit qui fait tourner la version Windows de Silver Palace sur les Mac Apple Silicon, avec Wine (un logiciel qui fait tourner des programmes Windows sur Mac) et D3DMetal d'Apple. Il n'a aucun lien avec Elementa Games, Apple ou CodeWeavers.

Le téléchargement, l'installation et les patchs du jeu passent toujours par le lanceur officiel de l'éditeur. Ce lanceur le fait tourner en arrière-plan, caché, et règle tout pour ton Mac. Le support du jeu ne prend pas en charge le Mac, alors signale les problèmes du lanceur ici.

### 2. Je risque un ban ?

Personne ne peut promettre que c'est sans risque. L'éditeur ne prend pas officiellement en charge le Mac ni Wine, et on ne peut pas savoir de l'extérieur comment l'anti-triche (ACE) décide. Ce qui arrive à ton compte est à tes propres risques.

Pour limiter le risque, ne touche pas à l'onglet **Expérimental**. Le ray tracing, MetalFX pour la génération d'images FSR, la gestion de tpshell, le Wine arm64 et le changement de compte ont chacun leur propre avertissement de ban. Si tu ne peux pas te permettre de perdre ton compte, Windows reste le plus sûr.

### 3. Ça marche sur mon Mac ?

- **Puce** : Apple Silicon uniquement (M1 ou plus récent). Les Mac Intel ne marchent pas.
- **macOS** : 27 est recommandé. Le jeu démarre aussi à partir de 26.6, c'est confirmé. Sous 26.2 et 15.5, la fenêtre du jeu n'est jamais apparue. Aucun retour pour 26.3 à 26.5. Le lanceur lui-même s'ouvre à partir de macOS 14.
- **Mémoire** : 16 Go minimum. Avec 8 Go, le jeu est difficilement jouable : sur un M2 avec 8 Go, quelqu'un n'a eu qu'environ 1 à 10 FPS, même avec **Configuration modeste** activé et les graphismes au plus bas.
- **Espace libre** : environ 124 Go pour le premier téléchargement, plus quelques Go pour Wine et l'environnement Windows.
- **Rosetta 2** : indispensable.

Les Mac déjà testés sont dans le [tableau de compatibilité](README.fr.md#compatibilité-mac-rapports-reçus-jusquici).

### 4. Combien de FPS je vais avoir ?

Ça dépend beaucoup du Mac, de la résolution et de la scène. Quelques retours :

- **M1 Pro 16 Go** (Équilibré, upscaling, 1728x1117, limite à 60) : environ 30 dans les premières zones, 41 à 51 FPS de moyenne selon le lanceur
- **M5 Pro 24 Go** (limite à 60) : 50 à 58 FPS de moyenne sur de longues sessions, avec des chutes à 10-36 dans les moments lourds

Les premières fois sont plus lentes, le temps de créer les shaders. Pour partager ton résultat, ouvre **Signaler un problème…** et choisis **Ça marche : partager les résultats de mon Mac**.

### 5. Le jeu fait 42 Go. Pourquoi il me faut 124 Go ?

Le téléchargement fait environ 42 Go, mais les morceaux compressés et les fichiers décompressés restent un moment ensemble sur le disque. La configuration PC officielle demande aussi 115 Go (façon Windows de compter), soit environ 124 Go sur Mac.

Le lanceur vérifie l'espace libre avant le premier téléchargement. S'il en manque, il te prévient et tu peux choisir **Télécharger quand même**, mais si le disque se remplit en route, l'installation échoue. Si tu manques de place, passe sur un SSD externe avant de télécharger.

### 6. Comment installer Rosetta 2 ?

Ouvre le Terminal, colle cette ligne et appuie sur Retour.

`softwareupdate --install-rosetta --agree-to-license`

Reviens ensuite au lanceur et appuie de nouveau sur le gros bouton. Une seule fois suffit. Tu peux vérifier s'il est installé dans **Dépannage > Vérifier seulement**.

### 7. Je peux récupérer le jeu depuis mon PC Windows ?

Oui. Copie le dossier du jeu sur le Mac, avec un disque externe par exemple, puis sélectionne-le avec **Jeu > Importer un dossier du jeu…**. Il est copié dans `C:\Games\SilverPalace`, dans l'environnement Windows du lanceur.

- Termine d'abord la préparation de Wine avec **Préparer**.
- Un jeu déjà présent à cet endroit est remplacé.
- Depuis un autre disque, il faut assez de place libre pour tout le jeu.
- Si le lanceur officiel ne reconnaît pas le dossier importé, il peut quand même redemander un téléchargement.
- Il faut aussi le lanceur officiel pour jouer. S'il manque, installe-le avec **Télécharger** ou **Jeu > Installer depuis le programme d'installation…**.

### 8. J'ai déjà CrossOver ou Whisky. C'est un problème ?

Non. Ce lanceur utilise son propre Wine et son propre environnement Windows, et **Forcer à quitter** ne ferme que ses propres processus. Si tu y as déjà téléchargé le jeu, **Jeu > Chercher un jeu déjà téléchargé…** le trouve et l'importe. Les disques externes sont aussi parcourus.

### 9. Où sont rangés les fichiers ?

Wine, l'environnement Windows, le jeu, les réglages et les journaux sont tous dans un seul dossier.

`~/Library/Application Support/Silver Palace Launcher`

**Stockage > Dossier de données** affiche sa taille et **Afficher dans le Finder** l'ouvre. Ne supprime et ne déplace rien à la main dedans. Pour le déplacer, utilise **Déplacer vers un SSD externe…**. Pour faire de la place, utilise **Nettoyage**.

## Installation et téléchargement

### 10. Comment tout installer, du début à la fin ?

- Télécharge `SilverPalaceLauncher.dmg` depuis la [page des versions](https://github.com/SELCORE/silver-palace-launcher/releases/latest), ouvre-le et glisse l'app dans **Applications**.
- Ouvre-la depuis Applications. Si macOS la bloque, regarde la question suivante.
- Appuie une fois sur **Installer**. Le lanceur prend les réglages conseillés pour ton Mac et télécharge tout, jeu compris. Appuyer vaut aussi acceptation de la licence D3DMetal d'Apple, que tu peux lire juste sous le bouton.
- Accepte toi-même les conditions de l'éditeur du jeu et connecte-toi quand c'est demandé. Quand le bouton affiche **Jouer**, tu peux jouer.

Il y a un guide avec des images dans [Commencer ici](START.fr.md).

### 11. macOS refuse d'ouvrir l'app la première fois

L'app n'est pas notariée, donc macOS la bloque une fois. C'est normal.

- Ouvre le lanceur depuis Applications et appuie sur **Terminé** quand l'alerte apparaît. N'appuie pas sur **Placer dans la corbeille**.
- Ouvre **Réglages Système > Confidentialité et sécurité**, descends tout en bas et appuie sur **Ouvrir quand même**.
- Appuie encore sur **Ouvrir quand même**, puis entre ton mot de passe Mac ou utilise Touch ID si on te le demande.

Si macOS dit que l'app est endommagée, supprime-la et retélécharge le dmg depuis la page des versions.

### 12. Faut-il passer par la configuration personnalisée ?

Non. **Installer** utilise déjà les réglages conseillés pour ton Mac. Juste en dessous, **Configuration personnalisée** est pour ceux qui veulent choisir dès le départ le moteur graphique, DirectX, le comportement en jeu et les commandes. Dans les deux cas, tout se change plus tard dans les réglages.

### 13. La préparation (environnement Windows) se bloque ou affiche une erreur kernel32.dll

Ça arrive quand le disque se remplit ou que la préparation est coupée en cours de route. Dans nos tests, les deux cas affichaient exactement le même `could not load kernel32.dll (c0000135)`. ([#17](https://github.com/SELCORE/silver-palace-launcher/issues/17))

- Mets le lanceur à jour en 0.4.6 ou plus. Il repère un environnement à moitié fait et le refait.
- Libère au moins 2,5 Go.
- Appuie de nouveau sur le gros bouton, ou sur **Dépannage > Réparer automatiquement**.
- Laisse tout ouvert pendant la création, qui prend 1 à 2 minutes.

Il faudra peut-être te reconnecter ensuite.

### 14. Le téléchargement reste sur « Vérification de l'installateur officiel »

Sur certains réseaux, le serveur d'installation de l'éditeur ne répond pas. Le lanceur attend 45 secondes au maximum par essai, puis télécharge directement depuis le CDN officiel.

- Mets le lanceur à jour et laisse-lui une ou deux minutes.
- Essaie un autre réseau, comme le partage de connexion de ton téléphone.
- Toujours bloqué ? Télécharge toi-même l'installateur PC sur le [site officiel](https://silverpalace.elementagames.com) et sélectionne-le avec **Jeu > Installer depuis le programme d'installation…**.

### 15. Une fenêtre d'installation s'est ouverte. J'appuie sur quoi ?

C'est l'installateur officiel de l'éditeur. Lis et accepte les conditions, puis appuie sur Installer. C'est à toi de les accepter, donc le lanceur n'appuie pas à ta place.

Garde l'emplacement par défaut, `C:\Program Files\SilverPalaceLauncherGlobal`. Ce disque C: est un disque virtuel dans le dossier de données du lanceur. Si tu as déplacé ce dossier sur un disque externe, le jeu sera donc aussi sur ce disque.

### 16. À la première installation, que se passe-t-il quand le lanceur officiel s'ouvre ?

Le lanceur appuie pour toi sur le bouton de téléchargement du lanceur officiel. Si une petite fenêtre s'affiche avant et l'en empêche, le lanceur officiel reste ouvert : vérifie l'emplacement et continue toi-même. Dans les deux cas, la progression s'affiche sur l'écran principal de ce lanceur.

### 17. Le téléchargement échoue avec « Failed to fetch settings (- 4 ) »

Le lanceur officiel a envoyé les infos de ton appareil au serveur de l'éditeur, qui a refusé. Le serveur a bien été joint, donc ta connexion n'est pas coupée. On ne sait pas encore pourquoi il refuse. À essayer (aucune solution confirmée) :

- Vérifie que l'heure se règle automatiquement dans **Réglages Système > Général > Date et heure**
- Coupe ton VPN si tu en as un, sinon essaie un autre réseau
- Réessaie un peu plus tard

Si ça continue, signale le problème en précisant ton pays et si tu utilises un VPN.

### 18. Le lanceur officiel dit que ma config est trop faible

Il compare les composants de ton Mac à ceux d'un PC Windows, donc ce message peut apparaître. Appuie sur Confirmer et continue. Ça ne bloque ni le téléchargement ni le jeu. Pour savoir si c'est vraiment jouable, regarde plutôt le [tableau de compatibilité](README.fr.md#compatibilité-mac-rapports-reçus-jusquici).

### 19. Le téléchargement est très lent

C'est le lanceur officiel qui télécharge, donc la vitesse dépend du serveur de l'éditeur et de ta connexion.

- Branche un câble ou rapproche-toi du Wi-Fi. Si tu utilises un VPN, compare avec et sans.
- Le téléchargement s'arrête aussi quand le Mac dort. Branche-le et désactive la mise en veille automatique.
- Si le chiffre ne bouge plus depuis longtemps, lis « Téléchargement bloqué » plus bas.

### 20. Je peux quitter le lanceur ou éteindre le Mac pendant le téléchargement ?

Oui. Ce qui est déjà téléchargé reste, et ça reprend la fois suivante. Si tu fermes juste la fenêtre, le lanceur reste dans la barre des menus et continue. Après un arrêt ou une mise en veille, rouvre le lanceur et appuie sur **Reprendre**.

Ne quitte rien pendant la décompression des fichiers ou le déplacement du dossier de données.

### 21. Ça dit que le téléchargement est bloqué

Appuie sur **Reprendre** et le lanceur officiel reprend. Sinon, ouvre sa fenêtre avec **Afficher le lanceur** et appuie sur Continuer. S'il y a une erreur dans cette fenêtre, c'est la cause. Le téléchargement ne peut pas reprendre pendant que le jeu tourne.

### 22. Le lanceur officiel affiche « Installing », mais ici c'est bloqué (par exemple à 44,1 Go)

Le téléchargement est fini et le lanceur officiel décompresse les fichiers. Le dossier ne grossit pas pendant ce temps, donc les anciennes versions croyaient à un blocage. Maintenant, le lanceur indique que les fichiers du jeu sont en cours de décompression. N'appuie pas sur **Reprendre**, attends. Ça peut être long selon le Mac et le disque, et il faut toujours de l'espace libre.

### 23. Je peux l'installer sur un SSD externe ?

Oui. Le plus rapide est d'utiliser **Stockage > Déplacer vers un SSD externe…** avant de télécharger le jeu.

- Le disque doit être en **APFS** ou **Mac OS étendu**. exFAT et NTFS ne marchent pas. Le formater avec Utilitaire de disque efface tout, alors fais d'abord une sauvegarde.
- Garde-le branché pour jouer. S'il manque, le lanceur t'indique quel disque il attend.
- Les disques durs et les clés USB lentes chargent longtemps et saccadent, on les déconseille.

### 24. Je veux déplacer le jeu installé sur un autre disque

Appuie sur **Stockage > Déplacer vers un SSD externe…** et choisis un emplacement. Wine, l'environnement Windows et le jeu partent ensemble, et l'ancien emplacement ne garde qu'un lien. Le lanceur vérifie l'espace, copie, compare avec l'original, et ne vide l'ancien emplacement qu'ensuite. Si la copie échoue, tes données restent intactes.

Quitte d'abord le jeu et le lanceur officiel. Ne quitte pas le lanceur et ne débranche pas le disque avant la fin. Pour revenir en arrière, appuie sur **Ramener sur ce Mac** au même endroit.

### 25. L'installateur affiche `Storage available: -1B`

L'espace libre était mal lu pour les chemins de disques externes. C'est corrigé dans Silver Wine sp12. Vérifie dans **Avancé** > Wine que tu as sp12 ou plus, et garde le dossier d'installation par défaut.

### 26. Le jeu est installé, mais le lanceur veut le retélécharger

Le lanceur ne sait plus où est le jeu. Avant de retélécharger, essaie dans cet ordre. ([#11](https://github.com/SELCORE/silver-palace-launcher/issues/11))

- Avec un disque externe, vérifie qu'il est branché
- Appuie sur **Jeu > Trouver le jeu > Rechercher à nouveau** (il cherche aussi tout seul toutes les 30 secondes tant qu'il est ouvert)
- Au même endroit, choisis le programme du jeu avec **Choisir les exécutables manuellement**
- Si le dossier du jeu est ailleurs, utilise **Jeu > Importer un dossier du jeu…**

### 27. Comment vérifier ou réparer les fichiers du jeu ?

C'est le lanceur officiel qui gère les fichiers du jeu. Ouvre sa fenêtre avec **Afficher le lanceur** sur l'écran principal et fais-le là. **Réparer automatiquement** et **Vérifier seulement** dans ce lanceur ne regardent que Wine et l'environnement, pas si les fichiers du jeu sont corrompus.

## Mises à jour

### 28. Comment le lanceur se met à jour ?

Tout seul tant que **Général > Mettre à jour le lanceur automatiquement** est activé (par défaut). Il vérifie au démarrage et toutes les 30 minutes, télécharge en arrière-plan et se remplace quand tu fermes la fenêtre ou quittes le lanceur. Il attend si tu joues. Les petites mises à jour arrivent sans notification.

Pour le faire tout de suite, appuie sur **Général > Vérifier maintenant**. Les nouveautés sont sur la [page des versions](https://github.com/SELCORE/silver-palace-launcher/releases).

### 29. Le lanceur ne se met pas à jour

- Il doit être dans le dossier **Applications**. Si tu l'as ouvert depuis Téléchargements ou depuis le dmg, déplace-le puis rouvre-le.
- Il ne se remplace pas tant que le jeu ou le lanceur officiel tourne. Quitte-les et réessaie.
- Il ne trouve pas les nouvelles versions sur les réseaux qui bloquent GitHub.

Toujours rien ? Télécharge le dmg et remplace l'app dans Applications. Ton jeu et tes réglages sont dans un autre dossier, ils ne bougent pas.

### 30. La nouvelle version pose problème. Je peux revenir en arrière ?

Oui, la version d'avant la mise à jour est conservée. Appuie sur le bouton avec la version dans **Dépannage > Revenir à une version précédente**. Si tu n'as jamais fait de mise à jour depuis l'app, le bouton n'apparaît pas. Ensuite, signale ce qui n'allait pas pour qu'on puisse le corriger.

### 31. Comment s'installent les patchs du jeu ?

Appuie sur **Jouer**. Le lanceur officiel cherche un patch et le télécharge. Une fois fini, appuie encore sur **Jouer**. Pour vérifier à l'avance, utilise **Rechercher des mises à jour du jeu** sur l'écran principal.

Si **Avancé > Lancement du jeu et lanceur officiel > Rechercher les correctifs du jeu automatiquement** est activé (par défaut), il vérifie et télécharge aussi toutes les 6 heures quand la fenêtre est fermée, que le lanceur est dans la barre des menus et que le Mac est branché.

### 32. La mise à jour recommence à zéro à chaque fois que j'appuie sur Jouer

Les anciennes versions pouvaient mettre en pause ou fermer le lanceur officiel pendant qu'il installait un patch. Depuis la 0.4.6, le lanceur attend que les fichiers du jeu ne changent plus. Mets-le à jour et laisse le patch aller au bout une fois.

Si ça recommence, garde le lanceur officiel ouvert avec **Afficher le lanceur** jusqu'à la fin de la mise à jour, et signale le problème.

### 33. Le jeu a pris une petite mise à jour, s'est fermé et n'est pas revenu

Le jeu télécharge lui-même ses correctifs, se ferme et attend que le lanceur officiel le rouvre. Les anciennes versions fermaient parfois le lanceur officiel avant. Depuis la 0.4.7, il reste ouvert jusqu'à la fin de la vérification, et si le jeu ne revient toujours pas, le lanceur le relance une fois. Si ça arrive encore après la mise à jour, appuie simplement de nouveau sur **Jouer**.

### 34. Je peux prétélécharger la prochaine version ?

Pas encore. Pour l'instant, on n'a pas vu le lanceur officiel de Silver Palace proposer de prétéléchargement. Dès que ce sera le cas, on l'ajoutera ici.

### 35. Je dois aussi mettre Wine à jour ?

Non, le lanceur s'en occupe. Quand un nouveau Silver Wine sort, il le remplace une fois le jeu et le lanceur officiel fermés. Pour le faire tout de suite, appuie sur **Remplacer maintenant** dans **Avancé** > Wine. Ton jeu et ta connexion restent. Un Wine que tu as installé toi-même n'est pas touché.

## Démarrer et quitter

### 36. Le jeu ne démarre pas. Je fais quoi en premier ?

- Lis le message près du gros bouton, il donne souvent la raison.
- Appuie sur **Dépannage > Réparer automatiquement**. Les fichiers du jeu ne bougent pas.
- Appuie sur **Dépannage > Vérifier seulement**. Si un bouton apparaît à côté d'une ligne, utilise-le
- Avec macOS 26.2 ou plus ancien, mets macOS à jour
- Ouvre le lanceur officiel avec **Afficher le lanceur** et regarde s'il y a une autre fenêtre ou une erreur
- Redémarre le Mac et réessaie
- Toujours rien ? Utilise **Dépannage > Signaler un problème…**

### 37. Combien de temps avant que la fenêtre du jeu apparaisse ?

Sur le Mac du développeur, environ 16 à 26 secondes à froid, et 9 à 13 secondes quand le lanceur officiel attend déjà en arrière-plan. Ça peut être plus long selon le Mac, le disque et les patchs. Le tout premier lancement peut prendre quelques minutes à cause des shaders. Si la mémoire ou le CPU bougent dans le journal en direct, attends encore un peu.

### 38. Le lancement échoue de temps en temps

Avec **Avancé > Lancement du jeu et lanceur officiel > Réessayer si le lancement échoue** activé (par défaut), le lanceur réessaie jusqu'à trois fois, après 5, 10 et 20 secondes. Si les trois échouent, regarde le lanceur officiel avec **Afficher le lanceur**. Souvent, une mise à jour ou une fenêtre t'y attend.

### 39. Il affiche « no Qt platform plugin could be initialized »

Après un changement de moteur graphique, il manque un fichier dont le lanceur officiel a besoin (d3d9.dll). Les versions actuelles le remettent quand tu appuies sur **Jouer**. Si le message revient, appuie sur **Dépannage > Réparer automatiquement**.

### 40. La fenêtre du jeu n'apparaît jamais, mais la mémoire grimpe sans arrêt

C'est un problème signalé sous macOS 26.2 et 15.5. Changer de moteur n'y a rien changé, mais le même Mac a pu lancer le jeu après la mise à jour vers macOS 27. Mets à jour dans **Réglages Système > Général > Mise à jour de logiciels**. ([#6](https://github.com/SELCORE/silver-palace-launcher/issues/6)) ([#9](https://github.com/SELCORE/silver-palace-launcher/issues/9))

Pour éviter que le Mac se fige, le lanceur ferme le jeu s'il dépasse 70 % de la mémoire avant l'arrivée de la fenêtre (40 % si la pression mémoire est critique). Une fois la fenêtre apparue, il ne ferme plus jamais le jeu à cause de la mémoire.

### 41. Le jeu tourne, mais je ne trouve pas sa fenêtre

Elle est peut-être sur un autre bureau, en plein écran ou réduite dans le Dock. Cherche-la avec Mission Control (F3 ou ⌃↑) ou l'icône du jeu dans le Dock, et regarde aussi ton écran externe. Le journal en direct de l'écran principal indique où elle se trouve.

### 42. La fenêtre du jeu est toute noire ou semble figée

Clique dessus pour la mettre au premier plan. Quand d'autres fenêtres la cachent complètement, le jeu arrête de dessiner. Si le clic ne change rien et que tu entends seulement le son, lis la question suivante.

### 43. Ça reste bloqué sur l'avertissement d'épilepsie (avec le son)

macOS a cessé d'accepter les commandes graphiques du jeu, donc attendre ne sert à rien. ([#18](https://github.com/SELCORE/silver-palace-launcher/issues/18))

- Depuis la 0.4.6, le lanceur te prévient en 10 à 40 secondes et relance le jeu une fois si ça arrive dans les 5 minutes après le lancement.
- Pour le faire toi-même, appuie sur **Forcer à quitter** et relance. Certains ont pu passer après un nouveau lancement.
- Si ça arrive souvent, désactive **Graphismes > Moteur graphique > Mise à l'échelle MetalFX (DLSS)**, ainsi que **Rendu avec Metal 4** et **Génération d'images FSR via MetalFX (expérimental)** dans **Expérimental > Graphismes** si tu les avais activés.

On cherche encore la cause exacte.

### 44. Le jeu se ferme peu après le lancement

- Mets le lanceur à jour en 0.4.6 ou plus. Avant, le ray tracing pouvait rester activé dans les réglages du jeu même coupé dans le lanceur, et le jeu plantait en moins d'une minute. C'est corrigé.
- Choisis **Configuration modeste** dans **Graphismes > Mode de performances** et réessaie. Si ça marche, un réglage graphique est en cause.
- Si tu as écrit quelque chose dans **Avancé > Variables d'environnement**, vide le champ.
- S'il se ferme encore, signale le problème juste après. Le rapport contiendra les données de ta dernière session.

### 45. Le jeu est figé. Comment le quitter ?

Appuie sur le **Forcer à quitter** rouge de l'écran principal ou sur ⌃⌥⌘G. Ça ferme le jeu, le lanceur officiel caché et tous les processus Wine restants de ce lanceur, même si Wine est lui-même bloqué. Tes autres apps ne sont pas touchées. La progression non sauvegardée peut être perdue.

Pour que ce soit automatique, active **Dépannage > Fermer automatiquement un jeu figé**. Si le jeu ne répond plus depuis 30 secondes au premier plan, le lanceur attend encore 1 minute puis le ferme.

### 46. Des processus Wine restent après avoir quitté le jeu

C'est peut-être juste le lanceur officiel qui se repose en arrière-plan pour le prochain lancement. Il utilise alors très peu de CPU. Pour tout fermer, utilise **Forcer à quitter**, ou **Avancé** > Wine > **Outils** > **Quitter tous les Wine**. Fermer les processus un par un dans le Moniteur d'activité, ou forcer le lanceur à quitter, laisse plus souvent des restes.

### 47. Je peux me passer du lanceur officiel ?

Non. Le jeu ne tourne que s'il est ouvert par le lanceur officiel, donc ce lanceur le démarre caché et appuie sur les boutons pour toi. Avec **Avancé > Lancement du jeu et lanceur officiel > Préouvrir le lanceur officiel à l’ouverture de ce lanceur**, il vérifie les mises à jour à l'avance et attend, et le jeu démarre plus vite.

### 48. Je peux lancer le jeu dès l'ouverture du lanceur ?

Active **Général > Lancer le jeu à l'ouverture du lanceur**. Juste au-dessus, **Quand le jeu se ferme** permet de choisir si le lanceur réapparaît, se ferme ou reste tel quel après ta partie.

### 49. Ouvrir le centre utilisateur fait planter le jeu avec « fatal error »

Les pages web du jeu ne pouvaient pas utiliser le GPU sous Wine. Les versions actuelles désactivent le GPU pour ces pages à chaque lancement, dans le fichier de réglages du jeu (Engine.ini). Mets le lanceur à jour et ouvre toujours le jeu depuis le lanceur. ([#12](https://github.com/SELCORE/silver-palace-launcher/issues/12))

## Connexion et compte

### 50. La connexion affiche « Authentication failed »

La connexion s'ouvre dans ton navigateur par défaut. Chez une personne, elle échouait avec Safari par défaut et a marché après être passée à Chrome. On ne sait pas encore ce qui bloque dans Safari. ([#7](https://github.com/SELCORE/silver-palace-launcher/issues/7))

- Choisis Chrome ou un autre navigateur dans **Réglages Système > Bureau et Dock > Navigateur web par défaut**
- Recommence la connexion depuis le jeu

### 51. La fenêtre de connexion est noire

Ça arrive avec DX11. Quitte le jeu, mets DirectX sur **Auto** ou DX12 dans **Graphismes > Moteur graphique**, puis relance. Le moteur DXMT ne gère que DX11, donc passe aussi le moteur sur D3DMetal.

### 52. La connexion échoue avec -21001 ou charge sans fin

Le jeu n'arrive pas à joindre le serveur de configuration ou de connexion. Ça arrive aussi sous Windows, c'est un problème de réseau.

- Regarde si `login.elementagames.com` s'ouvre dans ton navigateur
- Essaie un autre réseau. Le partage de connexion d'un téléphone a marché pour quelqu'un
- Essaie un VPN réglé sur Singapour ou le Japon
- Si tu utilises déjà un VPN, coupe-le

### 53. Je veux utiliser un proxy

Mets `host:port` ou `socks5://host:port` dans **Avancé > Variables d'environnement > Proxy** et appuie sur Retour (exemple : `127.0.0.1:7890`). Il est transmis au lanceur officiel, au jeu et aux pages de connexion, mais on n'a pas encore vérifié lesquels l'utilisent vraiment. Si ça ne marche pas, un VPN pour tout le Mac est plus fiable. Vide le champ pour le désactiver.

### 54. Je dois me reconnecter à chaque fois

Une fois après une mise à jour ou la recréation de l'environnement Windows, c'est normal. Ça peut aussi arriver après avoir activé ou désactivé le Wine arm64. Si c'est à chaque fois, quitte depuis le menu du jeu plutôt qu'avec **Forcer à quitter**, et si ça continue, signale-le.

### 55. Je peux passer vite d'un compte à l'autre ?

Il y a une fonction expérimentale. Active **Expérimental > Comptes > Changement de compte**, puis :

- Connecte-toi dans le jeu, quitte-le et appuie sur **Enregistrer la connexion actuelle**.
- Plus tard, choisis un compte et appuie sur **Utiliser**. L'état d'avant le changement est gardé sous **Avant le dernier changement**.

**Lis ceci avant de l'activer.** Elle copie les fichiers de connexion et les valeurs de registre du jeu. Si l'éditeur s'y oppose, ton compte peut être banni. Les comptes enregistrés ne quittent jamais ce Mac et ne sont jamais dans les rapports. Tu ne peux passer que d'un compte à l'autre enregistrés avec le même type de Wine.

### 56. Je peux utiliser mon compte Windows ou mobile ?

Tu te connectes avec ton compte de l'éditeur. Ce lanceur fait tourner la version Windows normale, donc prends le même compte et le même serveur que sous Windows. Le partage de la progression entre appareils dépend de l'éditeur, regarde les annonces du jeu. Le lanceur ne demande et n'envoie jamais ton mot de passe. Si un lanceur te le demande, c'est un faux.

## Affichage et graphismes

### 57. D3DMetal ou DXMT ?

Ça se règle dans **Graphismes > Moteur graphique > Moteur**.

- **D3DMetal (par défaut, conseillé)** : fait par Apple, gère DX11 et DX12, et peut utiliser MetalFX.
- **DXMT** : DX11 seulement. Utile pour comparer si D3DMetal pose problème. Il a des soucis de points noirs et de fenêtre de connexion noire.

Un nouveau moteur s'applique au prochain lancement.

### 58. Comment installer D3DMetal ?

Appuie sur **Graphismes > Obtenir D3DMetal…**, lis et accepte la licence d'Apple, et le lanceur le télécharge et l'installe : 4.0 bêta sous macOS 27, 3.0 sur les versions plus anciennes. Il vérifie aussi la somme de contrôle et la signature d'Apple.

Tu peux aussi télécharger toi-même « Evaluation environment for Windows games » chez Apple et ajouter l'image disque avec **Importer…**. Sans D3DMetal, le jeu démarre avec DXMT.

### 59. D3DMetal 4.0 bêta ou 3.0 ?

Sous macOS 27, 4.0 bêta est la version par défaut. Si l'image se fige ou que le jeu ne démarre pas, passe à 3.0 dans **Graphismes > Version de D3DMetal**. Cette version est téléchargée et remplacée. Les shaders sont refaits après le changement, donc ça peut saccader les premières fois. **Rendu avec Metal 4** et les options expérimentales de génération d'images ne marchent qu'avec la 4.0. Si des lignes bleues clignotent, mets d'abord macOS à jour, puis essaie la 3.0 si elles sont toujours là.

### 60. DirectX : Automatique, DX11 ou DX12 ?

Laisse **Auto**. DX11 peut rendre noire la fenêtre de connexion du jeu, donc ne le choisis que si tu as une raison. Avec le moteur DXMT, il faut DX11.

### 61. C'est quoi MetalFX (DLSS) et comment l'activer ?

Le jeu calcule l'image en plus basse résolution et la technologie d'Apple l'agrandit, ce qui augmente les FPS.

- Active **Graphismes > Moteur graphique > Mise à l'échelle MetalFX (DLSS)** et relance le jeu. C'est désactivé sur une nouvelle installation.
- Dans les réglages graphiques du jeu, choisis DLSS pour l'anticrénelage.

Quelqu'un a signalé un blocage après environ 15 minutes avec des réglages très lourds (4K Ultra). Si ça t'arrive, désactive MetalFX et choisis TSR ou FSR dans le jeu.

### 62. Les FPS sont bas. Comment en gagner ?

Essaie une chose à la fois, en commençant par la plus efficace.

- Joue encore quelques fois. Au début, la création des shaders ralentit tout.
- Désactive **Graphismes > Affichage > Résolution Retina (plus net mais plus lourd)**
- Utilise un upscaler dans le jeu (DLSS, TSR, FSR) en qualité Équilibré ou Performance
- Appuie sur **Équilibré** ou **Silencieux** dans **Graphismes > Mode de performances**
- Dans le jeu, baisse le brouillard volumétrique, l'éclairage et les ombres
- Branche le Mac, coupe le mode économie d'énergie et ferme les apps lourdes comme le navigateur

### 63. Que changent les boutons Silencieux, Équilibré et Performances ?

Les trois premiers ne changent que la limite de FPS et le niveau de qualité dans le fichier de réglages du jeu. La résolution, l'anticrénelage et la génération d'images ne changent pas. **Configuration modeste** coupe aussi les fonctions lourdes comme MetalFX et le ray tracing.

- **Silencieux** : 60 FPS, qualité basse. Bien pour les ventilateurs et la batterie.
- **Équilibré** : 60 FPS, qualité moyenne. Passe à « Silencieux » au lancement sur batterie.
- **Performances** : 120 FPS, qualité haute. Passe à « Silencieux » au lancement sur batterie.
- **Configuration modeste** : 60 FPS, qualité basse. Fonctions lourdes coupées, avec le Wine allégé.

Si les boutons sont gris, le jeu tourne. Quitte-le et appuie à nouveau. Si le jeu n'a jamais été lancé, les graphismes s'appliquent au deuxième lancement. Tes anciens réglages du jeu sont sauvegardés, et **Revenir** juste en dessous les remet. Si tu as changé des choses à part et qu'aucun des quatre ne correspond, aucun bouton n'est allumé et la ligne en dessous dit ce qui diffère.

### 64. Comment voir les FPS ?

Active **Graphismes > Affichage > Metal HUD (affiche les FPS et le temps GPU)** et relance le jeu. Les FPS et le temps GPU s'affichent dans un coin de l'écran. Même sans ça, l'écran principal du lanceur montre les FPS moyens de ta dernière session.

### 65. Les FPS restent bloqués à 48 ou 60

- Vérifie la limite de FPS et la V-Sync dans le jeu. **Silencieux** et **Équilibré** limitent à 60.
- Sur un écran 60 Hz, ne pas dépasser 60 est normal.
- Si DXMT reste à 48 FPS sur un écran 144 Hz, choisis la vraie valeur dans **Graphismes > Affichage > Fréquence de l'écran**.

### 66. Je peux limiter les FPS en DX11 ?

Choisis 30, 40, 60, 90, 120 ou **Selon l'écran** dans **Graphismes > Affichage > Limite d'images DX11**. « Selon l'écran » divise la fréquence de façon régulière : 60 en 120 Hz, 72 en 144 Hz. Ça n'apparaît qu'avec DXMT (et le Wine arm64). Avec D3DMetal, utilise la limite de FPS du jeu.

### 67. Ça saccade beaucoup les premières fois

Le moteur graphique construit son cache de shaders. Ça saccade surtout quand tu vois une zone ou un ennemi pour la première fois, et ça s'améliore après quelques sessions. Le cache survit à la réinstallation du lanceur ou de Wine, mais il peut être refait après un changement de macOS ou de D3DMetal.

### 68. Je peux sauvegarder ou déplacer le cache de shaders ?

Oui, dans **Stockage > Cache de shaders**.

- **Sauvegarder** : garde les 2 dernières copies dans le lanceur. Remets-en une avec **Restaurer la sauvegarde**.
- **Exporter…** / **Importer…** : pour passer sur un autre Mac. Il ne sert que si la génération de GPU et la version de D3DMetal sont les mêmes.
- **Effacer…** : à essayer si l'image est abîmée. Ça saccadera de nouveau quelques fois.

Ça ne marche que jeu fermé. N'importe pas de fichiers de cache venant d'inconnus.

### 69. L'image est délavée (trop claire et grisâtre)

La sortie HDR du jeu est activée. Le lanceur coupe le HDR à chaque lancement, donc quitte le jeu et rouvre-le depuis le lanceur. N'active pas le HDR dans le jeu. Si ça reste délavé, passe le moteur sur D3DMetal.

### 70. Points noirs ou trous dans les arbres, les cheveux ou les piliers

C'est un problème connu de DXMT. Mets **Graphismes > Moteur graphique > Moteur** sur D3DMetal et DirectX sur **Auto**. ([#10](https://github.com/SELCORE/silver-palace-launcher/issues/10))

### 71. Le jeu se fige complètement (blocage GPU)

Tous les blocages GPU vus sur le Mac du développeur sont arrivés avec Metal 4 activé. Il est maintenant désactivé par défaut.

- Désactive **Expérimental > Graphismes > Rendu avec Metal 4**
- Désactive **Mise à l'échelle MetalFX (DLSS)** et choisis TSR ou FSR dans le jeu
- Mets la qualité du brouillard volumétrique et de l'éclairage sur moyen
- Avec D3DMetal 4.0 bêta, essaie la 3.0

Une fois figé, attendre ne sert à rien. Utilise **Forcer à quitter**.

### 72. Les cinématiques se bloquent ou l'image est abîmée

Choisis d'abord **Configuration modeste** dans **Graphismes > Mode de performances**. Un seul bouton coupe Metal 4, MetalFX, le ray tracing et la génération d'images FSR, réduit la mémoire graphique, règle les graphismes du jeu comme **Silencieux** et utilise le Wine allégé. **Revenir aux réglages d'avant « Configuration modeste »** remet tes réglages.

Si ça va mieux, réactive les options une par une pour trouver la cause.

Des lignes bleu vif clignotent à l'écran ? Mets d'abord macOS à jour (**Réglages Système > Général > Mise à jour de logiciels**). Si elles sont toujours là, passe à 3.0 dans **Graphismes > Version de D3DMetal**. Le problème a été signalé sur un Mac M6 avec la 4.0 bêta : la 3.0 l'a réglé, et après une mise à jour de macOS il avait aussi disparu avec la 4.0.

### 73. Le texte est minuscule ou l'image est floue

Active **Graphismes > Affichage > Résolution Retina (plus net mais plus lourd)** et relance le jeu. Ça fait beaucoup plus de pixels et de travail, donc utilise aussi l'upscaler du jeu. Une qualité d'upscaler trop basse rend aussi l'image floue.

### 74. Sur un écran 4K, le jeu s'affiche en 8K

Désactive **Résolution Retina (plus net mais plus lourd)**. Quand l'échelle de macOS est à 1x (4K utilisé directement en 3840x2160), ça se désactive tout seul. ([#8](https://github.com/SELCORE/silver-palace-launcher/issues/8))

### 75. L'encoche du MacBook cache le haut du jeu

Le plein écran utilise aussi l'espace autour de l'encoche. Active **Graphismes > Affichage > Afficher le jeu sous l'encoche** dans les réglages et relance le jeu. Les bandes à côté de l'encoche restent noires pendant que tu joues, et l'écran redevient normal quand le jeu se ferme. L'option n'apparaît que sur les Mac avec une encoche.

### 76. Je peux utiliser le ray tracing ?

Il y a **Expérimental > Graphismes > Ray tracing** en expérimental, mais on ne le conseille pas. Le jeu ne montre l'option que sur les grosses cartes NVIDIA, donc le lanceur lui dit que ton Mac est une RTX 5090. Les FPS chutent beaucoup, et si ça dérange l'anti-triche, ton compte peut être banni. Ça ne marche qu'avec D3DMetal.

### 77. Je peux utiliser la génération d'images ?

Il y a **Expérimental > Graphismes > Génération d'images FSR via MetalFX (expérimental)** en expérimental. Il faut D3DMetal 4 et l'upscaler MetalFX activé. Sur le M5 Pro du développeur, en extérieur, les images affichées sont passées de 79 à environ 97, mais celles vraiment calculées sont tombées à environ 49. C'est plus fluide à l'œil, mais pas plus réactif.

Le jeu utilise alors un fichier du lanceur à la place de celui signé par AMD, donc il y a un risque de ban. Pendant ce temps, la limite de FPS du jeu est verrouillée : règle-la avec **Limite d’images de la génération d’images**.

## Manette, commandes et son

### 78. Quelles manettes marchent ?

La DualSense marche dans le jeu, c'est confirmé. Le jeu voit toutes les manettes comme une manette Xbox. Connecte-la d'abord au Mac en Bluetooth ou en USB, puis lance le jeu. D'autres manettes marchent peut-être, on ne les a pas toutes testées. Dis-nous lesquelles marchent ou non.

### 79. La manette n'est pas reconnue ou les boutons sont mélangés

- Vérifie la connexion dans **Réglages Système > Bluetooth**, déconnecte-la puis reconnecte-la
- Quitte le jeu et relance-le avec la manette connectée
- Vérifie dans **Avancé** > Wine que Silver Wine est en sp17 ou plus
- Active **Jeu > Manette > Compatibilité manette (lecture via SDL)** et relance le jeu
- Quitte les logiciels de remappage et Steam

### 80. J'ai une DualSense, mais je vois les boutons Xbox (Y A X)

Choisis PlayStation dans **Jeu > Manette > Icônes des boutons** pour voir ✕ ○ □ △. Ça change quand le jeu est fermé, et les boutons font toujours la même chose.

### 81. Les indications passent sans arrêt du clavier à la manette

Dans les anciens Silver Wine, de minuscules mouvements du stick provoquaient ça. C'est corrigé dans sp11. Vérifie ta version dans **Avancé** > Wine. Si ça arrive encore avec la dernière, regarde si tu touches la souris ou le trackpad, ou si un stick dérive.

### 82. Le coréen, le japonais ou le chinois est cassé ou invisible dans le chat

Garde **Jeu > Saisie > Corriger la saisie de texte dans le jeu (coréen, japonais, chinois)** activé. Le texte en cours de saisie peut rester invisible jusqu'à ce que tu appuies sur Espace. C'est un problème connu. Pour ne pas perdre le dernier caractère, appuie une fois sur Espace avant Entrée.

Avec le Wine arm64, la saisie du coréen dans le chat ne marche pas encore bien.

### 83. WASD ne marche pas si la méthode de saisie n'est pas l'anglais

Le Silver Wine standard et le Wine arm64 (0.4.4 ou plus) sont faits pour envoyer WASD avec n'importe quelle méthode de saisie. Si ça ne marche pas, vérifie que le lanceur et Wine sont à jour, et passe pour l'instant le Mac en saisie anglaise. Si ça arrive avec la dernière version, dis-nous quelle méthode tu utilises.

### 84. Je veux utiliser Commande comme Ctrl

**Jeu > Saisie > Utiliser la touche Commande gauche comme Ctrl** transforme la touche ⌘ de gauche en Ctrl de Windows dans le jeu. C'est activé par défaut, coupe-le si ça te gêne.

### 85. Le pointeur du Mac reste à l'écran pendant que je joue

Parfois, un pointeur venu d'un menu ne disparaît pas. On travaille encore dessus. Il restait surtout après avoir touché la souris ou le trackpad en jouant à la manette, et partait avec un nouveau petit mouvement de souris. Il peut aussi apparaître à cause du Dock quand il touche le bas de l'écran.

### 86. Les coins actifs se déclenchent en plein écran

C'est corrigé dans Silver Wine sp14. Vérifie ta version dans **Avancé** > Wine. Si ça continue, désactive-les pour l'instant dans **Réglages Système > Bureau et Dock > Coins actifs**. ([#14](https://github.com/SELCORE/silver-palace-launcher/issues/14))

### 87. Le son grésille ou coupe

Les grésillements au lancement et vers 3 minutes sont corrigés dans Silver Wine sp14. Si tu en as encore :

- Regarde si ça arrive seulement quand les FPS chutent. Dans ce cas, baisse les graphismes
- Avec un casque Bluetooth, compare avec les haut-parleurs du Mac ou un câble
- Quitte les autres logiciels audio (périphériques virtuels, enregistreurs)

### 88. Il n'y a aucun son

- Vérifie le volume du Mac et l'appareil dans **Réglages Système > Son > Sortie**
- Si tu as branché ton casque après le lancement du jeu, relance le jeu
- Vérifie le volume général et celui des voix dans le jeu

Si les autres apps ont du son et pas le jeu, signale-le.

### 89. Comment faire une capture d'écran ?

Appuie sur ⌘⇧9 quand le jeu est au premier plan. Seule la fenêtre du jeu est capturée et enregistrée dans **Images > Silver Palace** de ton dossier personnel. La première fois, macOS demande l'autorisation d'enregistrer l'écran. Si tu as refusé, active le lanceur dans **Réglages Système > Confidentialité et sécurité > Enregistrement de l'écran et de l'audio système**, puis rouvre-le. Le ⌘⇧4 de macOS marche aussi.

### 90. Je veux désactiver les raccourcis

Désactiver **Général > Utiliser les raccourcis clavier** coupe à la fois ⌘⇧9 (capture) et ⌃⌥⌘G (forcer à quitter). Pratique s'ils gênent une autre app. Les deux restent disponibles depuis l'icône de la barre des menus.

## Langue

### 91. Comment changer la langue du lanceur ?

Choisis parmi 12 langues dans **Général > Langue du lanceur**. Le lanceur se rouvre pour l'appliquer. Si une traduction sonne mal, dis-le-nous sur Discord ou GitHub.

### 92. Comment changer la langue des textes du jeu ?

Avec **Général > Changer aussi la langue du jeu** activé, les textes du jeu suivent la langue du lanceur. Pour une autre langue, désactive-le et change-la dans les réglages du jeu. S'il reste activé, le prochain lancement remet la langue du lanceur. Les voix ne changent pas.

### 93. Le jeu s'affiche dans la mauvaise langue

Le russe, le français, l'allemand, le thaï, l'espagnol, le portugais et l'indonésien se mélangeaient. C'est corrigé dans la 0.4.7, donc mets à jour et appuie de nouveau sur **Jouer**. Si c'est encore faux, dis-nous la langue choisie et celle affichée. En attendant, désactive **Changer aussi la langue du jeu** et choisis-la dans le jeu.

### 94. Comment changer la langue des voix ?

Dans les réglages du jeu. Le lanceur ne touche pas aux voix. Si tu en choisis une nouvelle, le jeu peut télécharger d'autres fichiers de voix.

## Performances, chaleur et mémoire

### 95. Les ventilateurs sont bruyants et le Mac chauffe

C'est normal quand le jeu utilise tout le GPU, mais tu peux réduire ça de beaucoup. Sur le Mac du développeur, les ventilateurs sont devenus discrets après avoir limité à 60 FPS, coupé la génération d'images et mis le mode d'énergie sur Automatique.

- Appuie sur **Silencieux** dans **Graphismes > Mode de performances**, ou mets la limite de FPS du jeu à 60
- Dans **Réglages Système > Batterie**, passe le mode d'énergie de haute puissance à Automatique
- Garde **Avancé > Lancement du jeu et lanceur officiel > Quitter le lanceur officiel dès que la fenêtre du jeu est ouverte** activé. Sinon, le lanceur officiel occupe un cœur de CPU en permanence

### 96. Je veux jouer plus longtemps sur batterie

Active **Graphismes > Mode de performances > Utiliser « Silencieux » sur batterie**. Un lancement sur batterie passe à 60 FPS et en qualité basse, un lancement branché remet tes réglages. Débrancher en pleine partie ne change rien tout de suite. Baisser la luminosité aide aussi.

### 97. 16 Go de mémoire ou moins, et ça saccade ou plante

- Ferme le navigateur, Discord et les autres apps
- Active **Graphismes > Réduire la mémoire graphique sur les Mac de 16 Go**. Il annonce au jeu une mémoire graphique égale à la moitié de celle du Mac. Il n'apparaît que sur les Mac de 16 Go ou moins et ne marche qu'avec D3DMetal
- Baisse la qualité des textures dans le jeu
- Désactive **Résolution Retina (plus net mais plus lourd)**

Pour tout faire d'un coup, choisis **Configuration modeste** dans **Graphismes > Mode de performances**.

### 98. Plus je joue, plus ça ralentit

- Le Mac ralentit peut-être à cause de la chaleur, surtout un MacBook Air sans ventilateur. Passe sur **Silencieux** et compare.
- Il manque peut-être de mémoire et utilise le disque. Si la pression mémoire est jaune ou rouge dans le Moniteur d'activité, ferme d'autres apps.
- Regarde si relancer le jeu arrange les choses

Les rapports contiennent la mémoire, le CPU et les FPS minute par minute de ta dernière session, donc un rapport envoyé juste après le ralentissement aide beaucoup.

### 99. Qu'est-ce que le Wine allégé change ?

Il retire des parties que le jeu utilise à peine. Tu le choisis dans **Graphismes > Mode de performances > Choisir séparément > Type de Wine**. Le téléchargement fait environ 56 Mo (environ 295 Mo pour le standard) et il économise environ 1 Go de disque. Il n'augmente pas les FPS. En cas de souci, reviens à **Standard** quand tu veux. Ton jeu et ta connexion restent.

### 100. Faut-il utiliser le mode Jeu de macOS ?

Le mode Jeu donne la priorité au jeu sur le CPU et le GPU et réduit la latence de la manette et des AirPods. macOS reconnaît rarement les jeux Wine, donc **Avancé > Lancement du jeu et lanceur officiel > Activer le mode Jeu de macOS pendant le jeu** l'active seulement pendant que tu joues. L'option n'apparaît que si Xcode est installé. Elle n'est pas indispensable.

### 101. Tout le Mac reste lent après avoir quitté le jeu

Si tu as utilisé l'option du mode Jeu, il est peut-être resté activé, et les apps qui ne sont pas au premier plan ralentissent. Depuis la 0.4.8, le lanceur vérifie qu'il est bien revenu à la normale et réessaie chaque minute tant qu'il est ouvert. Mets à jour et laisse le lanceur ouvert un moment. Si tu n'as jamais utilisé cette option, ferme les processus restants avec **Forcer à quitter**.

### 102. Je veux libérer de l'espace disque

Dans **Stockage > Nettoyage**, tu peux choisir de supprimer les journaux, les fichiers temporaires et les anciens Wine. Le jeu et les réglages ne sont pas supprimés. Quitte d'abord le jeu et le lanceur officiel.

Pour éviter que les journaux s'accumulent, choisis leur durée et leur taille maximale dans **Stockage > Suppression auto des journaux et rapports de problème**. C'est désactivé par défaut.

## Wine et réglages avancés

### 103. Que fait « Réparer automatiquement » ? Ça supprime mon jeu ?

Non, ton jeu n'est pas supprimé. **Dépannage > Réparer automatiquement** ferme les processus Wine restants, réinstalle Wine s'il est cassé et remet les réglages Windows et les fichiers graphiques. Impossible pendant que le jeu tourne ou se télécharge. En cas de souci, c'est le bouton à essayer en premier sans crainte.

### 104. C'est quoi « Vérifier seulement » ?

**Dépannage > Vérifier seulement** regarde Wine, l'environnement Windows, Rosetta, macOS, la mémoire, le moteur graphique, l'emplacement du jeu, l'espace libre et Internet. Il ne fait que regarder et ne change rien. Ce qui peut être corrigé reçoit un bouton à côté.

### 105. Comment réinstaller Wine ?

Quitte le jeu et le lanceur officiel, puis appuie sur **Avancé** > Wine > **Réinstaller Silver Wine**. Ton jeu, ta connexion et le cache de shaders restent. **Réparer automatiquement** est plus rapide, essaie-le d'abord.

### 106. Je peux utiliser un autre Wine ou CrossOver ?

Il n'y a pas de réglage pour ça. Le lanceur n'utilise que Silver Wine, fait pour Silver Palace. Il contient des corrections pour les commandes, le son, les disques externes et l'anti-triche. Avec un autre Wine, les problèmes de cette page pourraient revenir.

### 107. C'est quoi le Wine arm64 ? Il est plus rapide ?

**Expérimental > Wine > Wine arm64 (sans Rosetta)** est une version de test qui fait tourner Wine et les graphismes sans Rosetta. Pour l'instant, on conseille le Wine standard.

- Il faut macOS 27 ou plus.
- Il n'utilise pas D3DMetal pour dessiner. MetalFX ne marche que si tu choisis DX11.
- Au premier lancement, la préparation des shaders peut être très longue, avec de grosses saccades.
- Il y a un risque de ban, car on ne sait pas comment l'anti-triche le voit.

Désactive-le pour revenir au Wine standard.

### 108. C'est quoi la gestion de tpshell ? J'en ai besoin ?

Elle fournit des remplaçants pour deux fonctions Windows que cherche la protection du jeu (**Expérimental > Anti-triche**). Si le jeu démarre bien, n'y touche pas. Si l'anti-triche prend ça pour une modification, ton compte peut être banni. Elle est désactivée sur les nouvelles installations, mais peut être activée si tu utilises le lanceur depuis longtemps.

### 109. Je veux définir des variables d'environnement

Mets `NAME=value` dans **Avancé > Variables d'environnement**, séparées par des espaces, et appuie sur Retour (exemple : `MTL_HUD_ENABLED=1`). Wine, le lanceur officiel et le jeu les reçoivent dès le prochain lancement. **Ajouter une valeur suggérée** contient des valeurs prêtes à l'emploi.

Les noms dont Wine a besoin pour démarrer, comme DYLD_*, WINEPREFIX et PATH, sont interdits. Si le jeu ne démarre plus, vide d'abord ce champ. Ne mets pas de valeurs trouvées sur Internet sans les comprendre.

### 110. Comment désinstaller le lanceur ?

Mettre seulement l'app à la corbeille laisse le jeu et Wine sur le disque. Utilise **Avancé > Désinstaller le lanceur…**.

- **Supprimer en gardant le jeu** : si tu réinstalles, tu reprends où tu en étais. Les comptes enregistrés, les réglages du lanceur et les sauvegardes de shaders sont supprimés.
- **Tout supprimer, jeu compris** : supprime tout le dossier de données. C'est irréversible.

Les captures restent dans le dossier Images. Ta progression est sur les serveurs du jeu.

## Utiliser le lanceur

### 111. J'ai fermé la fenêtre, mais le lanceur tourne encore

Il est dans la barre des menus. Tu peux y voir l'état et ton temps de jeu, lancer le jeu, faire une capture, forcer à quitter et signaler un problème. Pour le quitter vraiment, clique sur l'icône et choisis **Quitter le lanceur**. Si tu veux qu'il se ferme avec la fenêtre, désactive **Général > Afficher l'icône dans la barre des menus**.

### 112. La fenêtre du lanceur disparaît quand le jeu démarre

Elle se range dans le Dock pour laisser la place au jeu et revient quand tu quittes. Tu peux choisir **Quitter le lanceur** ou **Ne rien faire** dans **Général > Quand le jeu se ferme**. Avec la dernière option, la fenêtre reste aussi au démarrage du jeu.

### 113. Comment sont mesurés le temps de jeu et les FPS moyens ?

Le temps de jeu est celui passé avec ce lanceur. Il est enregistré seulement sur ce Mac, sans compter Windows ou d'autres Mac. Les FPS moyens ne comptent que quand la fenêtre du jeu est au premier plan, hors écran-titre et connexion. Pour voir les FPS en direct, active **Graphismes > Affichage > Metal HUD (affiche les FPS et le temps GPU)**.

### 114. Le fond peut être une vidéo ?

Active **Général > Utiliser la vidéo du site officiel en arrière-plan**. La vidéo est téléchargée une fois depuis le site officiel, gardée sur ce Mac et mise en pause pendant que tu joues. Désactive-le pour revenir à l'image du lanceur officiel.

## Signaler et demander de l'aide

### 115. Comment signaler un problème ?

- Appuie sur **Dépannage > Signaler un problème…** juste après le problème.
- Choisis le type de problème et écris ce qui s'est passé, dans la langue de ton choix.
- Appuie sur **Ouvrir un ticket sur GitHub** pour ouvrir une page déjà remplie. Relis-la et envoie-la.
- Si le rapport est trop long, un fichier apparaît dans le Finder. Glisse-le dans la case du rapport du lanceur, tout en bas de la page.

Ne dis pas juste « ça marche pas ». Dire quand, où et ce que tu as fait, comme « ça marchait hier, et depuis la mise à jour ça bloque sur l'avertissement », fait gagner beaucoup de temps.

### 116. Je n'ai pas de compte GitHub

Demande sur [Discord](https://discord.gg/y9mxJv2ctT). Indique ton modèle de Mac, ta version de macOS, celle du lanceur, le texte exact à l'écran et ce que tu as déjà essayé. Tu peux aussi copier le rapport avec **Copier** dans la fenêtre de signalement. Relis-le avant de le publier.

### 117. Le rapport contient-il des infos personnelles ?

Les e-mails, ton nom d'utilisateur, le chemin de ton dossier personnel et les jetons de lancement sont masqués, et les comptes enregistrés n'y sont jamais. Il contient le modèle de Mac, macOS, les réglages, les journaux récents et les données de performances. Les issues GitHub sont publiques, donc relis avant d'envoyer et n'écris jamais de mot de passe ni d'infos de compte. Rien n'est envoyé tant que tu ne valides pas.

### 118. Quand utiliser le journal de diagnostic ?

Seulement si le jeu ne démarre pas sans raison visible, ou si on te le demande. Active **Dépannage > Journal de diagnostic (ralentit le jeu)**, lance le jeu une fois pour reproduire le problème, puis envoie un rapport. Il ralentit le jeu et gonfle les journaux, donc désactive-le ensuite.

### 119. Où sont les journaux ?

Ouvre **Journal** sur l'écran principal pour les lignes récentes, et **Dossier des journaux** à l'intérieur pour voir les fichiers. Ne publie pas les journaux bruts. **Signaler un problème…** masque les infos personnelles, c'est plus sûr.

### 120. C'est payant ? Comment aider ?

C'est gratuit. Si quelqu'un le vend, c'est une arnaque. Le plus utile est de dire comment ça marche chez toi avec **Ça marche : partager les résultats de mon Mac**, d'envoyer des rapports détaillés ou de corriger les traductions. Tout est expliqué dans [CONTRIBUTING](../CONTRIBUTING.md).

### 121. J'y connais rien, réparez-le pour moi

Franchement, dans ce cas joue sur un PC Windows. C'est un lanceur Mac non officiel, sans support officiel, qui fait tourner un jeu Windows avec Wine, donc des problèmes arrivent forcément. Pour les régler, il faut nous dire ce qui s'est passé et envoyer **Dépannage > Signaler un problème…**. Si même ça, c'est trop, Windows est bien plus simple et c'est le bon choix.

## Toujours pas réglé ?

- Envoie un rapport avec **Dépannage > Signaler un problème…** (dans la langue de ton choix).
- Demande sur la [communauté Discord](https://discord.gg/y9mxJv2ctT).
- Problèmes connus et autres rapports : [GitHub Issues](https://github.com/SELCORE/silver-palace-launcher/issues).
