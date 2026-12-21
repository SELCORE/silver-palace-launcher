# Silver Palace Launcher pour Mac : FAQ

[English](FAQ.en.md) · [한국어](FAQ.ko.md) · [日本語](FAQ.ja.md) · [简体中文](FAQ.zh-Hans.md) · [繁體中文](FAQ.zh-Hant.md) · [ไทย](FAQ.th.md) · **Français** · [Deutsch](FAQ.de.md) · [Español](FAQ.es.md) · [Русский](FAQ.ru.md) · [Português (Brasil)](FAQ.pt-BR.md) · [Bahasa Indonesia](FAQ.id.md)

Les problèmes courants, quoi faire, et quel réglage utiliser. Les réglages ont cinq onglets : **Général**, **Graphismes** et **Jeu** pour tous les jours, **Avancé** et **Expérimental** pour le dépannage. Si rien ici n'aide, envoie un rapport depuis le launcher ou demande sur [Discord](https://discord.gg/y9mxJv2ctT).

## Installation et téléchargement

### 1. macOS refuse d'ouvrir l'app la première fois

Ouvre-la depuis Applications. L'app n'est pas notarisée, donc macOS bloque le premier lancement : va dans **Réglages Système > Confidentialité et sécurité** et clique une fois sur **Ouvrir quand même**.

### 2. Le téléchargement bloque sur « Vérification de l'installateur officiel »

Sur certains réseaux le serveur officiel ne répond pas. Le launcher attend 45 secondes max par essai puis récupère l'installateur directement sur le CDN officiel, donc mets d'abord le launcher à jour. Toujours bloqué ? Télécharge toi-même l'installateur PC sur le site officiel et choisis-le avec **Jeu > Installer depuis le programme d'installation…**.

### 3. Première installation : que se passe-t-il quand le launcher officiel s'ouvre ?

Sur une nouvelle installation, le launcher appuie pour toi sur le bouton de téléchargement du launcher officiel. Si ça n'arrive pas (par exemple une autre fenêtre s'ouvre avant), la fenêtre du launcher officiel reste ouverte et tu peux appuyer toi-même. La progression s'affiche sur l'écran principal dans les deux cas.

### 4. Il affiche « Téléchargement bloqué » alors que le launcher officiel dit « Installation » (par ex. arrêté à 44,1 Go)

Le téléchargement est fini et le launcher officiel décompresse. Le dossier ne grossit plus pendant cette étape, donc les anciennes versions croyaient que c'était bloqué. Maintenant ça affiche « Décompression des fichiers du jeu ». N'appuie pas sur **Reprendre**, attends, et garde assez d'espace disque pour la décompression.

### 5. En installant sur un disque externe, l'installateur affiche `Storage available: -1B`

Corrigé dans Silver Wine sp12. Vérifie la version dans **Avancé** > Wine. Garde le dossier d'installation par défaut `C:\Program Files\SilverPalaceLauncherGlobal` : il se trouve sur le disque qui contient les données du launcher, donc il finit de toute façon sur le disque externe.

### 6. Je veux mettre le jeu sur un autre disque

