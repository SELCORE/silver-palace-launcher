# Silver Palace Launcher für Mac (inoffiziell, experimentell)

[English](../README.md) · [한국어](README.ko.md) · [日本語](README.ja.md) · [简体中文](README.zh-Hans.md) · [繁體中文](README.zh-Hant.md) · [ไทย](README.th.md) · [Français](README.fr.md) · **Deutsch** · [Español](README.es.md) · [Русский](README.ru.md) · [Português (Brasil)](README.pt-BR.md) · [Bahasa Indonesia](README.id.md)

Ein Launcher, der die PC-Version von Silver Palace auf Macs mit Apple Chip mit Wine und D3DMetal (Apple GPTK) ausführt.
Inoffizielles Projekt ohne Verbindung zu Elementa Games, Apple oder CodeWeavers. Risiken für dein Spielkonto trägst du selbst.

## Voraussetzungen

| | |
|---|---|
| Chip | Apple Chip (M1 oder neuer). Intel-Macs werden nicht unterstützt |
| macOS | 14 Sonoma oder neuer |
| Rosetta 2 | Erforderlich. Im Terminal: `softwareupdate --install-rosetta --agree-to-license` |
| Speicherplatz | 115 GB für das Spiel (offizielle PC-Anforderung, nach macOS-Zählung etwa 124 GB) und etwa 1 GB für Wine. Der Launcher prüft den freien Speicher, bevor er das Spiel herunterlädt |
| Apple GPTK | Empfohlen (siehe [D3DMetal](#d3dmetal-apple-gptk) unten) |

## Installation

1. Lade `SilverPalaceLauncher.dmg` unter [Releases](https://github.com/SELCORE/silver-palace-launcher/releases/latest) herunter.
2. Öffne das Image und ziehe **Silver Palace Launcher** in den Ordner **Programme**.
3. Öffne die App aus dem Ordner „Programme“. Sie ist nicht notarisiert, daher blockiert macOS den ersten Start: Öffne **Systemeinstellungen > Datenschutz & Sicherheit** und klicke einmal auf **Dennoch öffnen**.

## Erste Schritte

Beim ersten Start fragt der Launcher nach seiner Sprache. Du kannst aus den 12 Sprachen des Spiels wählen und sie später unter **Einstellungen > Launcher** ändern.

Die große Taste unten rechts zeigt den nächsten Schritt. Drück sie einfach der Reihe nach.

1. **Einrichten**: lädt das für Silver Palace gebaute Wine (Silver Wine) und erstellt die Windows-Umgebung.
2. **Herunterladen**: lädt das PC-Installationsprogramm von der [offiziellen Website](https://silverpalace.elementagames.com), startet es in Wine, um den offiziellen Launcher zu installieren, und geht direkt zu Schritt 3 weiter. Liegt schon ein Installationsprogramm im Ordner „Downloads“, wird es verwendet, und die Taste heißt dann **Spiel installieren**. Die Schritte im Installationsprogramm und die Zustimmung zu den Bedingungen erledigst du selbst.
3. **Spiel herunterladen**: Der offizielle Launcher lädt das Spiel (etwa 42 GB) mit verstecktem Fenster im Hintergrund. Der Fortschritt erscheint auf der linken Karte.
4. **Spielen**: Der versteckte offizielle Launcher startet das Spiel. Das Spiel läuft nur, wenn der offizielle Launcher es startet; deshalb drückt dieser Launcher für dich dessen Start-Taste. Die Anmeldung beim Konto erfolgt im Spiel.

Auch Spiel-Updates erledigt der offizielle Launcher im Hintergrund. Um sein Fenster zu sehen, drück **Launcher anzeigen**.

## D3DMetal (Apple GPTK)

Silver Palace ist ein Unreal Engine 5-Spiel, daher ist D3DMetal mit DirectX 12-Unterstützung die Standard-Grafik-Engine. D3DMetal darf nicht weitergegeben werden, du musst es also selbst laden: Lade auf [developer.apple.com](https://developer.apple.com/download/all/?q=Evaluation%20environment%20for%20Windows%20games) mit deinem Apple Account „Evaluation environment for Windows games“ herunter und leg es in den Ordner „Downloads“; der Launcher findet und importiert es. Lädst du es erst später, importierst du es unter **Einstellungen > Grafik**. Ohne D3DMetal startet das Spiel mit DXMT im DirectX 11-Modus.

## Einstellungen (⌘,)

- **Spiel**: installiertes Spiel und offizieller Launcher, Spielordner prüfen, DirectX (Auto/DX11/DX12), Spielargumente
- **Wine**: das verwendete Wine, winecfg, Wine-Terminal, Laufwerk C
- **Grafik**: D3DMetal/DXMT, MetalFX, D3DMetal importieren, Retina, Metal HUD, macOS-Spielmodus
- **Launcher**: Sprache, Verhalten nach dem Spiel, Menüleistensymbol und Kurzbefehle, Spielzeit, Hintergrund, Updates
- **Erweitert**: Eingabe, Fehlerbehebung, Anti-Cheat, Datenordner, Aufräumen, Deinstallieren

Die **tpshell-Kompatibilität** unter **Erweitert > Anti-Cheat** ist standardmäßig an. Sie gibt der Schutz-Shell von Tencent Ersatzfunktionen für zwei ntdll-Funktionen; wertet der Anti-Cheat das als Manipulation, kann das Konto gesperrt werden.

## Praktische Funktionen

- **Menüleistensymbol**: Status und heutige Spielzeit, Spielen, Bildschirmfoto, Sofort beenden, Problem melden
- **Kurzbefehle**: ⌘⇧9 macht ein Bildschirmfoto des Spielfensters (gespeichert unter Bilder > Silver Palace), ⌃⌥⌘G beendet Spiel, offiziellen Launcher und Wine sofort
- **Während des Spiels**: Das Launcher-Fenster wandert ins Dock und kommt zurück, wenn das Spiel endet (einstellbar)
- **Spielzeit**: heute, die letzten 7 Tage, insgesamt. Wird nur auf diesem Mac gespeichert
- **Hänger-Erkennung**: warnt, wenn das Spielfenster länger als 30 Sekunden nicht reagiert, und beendet das Spiel auf Wunsch nach einer weiteren Minute
- **Problem melden**: erstellt einen englischen Bericht ohne persönliche Daten, den du als GitHub-Issue senden kannst
- **Texteingabe-Korrektur**: verhindert, dass koreanische, japanische oder chinesische Eingaben im Spiel zerfallen
- **Speicher**: den Datenordner (Wine, Windows-Umgebung, Spiel) auf eine externe SSD verschieben, aufräumen oder deinstallieren

## Launcher-Updates

Beim Start sucht der Launcher nach einer neuen Version; gibt es eine, zeigt er die Neuerungen und aktualisiert sich. Er prüft Prüfsumme und Signatur der geladenen Datei und behält die vorherige Version, die du unter **Einstellungen > Launcher** wiederherstellen kannst.

## Wenn etwas nicht klappt

- Ist der Spielbildschirm schwarz oder scheint er eingefroren, klick auf das Spielfenster, um es nach vorn zu holen. Wird es von anderen Fenstern verdeckt, hört das Spiel auf zu zeichnen.
- Hilft das nicht, sende einen Bericht über **Einstellungen > Erweitert > Problem melden …**
- Technische Details (Befehlszeile, Build, Wine-Runtime) stehen in der [englischen README](../README.md).
