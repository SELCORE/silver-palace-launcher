# Lanceur Silver Palace pour Mac (non officiel, expérimental)

[English](../README.md) · [한국어](README.ko.md) · [日本語](README.ja.md) · [简体中文](README.zh-Hans.md) · [繁體中文](README.zh-Hant.md) · [ไทย](README.th.md) · **Français** · [Deutsch](README.de.md) · [Español](README.es.md) · [Русский](README.ru.md) · [Português (Brasil)](README.pt-BR.md) · [Bahasa Indonesia](README.id.md)

👉 **[Commencez ici](START.fr.md)** · [Installer en 4 étapes](START.fr.md) · [Le jeu ne se lance pas ?](START.fr.md#le-jeu-ne-se-lance-pas-) · [FAQ](FAQ.fr.md)

Questions et problèmes : rejoignez la [communauté Discord](https://discord.gg/y9mxJv2ctT).

Un lanceur qui fait tourner la version PC de Silver Palace sur les Mac à puce Apple, avec Wine et D3DMetal (Apple GPTK).
Projet non officiel, sans lien avec Elementa Games, Apple ou CodeWeavers. Les risques pour votre compte de jeu sont à votre charge.

## Configuration requise

| | |
|---|---|
| Puce | Puce Apple (M1 ou plus récent). Les Mac Intel ne sont pas pris en charge |
| macOS | 27 recommandé. Le jeu s’ouvre sur 26.6 ou ultérieur. Sous macOS 26.2, la fenêtre du jeu n’apparaît jamais et sa mémoire ne cesse d’augmenter ([#6](https://github.com/SELCORE/silver-palace-launcher/issues/6)) ; le même Mac lance le jeu après la mise à jour vers macOS 27. Les versions 26.3 à 26.5 n’ont pas été testées. Le lanceur lui-même s’ouvre à partir de 14 Sonoma et, sous 27, propose une fois la mise à jour avant de jouer |
| Rosetta 2 | Nécessaire. Dans le Terminal : `softwareupdate --install-rosetta --agree-to-license` |
| Espace disque | 115 Go pour le jeu (configuration PC officielle, environ 124 Go selon le calcul de macOS) et environ 1 Go pour Wine. Le lanceur vérifie l'espace libre avant de télécharger le jeu |
| Apple GPTK | Le lanceur télécharge et installe D3DMetal pour vous (voir [D3DMetal](#d3dmetal-apple-gptk) plus bas) |

### Configuration Mac attendue (estimations)

Ce sont des estimations, pas des limites testées. Elles suivent les rapports du tableau [Compatibilité Mac](#compatibilité-mac-rapports-reçus-jusquici) ci-dessous, qui recevra des chiffres en exploration et en combat au fil des rapports. Le jeu est un jeu PC Windows qui tourne via Wine et Rosetta 2 : un Mac doit donc avoir plus de marge que la configuration Windows officielle (minimum GTX 1060 et 12 Go de RAM, recommandé RTX 3060 et 16 Go).

| | Minimum (estimation) | Recommandé (estimation) | Testé |
|---|---|---|---|
| Puce | M1 Pro, M2 Pro, M3 ou M4 | M3 Max, M4 Pro, M5 Pro ou plus récent | M5 Pro (GPU 16 cœurs) |
| Mémoire | 16 Go (difficilement jouable avec 8 Go, environ 1 à 10 FPS sur un M2 selon un retour) | 24 Go ou plus | |
| macOS | 26.6 | 27 ou plus récent | 27 |
| Espace libre | 115 Go pour le jeu + environ 1 Go pour Wine | Idem, avec de la marge pour les patchs | |
| Silver Wine | Allégé (environ 56 Mo à télécharger, environ 1 Go de moins sur le disque ; pas plus rapide) | Standard | Les deux |
| Réglages | Qualité basse, upscaler activé, limite à 30 FPS | Qualité élevée, DLSS (MetalFX), 60 FPS | Écran titre en 3600x2338, qualité élevée : 60 FPS à 60 Hz (GPU environ 12 ms par image) ; 107-120 FPS à 120 Hz avec DLSS (MetalFX). Le jeu utilisait environ 2,2-2,8 Go de mémoire et 1,5-2,5 cœurs CPU à 60 FPS |

### Compatibilité Mac (rapports reçus jusqu'ici)

Ce que des joueurs et le développeur ont vu sur leur propre Mac. Une ligne par rapport ; un Mac absent du tableau peut tout de même fonctionner.

| Mac | Puce | Mémoire | macOS | Graphismes | Résultat | Détails | Source |
|---|---|---|---|---|---|---|---|
| MacBook Pro (Mac17,9) | M5 Pro, 16-core GPU | 24 GB | 27.0.1 | DXMT | ✅ Jouable | Parties du 14/12 mesurées avec Metal HUD (scènes non notées, images plafonnées à 60) : 50-58 FPS en moyenne ; dans les parties les plus longues, la pire seconde était à 10-36 FPS. La mémoire du processus selon Metal HUD a culminé à environ 16 Go | développeur |
| Mac17,2 | M5 | 16 GB | 27.2.1 | D3DMetal 4.0 beta 4 | ✅ Jouable | Le même Mac que la ligne 26.2, après la mise à jour de macOS. Les pages web du jeu (User Center) fermaient le jeu en DX11 jusqu'à la v0.3.32 | [#6](https://github.com/SELCORE/silver-palace-launcher/issues/6), [#12](https://github.com/SELCORE/silver-palace-launcher/issues/12) |
| Mac mini | M6 (as reported) | 16 GB | 27.2 | D3DMetal 4.0 beta 4 | ✅ Jouable | Écran 4K à l'échelle 1x : 3840x2160 avec MetalFX depuis la v0.3.21 | [#8](https://github.com/SELCORE/silver-palace-launcher/issues/8) |
| Mac16,9 | M4 Max | 64 GB | 27.2.1, 26.6.2 | DXMT, D3DMetal 3.0 | ⚠️ Jouable, avec un problème | La fenêtre du jeu s'ouvre sur les deux. La connexion n'a marché qu'après avoir remplacé Safari par Chrome comme navigateur par défaut | [#7](https://github.com/SELCORE/silver-palace-launcher/issues/7) |
| MacBook Pro | M5 Max, 32-core GPU | — | 27.2.1 | D3DMetal 3.0 | ⚠️ Jouable, avec un problème | 4K Très élevé avec DLSS Qualité : blocage du GPU dans une scène de dialogue après environ 15 minutes. Aucun souci avec MetalFX désactivé et brouillard et éclairage volumétriques sur Moyen | Reddit |
| — | M4 Pro | — | 27.2.1 | D3DMetal, DX11 | ⚠️ Jouable, avec un problème | La page de connexion du jeu restait noire en DX11. Aucun souci avec DirectX sur Auto ou DX12 | Discord |
| Mac17,3 | M5 | 16 GB | 26.6.2 | DXMT | ✅ Jouable | La personne a joué et dit que ça tournait bien | [#11](https://github.com/SELCORE/silver-palace-launcher/issues/11) |
| MacBook Pro 16" (MacBookPro18,1) | M1 Pro, 16-core GPU | 16 GB | 26.6.2 | D3DMetal 3.0, MetalFX | ✅ Jouable | Réglages équilibrés, upscaling activé, 1728x1117, limite 60 FPS : environ 30 FPS en exploration dans les premières zones (selon la personne). Relevé du lanceur : 51 FPS en moyenne les 5 premières minutes, 41 FPS ensuite (GPU environ 23 ms par image), mémoire du jeu jusqu'à 12 Go | [#15](https://github.com/SELCORE/silver-palace-launcher/issues/15) |
| Mac17,2 | M5 | 16 GB | 26.2 | DXMT, D3DMetal | ❌ Pas de fenêtre de jeu | La mémoire augmente d'environ 125 Mo par seconde et la fenêtre ne s'ouvre jamais, avec les deux moteurs | [#5](https://github.com/SELCORE/silver-palace-launcher/issues/5), [#6](https://github.com/SELCORE/silver-palace-launcher/issues/6) |
| Mac16,6 | M4 Max | 36 GB | 15.5 | D3DMetal 3.0 | ❌ Pas de fenêtre de jeu | La mémoire augmente d'environ 100 Mo par seconde jusqu'à 27 Go et la fenêtre ne s'ouvre jamais | [#9](https://github.com/SELCORE/silver-palace-launcher/issues/9) |

Pas encore de rapport : macOS 26.3 à 26.5, puces M1 et M2 de base avec 16 Go, et FPS et mémoire en exploration et en combat. **Ajoutez votre Mac :** activez **Réglages > Graphismes > Metal HUD**, jouez un moment avec le jeu au premier plan, puis choisissez **Signaler un problème > Ça marche : partager les résultats de mon Mac**. Le rapport contient votre Mac, macOS et vos réglages, ainsi que la mémoire, le CPU et les FPS de chaque minute de la dernière partie (les 5 premières minutes après l'ouverture de la fenêtre, en général l'écran titre et la connexion, sont comptées à part). Sans Metal HUD, le rapport n'a que la mémoire et le CPU.

## Installation

1. Téléchargez `SilverPalaceLauncher.dmg` depuis les [Releases](https://github.com/SELCORE/silver-palace-launcher/releases/latest).
2. Ouvrez l'image disque et faites glisser **Silver Palace Launcher** dans le dossier **Applications**.
3. Ouvrez-le depuis Applications. L'app n'est pas notarisée, donc macOS bloque la première ouverture : allez dans **Réglages Système > Confidentialité et sécurité** et cliquez une fois sur **Ouvrir quand même**.

## Premiers pas

Le lanceur s’ouvre dans la langue de votre Mac. Vous pouvez choisir une autre des 12 langues du jeu en haut du premier écran, ou plus tard dans **Réglages > Général**. La langue des textes du jeu peut suivre.

Cliquez une fois sur **Installer**. Le lanceur prend les réglages conseillés pour votre Mac et enchaîne les étapes 1 à 3. En cas d’interruption, le grand bouton en bas à droite indique l’étape suivante :

1. **Préparer** : télécharge le Wine compilé pour Silver Palace (Silver Wine, environ 295 Mo) et crée l’environnement Windows.
2. **Télécharger** : télécharge l’installateur PC depuis le [site officiel](https://silverpalace.elementagames.com), le lance dans Wine pour installer le lanceur officiel, puis enchaîne directement sur l’étape 3. Suivez vous-même la fenêtre d’installation et acceptez les conditions.
3. **Télécharger le jeu** : le lanceur officiel télécharge le jeu (environ 42 Go) en arrière-plan, fenêtre masquée. La progression s’affiche sur la carte de gauche.
4. **Jouer** : le lanceur officiel masqué démarre le jeu. Le jeu ne se lance que depuis le lanceur officiel, donc ce lanceur appuie à votre place sur son bouton de démarrage. Si le lanceur officiel ou le jeu n’apparaît pas, il réessaie après 5, 10 et 20 secondes. La connexion au compte se fait dans le jeu.

Les mises à jour du jeu sont aussi faites en arrière-plan par le lanceur officiel. Pour voir sa fenêtre, cliquez sur **Afficher le lanceur**.

L’écran principal affiche les **Annonces** et **Notes de patch** officielles, votre **Temps de jeu** sur ce Mac et le **FPS moyens** de la dernière partie. Le fond reprend l’image du lanceur officiel. Vous pouvez le remplacer par la vidéo du site officiel dans **Réglages > Général**. Image et vidéo restent uniquement sur ce Mac.

## D3DMetal (Apple GPTK)

Silver Palace est un jeu Unreal Engine 5 en DX11 et DX12. Le moteur graphique par défaut est D3DMetal (Apple GPTK), qui gère les deux. DXMT ne gère que DX11.

- Dans **Réglages > Graphismes > Obtenir D3DMetal…**, acceptez la licence d’Apple et le lanceur le télécharge et l’installe : D3DMetal 4 (GPTK 4.0 bêta) sur macOS 27, la 3.0 sur les versions plus anciennes. La somme de contrôle et la signature d’Apple sont vérifiées avant l’installation.
- Si l’image se fige ou si le jeu ne démarre pas avec la 4.0 bêta, passez à la 3.0 au même endroit.
- Vous pouvez aussi télécharger vous-même « Evaluation environment for Windows games » sur developer.apple.com et l’importer.
- Sans D3DMetal, le jeu démarre en DX11 avec DXMT.

## Réglages (⌘,)

Onglets de tous les jours :

- **Général** : langue, action après le jeu, fenêtre du lanceur et icône de la barre des menus, vidéo de fond, mises à jour du lanceur et retour arrière, raccourcis
- **Graphismes** : moteur graphique (D3DMetal/DXMT), DirectX, obtenir D3DMetal, MetalFX (DLSS), niveaux graphiques du jeu (**Silencieux**, **Équilibré**, **Performances**) et sauvegarde, mode silencieux sur batterie, Retina, Metal HUD, limite d’images DX11, fréquence de l’écran
- **Jeu** : jeu installé et lanceur officiel, importer un dossier de jeu, dossier de données (déplacer vers un disque externe), nettoyage, saisie de texte, manette

Onglets **Pour le dépannage** (inutile d’y toucher d’habitude) :

- **Avancé** : fermeture auto d’un jeu figé, journal de diagnostic, réparer le lanceur, signaler un problème, vérification, Wine (standard/léger), recherche du jeu, cache de shaders, variables d’environnement et proxy, démarrage du jeu et lanceur officiel, mode Jeu de macOS, limite de mémoire graphique sur Mac 16 Go, suppression auto des journaux, désinstallation
- **Expérimental** : fonctions peu testées ou qui peuvent faire bannir le compte : compatibilité tpshell, Metal 4, ray tracing, génération d’images FSR via MetalFX, Wine arm64 (sans Rosetta), changement de compte. Ne les activez que si vous savez ce qu’elles font.

## Fonctions pratiques

- **Icône de la barre des menus** : état et temps de jeu du jour, jouer, capture d’écran, forcer à quitter, signaler un problème. Avec l’icône, fermer la fenêtre laisse le lanceur dans la barre des menus
- **Raccourcis** (jeu au premier plan) : ⌘⇧9 capture la fenêtre du jeu (enregistrée dans Images > Silver Palace), ⌃⌥⌘G force à quitter le jeu, le lanceur officiel et Wine
- **Pendant le jeu** : la fenêtre du lanceur va dans le Dock et revient quand le jeu se termine (modifiable)
- **Temps de jeu** : aujourd’hui, 7 derniers jours, total. Enregistré seulement sur ce Mac
- **Niveaux graphiques du jeu** : ne changent que la limite d’images et la qualité dans le fichier de réglages du jeu. Les réglages précédents sont sauvegardés, et après un lancement « silencieux » sur batterie, ils reviennent une fois le Mac branché
- **Détection de blocage** : prévient si la fenêtre du jeu ne répond plus depuis plus de 30 secondes et, si vous le voulez, ferme le jeu une minute plus tard
- **Garde mémoire** : si, avant l’apparition de la fenêtre du jeu, les processus Wine dépassent 70 % de la mémoire du Mac (40 % si la pression mémoire est critique), il enregistre un rapport mémoire et ferme le jeu. Un jeu dont la fenêtre est déjà apparue n’est jamais fermé pour la mémoire
- **Gestion du lanceur officiel** : tant que la fenêtre du lanceur est ouverte, le lanceur officiel est démarré masqué à l’avance puis mis en pause, ce qui accélère le lancement. Deux minutes après l’apparition de la fenêtre du jeu, il ferme le lanceur officiel, qui sinon occupe un cœur CPU (**Avancé > Lancement du jeu et lanceur officiel**)
- **Icônes des boutons de manette** : le jeu voit aussi la DualSense comme une manette Xbox. Choisissez PlayStation dans **Jeu > Manette** pour avoir les icônes PS5
- **Pages web dans le jeu** : pour que le centre utilisateur ou la fenêtre de connexion ne ferment pas le jeu, l’accélération GPU de ces pages est désactivée dans le fichier de réglages du jeu (Engine.ini). Les fichiers du jeu ne sont pas modifiés
- **Correction de saisie** : empêche les caractères coréens, japonais et chinois de se décomposer dans le jeu
- **Mode Jeu de macOS** : peut rester activé pendant que vous jouez (nécessite `gamepolicyctl`, fourni avec Xcode)
- **Stockage** : déplacer le dossier de données (Wine, environnement Windows, jeu) vers un SSD externe, nettoyer journaux et fichiers temporaires, ou tout désinstaller avec ou sans le jeu

## Silver Wine

Le lanceur n’utilise qu’un seul Wine, compilé pour Silver Palace (sources CrossOver 26.3 + DXMT, avec les correctifs ACE). Quand une nouvelle version sort, le lanceur la remplace sur place dès que le jeu et le lanceur officiel sont fermés. Dans **Avancé > Wine**, vous choisissez entre la version standard et la version légère (téléchargement plus petit, moins d’espace disque). Le Wine arm64, qui tourne sans Rosetta, est une version d’essai dans **Expérimental** (macOS 27 ou plus).

## Mises à jour du lanceur

Le lanceur cherche une nouvelle version au démarrage puis toutes les 30 minutes. Si **Réglages > Général > Mettre à jour le lanceur automatiquement** est activé (par défaut), il la télécharge à l’avance et l’installe quand sa fenêtre est fermée ou quand vous le quittez. Les petites mises à jour (0.4.5 → 0.4.6) se font sans avis, les changements sont sur la [page des versions](https://github.com/SELCORE/silver-palace-launcher/releases). Pour les grandes, une bannière affiche **Mettre à jour** et **Voir les nouveautés**. Pendant une partie, un lancement ou un téléchargement, il attend. Il vérifie la somme de contrôle et la signature du fichier, et garde la version précédente pour pouvoir revenir en arrière dans **Réglages > Général**. Les mises à jour du jeu sont faites par le lanceur officiel.

## En cas de problème

- Si l’écran du jeu est noir ou semble figé, cliquez sur la fenêtre du jeu pour la mettre au premier plan. Cachée derrière d’autres fenêtres, elle arrête de s’afficher.
- **Avancé > Bilan > Tout vérifier** vérifie Wine, l’environnement Windows, les fichiers du jeu, l’espace libre, le lanceur officiel et la connexion Internet sans rien changer, et propose un bouton de correction quand c’est possible.
- Si ça ne suffit pas, essayez **Avancé > Réparer le lanceur**. Il ferme les processus Wine restants et remet en place Wine, l’environnement Windows et les fichiers graphiques (sans toucher aux fichiers du jeu).
- Si le jeu se fige dans une cinématique ou si l’image est corrompue, essayez **Graphismes > Mode de performances > Configuration modeste**.
- Sinon, envoyez via **Signaler un problème…** un rapport en anglais, sans données personnelles, sous forme d’issue GitHub. Vous pouvez écrire la description en français. Si tout marche, dites-le avec **Ça marche : partager les résultats de mon Mac**.
- Questions fréquentes : [FAQ](FAQ.fr.md). Détails techniques (ligne de commande, compilation, runtime Wine) : [README en anglais](../README.md).