Utilise **Jeu > Déplacer vers un autre disque…**. Ça déplace les données du launcher (Wine, l'environnement Windows et le jeu) et vérifie d'abord l'espace libre. Si ce disque est débranché, le launcher te dit lequel rebrancher.

### 7. Le jeu est installé, mais le launcher veut le retélécharger (environ 123 Go)

Le launcher a perdu la trace du jeu. Il recherche toutes les 30 secondes tant qu'il est ouvert ; pour chercher tout de suite, appuie sur **Avancé > Trouver et vérifier le jeu > Rechercher à nouveau**. S'il ne le trouve toujours pas, utilise **Avancé > Trouver et vérifier le jeu > Choisir les exécutables manuellement**, ou **Jeu > Importer un dossier du jeu…** si le dossier du jeu est ailleurs. Envoie un rapport avant de retélécharger 123 Go. ([#11](https://github.com/SELCORE/silver-palace-launcher/issues/11))

### 8. Comment vérifier ou réparer les fichiers du jeu ?

Le launcher ne touche jamais aux fichiers du jeu. Télécharger, patcher et réparer, c'est le travail du launcher officiel ; pour le voir, appuie sur **Afficher le lanceur** sur l'écran principal.

### 9. Le launcher peut-il pré-télécharger la prochaine mise à jour ?

Pas encore. Le launcher officiel de Silver Palace n'a jamais proposé de pré-téléchargement jusqu'ici. Quand ce sera le cas, le launcher s'y branchera. Les patchs eux-mêmes se téléchargent tout seuls, voir **Avancé > Lancement du jeu et lanceur officiel > Rechercher les correctifs du jeu automatiquement**.

## Lancer et quitter

### 10. Appuyer sur Jouer ne fait rien, et Show Launcher affiche « no Qt platform plugin could be initialized »

Le launcher officiel a perdu un fichier (d3d9.dll) après un changement de moteur. Il est remis tout seul quand tu appuies sur Jouer maintenant. Si ça arrive encore, appuie sur **Avancé > Dépannage > Réparer le lanceur**. Ça arrête les processus Wine restants et remet en état Wine, l'environnement Windows et les fichiers graphiques ; les fichiers du jeu ne sont pas touchés.

### 11. La fenêtre du jeu n'apparaît jamais et la mémoire ne fait que grimper

Ça arrive sur macOS 26.2 et plus ancien (15 aussi). Passer à macOS 27 a réglé le problème pour tous ceux qui ont essayé. La surveillance mémoire du launcher (toujours active) arrête le jeu avant qu'il ne mange toute la mémoire.

### 12. Le jeu est figé, ou Wine tourne encore après avoir quitté

Appuie sur le bouton rouge **Forcer à quitter** de l'écran principal, ou ⌃⌥⌘G n'importe où (**Forcer le jeu à quitter**). Ça arrête le jeu, le launcher officiel caché et tous les processus Wine restants de ce launcher, même quand Wine lui-même est bloqué. Les autres apps (CrossOver, Whisky, …) ne sont pas touchées. Pour le faire automatiquement, active **Avancé > Dépannage > Fermer automatiquement un jeu figé** : si le jeu est au premier plan et ne répond plus pendant 30 s, il attend encore une minute puis le ferme.

### 13. Le jeu peut-il démarrer dès que j'ouvre le launcher ?

Oui, active **Général > Lancer le jeu à l'ouverture du lanceur**. Pour démarrer plus vite, laisse **Avancé > Lancement du jeu et lanceur officiel > Préouvrir le lanceur officiel à l’ouverture de ce lanceur** activé : le launcher officiel démarre caché, vérifie les mises à jour puis se repose sans utiliser le CPU. Impossible de sauter le launcher officiel : le jeu n'accepte qu'un démarrage venant de lui.

### 14. Jouer échoue de temps en temps

**Avancé > Lancement du jeu et lanceur officiel > Réessayer si le lancement échoue** réappuie jusqu'à trois fois (après 5, 10 et 20 s).

### 15. L'écran du jeu est noir ou semble figé

Clique sur la fenêtre du jeu pour la mettre au premier plan. Quand d'autres fenêtres la couvrent, le jeu arrête de dessiner.

### 16. Ouvrir le User Center affiche une « fatal error » et le jeu se ferme

Les pages web du jeu utilisent un navigateur intégré qui ne peut pas utiliser le GPU sous Wine. Le launcher met `r.CEFGPUAcceleration=0` dans Engine.ini avant chaque lancement, donc mets juste à jour. ([#12](https://github.com/SELCORE/silver-palace-launcher/issues/12))

### 17. Mode Jeu de macOS

**Avancé > Lancement du jeu et lanceur officiel > Activer le mode Jeu de macOS pendant le jeu** force le Mode Jeu pendant que tu joues et le remet après. Il faut Xcode installé (ça utilise gamepolicyctl d'Xcode).

## Connexion et comptes

### 18. La connexion se termine par « Authentication failed »

La connexion s'ouvre dans ton navigateur par défaut. Avec Safari par défaut, ça a échoué chez certains ; mettre Chrome ou un autre navigateur par défaut a réglé le problème.

### 19. La fenêtre de connexion dans le jeu est noire

C'est DX11. Mets **Graphismes > Moteur graphique** > DirectX sur **Auto** ou DX12.

### 20. La connexion échoue avec l'erreur -21001, ou la page de connexion charge sans fin

Le jeu n'arrive pas à joindre ses serveurs de config ou de connexion. Les joueurs Windows ont ça aussi, donc c'est le réseau, pas Wine. Vérifie que `login.elementagames.com` s'ouvre dans ton navigateur, puis essaie un autre réseau (un partage de connexion du téléphone a marché pour un joueur) ou un VPN vers Singapour ou le Japon. Si tu utilises un proxy, mets-le dans **Avancé > Variables d'environnement > Proxy** sous la forme `hôte:port` ou `socks5://hôte:port`. Il est transmis au launcher officiel, au jeu et à sa page de connexion, mais on n'a pas encore confirmé lesquels l'utilisent vraiment. Laisse vide pour le désactiver.

### 21. Je joue sur plusieurs comptes. Je peux changer vite ?

Il y a une option expérimentale : active **Expérimental > Comptes > Changement de compte**. Connecte-toi dans le jeu, quitte-le, puis appuie sur **Enregistrer la connexion actuelle**. Plus tard, choisis un compte et appuie sur **Utiliser**. L'état avant le changement est gardé comme « précédent ». **Lis l'avertissement :** ça copie les fichiers de connexion et les valeurs de registre du jeu, et si l'éditeur considère ça comme du partage de compte, ton compte pourrait être banni. Les comptes enregistrés restent sur ce Mac uniquement (jamais dans les rapports ou les exports). Tu ne peux changer qu'entre comptes enregistrés avec le même type de Wine. Si le jeu te demande de te reconnecter après un changement, connecte-toi et enregistre de nouveau ce compte.

## Image et graphismes

### 22. Quel moteur utiliser ?

**Graphismes > Moteur graphique > Moteur** : D3DMetal (par défaut) gère DX11 et DX12 et a MetalFX. DXMT ne gère que DX11 et a quelques bugs connus. Si D3DMetal 4.0 bêta fige ou ne démarre pas, passe en 3.0 dans la même section.

### 23. L'image est délavée, trop claire et grise

C'est la sortie HDR du jeu. Le launcher coupe le HDR avant chaque lancement, donc quitte et relance depuis le launcher. Toujours délavé ? Utilise D3DMetal.

### 24. Points noirs ou trous sur les arbres, les cheveux, les piliers

Problème connu de DXMT. Mets le moteur sur D3DMetal. ([#10](https://github.com/SELCORE/silver-palace-launcher/issues/10))

### 25. Sur un écran 4K, le jeu s'affiche en 8K

Désactive **Graphismes > Affichage > Résolution Retina (plus net mais plus lourd)**. Il se désactive tout seul quand la mise à l'échelle de macOS est à 1x.

### 26. Le jeu se fige pour de bon (GPU hang), parfois avec une alerte « Désactiver Metal 4 »

Tous les gels GPU vus jusqu'ici sont arrivés avec Metal 4. C'est désactivé par défaut maintenant ; si tu l'as activé, désactive **Expérimental > Graphismes > Rendu avec Metal 4** ou appuie sur **Désactiver Metal 4** dans l'alerte. Si ça fige encore dans les scènes lourdes, désactive **Graphismes > Moteur graphique > Mise à l'échelle MetalFX (DLSS)** et baisse le brouillard volumétrique et l'éclairage dans le jeu.

### 27. Gels dans les cinématiques, graphismes cassés, ou Mac modeste

Essaie d'abord **Avancé > Dépannage > Mode basse config**. Un seul interrupteur coupe Metal 4, MetalFX, le ray tracing et la génération d'images FSR, réduit la mémoire graphique, met les graphismes du jeu sur **Silencieux** et choisit le Wine allégé s'il est prêt. Le désactiver remet exactement ce que tu avais.

### 28. Je peux limiter les FPS en DX11 ?

Oui, **Graphismes > Affichage > Limite d'images DX11** (30/40/60/90/120 ou Auto). Ça marche seulement avec DXMT (et sur le Wine arm64). Auto divise ta fréquence d'écran proprement : 120 Hz → 60, 144 Hz → 72. C'est séparé de la limite du jeu.

### 29. Comment voir les FPS ?

Active **Graphismes > Affichage > Metal HUD (affiche les FPS et le temps GPU)**.

### 30. Les premières sessions saccadent beaucoup

Le moteur graphique construit son cache de shaders. Ça part après quelques sessions et ça survit aux réinstallations du launcher et de Wine. Dans **Avancé > Cache de shaders** tu peux faire un **Sauvegarder** (deux gardés) et **Restaurer la sauvegarde** si une mise à jour de macOS ou de D3DMetal l'a effacé. **Exporter…** / **Importer…** le déplacent vers un autre Mac ; il n'est utilisé que si la génération de GPU et la version de D3DMetal correspondent, le nom du fichier indique la version du jeu et la puce.

### 31. Du ray tracing dans le jeu ?

Expérimental : **Expérimental > Graphismes > Ray tracing**. Le jeu n'affiche l'option que sur les cartes NVIDIA haut de gamme, donc le launcher dit au jeu que ce Mac est une NVIDIA RTX 5090. C'est très lourd et l'anti-triche (ACE) pourrait ne pas aimer, donc risque de ban. D3DMetal uniquement.

### 32. Génération d'images FSR avec MetalFX ?

Expérimental : **Expérimental > Graphismes > Génération d'images FSR via MetalFX (expérimental)**. MetalFX d'Apple crée les images en plus. Il faut l'upscaler MetalFX activé. Le jeu utilise le fichier du launcher au lieu de celui signé par AMD, donc ACE pourrait le signaler : risque de ban.

## Manettes, saisie et son

### 33. La manette n'est pas détectée, ou les boutons font n'importe quoi

Vérifie dans **Avancé** > Wine que Silver Wine est en sp11 ou plus récent et rebranche la manette. Toujours pas ? Active **Jeu > Manette > Compatibilité manette (lecture via SDL)**, ça lit la manette uniquement via SDL. Appliqué au prochain lancement.

### 34. J'ai une DualSense mais je vois les boutons Xbox (Y A X)

Choisis PlayStation dans **Jeu > Manette > Icônes des boutons**. Appliqué quand le jeu est fermé.

### 35. Le coréen / japonais / chinois s'affiche mal dans le chat

Laisse **Jeu > Saisie > Corriger la saisie de texte dans le jeu (coréen, japonais, chinois)** activé. Si la dernière lettre coréenne n'apparaît qu'après Espace, appuie une fois sur Espace avant Entrée.

### 36. Je veux que Commande fasse Ctrl

Active **Jeu > Saisie > Utiliser la touche Commande gauche comme Ctrl**.

### 37. Les coins actifs se déclenchent en plein écran / le son craque ou saccade

Les deux sont corrigés dans Silver Wine sp14 (launcher 0.4.2) : les coins actifs ne se déclenchent plus en plein écran ([#14](https://github.com/SELCORE/silver-palace-launcher/issues/14)) et les craquements quand le jeu lance son assistant web ont disparu. Mets à jour, le nouveau Wine est installé tout seul.

## Performances, Wine et réglages avancés

### 38. Moins de 16 Go de mémoire, et le jeu saccade ou se ferme

Le jeu demande 16 Go ou plus. Ferme les autres apps, puis essaie **Avancé** > Wine > **Type** > **Configuration modeste**, garde **Avancé > Graphismes > Réduire la mémoire graphique sur les Mac de 16 Go** activé, ou active simplement **Avancé > Dépannage > Mode basse config**.

### 39. Les ventilateurs sont bruyants

Choisis **Graphismes > Graphismes du jeu > Silencieux** (60 FPS, qualité plus basse) et active **Utiliser « Silencieux » sur batterie**. Garde aussi **Avancé > Lancement du jeu et lanceur officiel > Quitter le lanceur officiel dès que la fenêtre du jeu est ouverte** activé, sinon le launcher officiel occupe un cœur CPU en continu.

### 40. C'est quoi le Wine arm64 ?

**Expérimental > Wine > Wine arm64 (sans Rosetta)** fait tourner Wine et les graphismes sans Rosetta. Il faut macOS 27 ou plus récent. C'est expérimental : vérifié seulement jusqu'à la fenêtre du jeu, il dessine avec un autre traducteur au lieu de D3DMetal (MetalFX seulement si vous choisissez DirectX 11), et on ne sait pas encore comment l'anti-triche le voit. Le désactiver remet le Wine normal.

### 41. Variables d'environnement perso

**Avancé > Variables d'environnement** : tape `NOM=valeur` séparés par des espaces et appuie sur Retour. Wine, le launcher officiel et le jeu les reçoivent tous, dès le prochain lancement. **Ajouter une valeur suggérée** propose des valeurs toutes prêtes (Metal HUD, limite DX11 60/30 fps). Les noms dont Wine a besoin pour démarrer (DYLD_*, WINEPREFIX, PATH, …) sont bloqués. Si le jeu ne démarre plus, vide le champ.

### 42. Réinstaller Wine ou l'arrêter

**Avancé** > Wine > **Réinstaller Silver Wine** le retélécharge. **Outils** > **Quitter tous les Wine** arrête tous les processus Wine de ce launcher, **Dossier des journaux** ouvre les logs.

### 43. Wine laisse des processus après avoir quitté

Appuie sur **Forcer à quitter** (ou **Quitter tous les Wine**). Si ça arrive souvent, envoie un rapport.

## À propos de ce launcher

### 44. Je n'y comprends rien, réparez-le pour moi

Franchement, dans ce cas jouez sur un PC Windows. C'est un launcher Mac non officiel, sans support officiel, qui fait tourner un jeu Windows avec Wine, donc des trucs vont casser de temps en temps. Pour corriger quoi que ce soit, il faut nous dire ce qui s'est passé et envoyer **Avancé > Dépannage > Signaler un problème…**. Si c'est trop pénible, Windows est bien plus simple et c'est le bon choix.

## Toujours pas réglé ?

- Active **Avancé > Dépannage > Journal de diagnostic (ralentit le jeu)**, reproduis le problème une fois, puis envoie **Avancé > Dépannage > Signaler un problème…** (n'importe quelle langue), puis désactive le journal.
- Demande sur la [communauté Discord](https://discord.gg/y9mxJv2ctT).
- Problèmes connus et autres rapports : [GitHub Issues](https://github.com/SELCORE/silver-palace-launcher/issues).
