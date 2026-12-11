# Lanceur Silver Palace pour Mac (non officiel, expérimental)

[English](../README.md) · [한국어](README.ko.md) · [日本語](README.ja.md) · [简体中文](README.zh-Hans.md) · [繁體中文](README.zh-Hant.md) · [ไทย](README.th.md) · **Français** · [Deutsch](README.de.md) · [Español](README.es.md) · [Русский](README.ru.md) · [Português (Brasil)](README.pt-BR.md) · [Bahasa Indonesia](README.id.md)

Un lanceur qui fait tourner la version PC de Silver Palace sur les Mac à puce Apple, avec Wine et D3DMetal (Apple GPTK).
Projet non officiel, sans lien avec Elementa Games, Apple ou CodeWeavers. Les risques pour votre compte de jeu sont à votre charge.

## Configuration requise

| | |
|---|---|
| Puce | Puce Apple (M1 ou plus récent). Les Mac Intel ne sont pas pris en charge |
| macOS | 14 Sonoma ou plus récent |
| Rosetta 2 | Nécessaire. Dans le Terminal : `softwareupdate --install-rosetta --agree-to-license` |
| Espace disque | 115 Go pour le jeu (configuration PC officielle, environ 124 Go selon le calcul de macOS) et environ 1 Go pour Wine. Le lanceur vérifie l'espace libre avant de télécharger le jeu |
| Apple GPTK | Recommandé (voir [D3DMetal](#d3dmetal-apple-gptk) plus bas) |

## Installation

1. Téléchargez `SilverPalaceLauncher.dmg` depuis les [Releases](https://github.com/SELCORE/silver-palace-launcher/releases/latest).
2. Ouvrez l'image disque et faites glisser **Silver Palace Launcher** dans le dossier **Applications**.
3. Ouvrez-le depuis Applications. L'app n'est pas notarisée, donc macOS bloque la première ouverture : allez dans **Réglages Système > Confidentialité et sécurité** et cliquez une fois sur **Ouvrir quand même**.

## Premiers pas

Au premier lancement, le lanceur vous demande sa langue. Vous pouvez choisir parmi les 12 langues du jeu et la changer plus tard dans **Réglages > Lanceur**.

Le grand bouton en bas à droite indique l'étape suivante. Il suffit de le suivre dans l'ordre.

1. **Préparer** : télécharge le Wine compilé pour Silver Palace (Silver Wine) et crée l'environnement Windows.
2. **Télécharger** : télécharge l'installateur PC depuis le [site officiel](https://silverpalace.elementagames.com), le lance dans Wine pour installer le lanceur officiel, puis passe directement à l'étape 3. Si un installateur se trouve déjà dans le dossier Téléchargements, il l'utilise et le bouton affiche **Installer le jeu**. Suivez vous-même les étapes de l'installateur, y compris l'acceptation des conditions.
3. **Télécharger le jeu** : le lanceur officiel télécharge le jeu (environ 42 Go) en arrière-plan, avec sa fenêtre masquée. La progression s'affiche sur la carte de gauche.
4. **Jouer** : le lanceur officiel masqué démarre le jeu. Le jeu ne fonctionne que s'il est démarré par le lanceur officiel ; ce lanceur appuie donc à votre place sur le bouton de démarrage du lanceur officiel. La connexion au compte se fait dans le jeu.

Les mises à jour du jeu sont aussi faites en arrière-plan par le lanceur officiel. Pour voir son écran, appuyez sur **Afficher le lanceur**.

## D3DMetal (Apple GPTK)

Silver Palace est un jeu Unreal Engine 5 : le moteur graphique par défaut est donc D3DMetal, qui prend en charge DirectX 12. D3DMetal ne peut pas être redistribué, vous devez donc le télécharger vous-même : sur [developer.apple.com](https://developer.apple.com/download/all/?q=Evaluation%20environment%20for%20Windows%20games), téléchargez « Evaluation environment for Windows games » avec votre compte Apple et placez-le dans le dossier Téléchargements ; le lanceur le trouve et l'importe. Si vous le téléchargez plus tard, importez-le dans **Réglages > Graphismes**. Sans lui, le jeu démarre en mode DirectX 11 avec DXMT.

## Réglages (⌘,)

- **Jeu** : jeu et lanceur officiel installés, analyse du dossier du jeu, DirectX (auto/DX11/DX12), arguments du jeu
- **Wine** : le Wine utilisé, winecfg, terminal Wine, lecteur C
- **Graphismes** : D3DMetal/DXMT, MetalFX, import de D3DMetal, Retina, HUD Metal, mode Jeu de macOS
- **Lanceur** : langue, comportement après le jeu, icône dans la barre des menus et raccourcis, temps de jeu, arrière-plan, mises à jour
- **Avancé** : saisie, dépannage, anti-triche, dossier de données, nettoyage, désinstallation

La **compatibilité tpshell** dans **Avancé > Anti-triche** est activée par défaut. Elle fournit au shell de protection de Tencent des remplaçants pour deux fonctions de ntdll ; si l'anti-triche considère cela comme une modification, le compte peut être banni.

## Fonctions pratiques

- **Icône dans la barre des menus** : état et temps de jeu du jour, Jouer, capture d'écran, fermeture forcée, signaler un problème
- **Raccourcis** : ⌘⇧9 capture la fenêtre du jeu (enregistrée dans Images > Silver Palace), ⌃⌥⌘G force la fermeture du jeu, du lanceur officiel et de Wine
- **Pendant la partie** : la fenêtre du lanceur passe dans le Dock et revient quand le jeu se ferme (modifiable)
- **Temps de jeu** : aujourd'hui, les 7 derniers jours, au total. Enregistré uniquement sur ce Mac
- **Détection de blocage** : prévient quand la fenêtre du jeu ne répond plus depuis plus de 30 secondes et, si vous le souhaitez, ferme le jeu après une minute de plus
- **Signaler un problème** : crée un rapport en anglais sans vos données personnelles, à envoyer comme issue GitHub
- **Correction de la saisie** : évite que le coréen, le japonais ou le chinois tapés dans le jeu se décomposent
- **Stockage** : déplacer le dossier de données (Wine, environnement Windows, jeu) vers un SSD externe, faire le ménage ou désinstaller

## Mises à jour du lanceur

Au démarrage, le lanceur cherche une nouvelle version ; s'il y en a une, il affiche les nouveautés puis se met à jour. Il vérifie la somme de contrôle et la signature du fichier téléchargé et garde la version précédente, que vous pouvez restaurer dans **Réglages > Lanceur**.

## En cas de problème

- Si l'écran du jeu est noir ou semble figé, cliquez sur la fenêtre du jeu pour la mettre au premier plan. Quand elle est cachée par d'autres fenêtres, le jeu arrête de s'afficher.
- Si le problème persiste, envoyez un rapport avec **Réglages > Avancé > Signaler un problème…**
- Les détails techniques (ligne de commande, compilation, runtime Wine) sont dans le [README en anglais](../README.md).
