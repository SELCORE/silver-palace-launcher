# Silver Palace Launcher für Mac (inoffiziell, experimentell)

[English](../README.md) · [한국어](README.ko.md) · [日本語](README.ja.md) · [简体中文](README.zh-Hans.md) · [繁體中文](README.zh-Hant.md) · [ไทย](README.th.md) · [Français](README.fr.md) · **Deutsch** · [Español](README.es.md) · [Русский](README.ru.md) · [Português (Brasil)](README.pt-BR.md) · [Bahasa Indonesia](README.id.md)

👉 **[Hier anfangen](START.de.md)** · [Installation in 4 Schritten](START.de.md) · [Spiel startet nicht?](START.de.md#spiel-startet-nicht) · [FAQ](FAQ.de.md)

Fragen und Probleme: komm in die [Discord-Community](https://discord.gg/y9mxJv2ctT).

Ein Launcher, der die PC-Version von Silver Palace auf Macs mit Apple Chip mit Wine und D3DMetal (Apple GPTK) ausführt.
Inoffizielles Projekt ohne Verbindung zu Elementa Games, Apple oder CodeWeavers. Risiken für dein Spielkonto trägst du selbst.

## Voraussetzungen

| | |
|---|---|
| Chip | Apple Chip (M1 oder neuer). Intel-Macs werden nicht unterstützt |
| macOS | 27 empfohlen. Ab 26.6 startet das Spiel nachweislich. Unter macOS 26.2 erscheint das Spielfenster nie und der Speicherbedarf wächst immer weiter ([#6](https://github.com/SELCORE/silver-palace-launcher/issues/6)); derselbe Mac startet das Spiel nach dem Update auf macOS 27. 26.3 bis 26.5 sind ungetestet. Der Launcher selbst läuft ab 14 Sonoma und empfiehlt unter 27 vor dem Spielstart einmal das Update |
| Rosetta 2 | Erforderlich. Im Terminal: `softwareupdate --install-rosetta --agree-to-license` |
| Speicherplatz | 115 GB für das Spiel (offizielle PC-Anforderung, nach macOS-Zählung etwa 124 GB) und etwa 1 GB für Wine. Der Launcher prüft den freien Speicher, bevor er das Spiel herunterlädt |
| Apple GPTK | Der Launcher lädt D3DMetal herunter und installiert es (siehe [D3DMetal](#d3dmetal-apple-gptk) unten) |

### Erwartete Mac-Ausstattung (Schätzungen)

Das sind Schätzungen, keine getesteten Grenzen. Sie richten sich nach den Berichten in der Tabelle [Mac-Kompatibilität](#mac-kompatibilität-bisherige-berichte) unten, in die Zahlen aus Feld und Kampf kommen, sobald Spieler sie schicken. Das Spiel ist ein Windows-PC-Spiel, das über Wine und Rosetta 2 läuft; ein Mac braucht daher mehr, als die offiziellen Windows-Anforderungen (mindestens GTX 1060 und 12 GB RAM, empfohlen RTX 3060 und 16 GB) vermuten lassen.

| | Minimum (Schätzung) | Empfohlen (Schätzung) | Getestet |
|---|---|---|---|
| Chip | M1 Pro, M2 Pro, M3 oder M4 | M3 Max, M4 Pro, M5 Pro oder neuer | M5 Pro (16-Kern-GPU) |
| Arbeitsspeicher | 16 GB (mit 8 GB kaum spielbar, ein M2 kam laut einem Bericht auf etwa 1 bis 10 FPS) | 24 GB oder mehr | |
| macOS | 26.6 | 27 oder neuer | 27 |
| Freier Speicher | 115 GB für das Spiel + etwa 1 GB für Wine | Ebenso, plus Platz für Patches | |
| Silver Wine | Low-Spec (etwa 56 MB Download, etwa 1 GB weniger auf der Festplatte; nicht schneller) | Standard | Beide |
| Einstellungen | Niedrige Qualität, Upscaler an, 30-FPS-Limit | Hohe Qualität, DLSS (MetalFX), 60 FPS | Titelbildschirm in 3600x2338, hohe Qualität: 60 FPS bei 60 Hz (GPU etwa 12 ms pro Bild); 107-120 FPS bei 120 Hz mit DLSS (MetalFX). Das Spiel nutzte bei 60 FPS etwa 2,2-2,8 GB Speicher und 1,5-2,5 CPU-Kerne |

### Mac-Kompatibilität (bisherige Berichte)

Was Spieler und der Entwickler auf ihren eigenen Macs gesehen haben. Eine Zeile pro Bericht; ein Mac, der fehlt, kann trotzdem laufen.

| Mac | Chip | Speicher | macOS | Grafik | Ergebnis | Details | Quelle |
|---|---|---|---|---|---|---|---|
| MacBook Pro (Mac17,9) | M5 Pro, 16-core GPU | 24 GB | 27.0.1 | DXMT | ✅ Spielbar | Spiel am 14.12., gemessen mit Metal HUD (Szenen nicht notiert, Bilder bei 60 gedeckelt): im Schnitt 50-58 FPS; in den längeren Sitzungen lag die schlechteste Sekunde bei 10-36 FPS. Der Prozessspeicher laut Metal HUD erreichte höchstens etwa 16 GB | Entwickler |
| Mac17,2 | M5 | 16 GB | 27.2.1 | D3DMetal 4.0 beta 4 | ✅ Spielbar | Derselbe Mac wie in der 26.2-Zeile, nach dem macOS-Update. Webseiten im Spiel (User Center) beendeten das Spiel unter DX11 bis v0.3.32 | [#6](https://github.com/SELCORE/silver-palace-launcher/issues/6), [#12](https://github.com/SELCORE/silver-palace-launcher/issues/12) |
| Mac mini | M6 (as reported) | 16 GB | 27.2 | D3DMetal 4.0 beta 4 | ✅ Spielbar | 4K-Bildschirm mit Skalierung 1x: 3840x2160 mit MetalFX seit v0.3.21 | [#8](https://github.com/SELCORE/silver-palace-launcher/issues/8) |
| Mac16,9 | M4 Max | 64 GB | 27.2.1, 26.6.2 | DXMT, D3DMetal 3.0 | ⚠️ Spielbar, mit einem Problem | Das Spielfenster öffnet sich auf beiden. Die Anmeldung klappte erst, nachdem der Standardbrowser von Safari auf Chrome umgestellt wurde | [#7](https://github.com/SELCORE/silver-palace-launcher/issues/7) |
| MacBook Pro | M5 Max, 32-core GPU | — | 27.2.1 | D3DMetal 3.0 | ⚠️ Spielbar, mit einem Problem | 4K Sehr hoch mit DLSS Qualität: GPU-Hänger in einer Dialogszene nach etwa 15 Minuten. Kein Problem mit MetalFX aus und volumetrischem Nebel und Licht auf Mittel | Reddit |
| — | M4 Pro | — | 27.2.1 | D3DMetal, DX11 | ⚠️ Spielbar, mit einem Problem | Die Anmeldeseite im Spiel blieb unter DX11 schwarz. Kein Problem mit DirectX auf Automatisch oder DX12 | Discord |
| Mac17,3 | M5 | 16 GB | 26.6.2 | DXMT | ✅ Spielbar | Die Person hat gespielt und sagt, es lief flüssig | [#11](https://github.com/SELCORE/silver-palace-launcher/issues/11) |
| MacBook Pro 16" (MacBookPro18,1) | M1 Pro, 16-core GPU | 16 GB | 26.6.2 | D3DMetal 3.0, MetalFX | ✅ Spielbar | Ausgewogene Einstellungen, Upscaling an, 1728x1117, 60-FPS-Limit: etwa 30 FPS beim Erkunden der ersten Gebiete (laut Bericht). Aufzeichnung des Launchers: 51 FPS im Schnitt in den ersten 5 Minuten, danach 41 FPS (GPU etwa 23 ms pro Bild), Spielspeicher bis 12 GB | [#15](https://github.com/SELCORE/silver-palace-launcher/issues/15) |
| Mac17,2 | M5 | 16 GB | 26.2 | DXMT, D3DMetal | ❌ Kein Spielfenster | Der Speicher wächst um etwa 125 MB pro Sekunde und das Fenster öffnet sich nie, mit beiden Engines | [#5](https://github.com/SELCORE/silver-palace-launcher/issues/5), [#6](https://github.com/SELCORE/silver-palace-launcher/issues/6) |
| Mac16,6 | M4 Max | 36 GB | 15.5 | D3DMetal 3.0 | ❌ Kein Spielfenster | Der Speicher wächst um etwa 100 MB pro Sekunde bis 27 GB und das Fenster öffnet sich nie | [#9](https://github.com/SELCORE/silver-palace-launcher/issues/9) |

Noch keine Berichte: macOS 26.3 bis 26.5, M1- und M2-Basischips mit 16 GB sowie FPS und Speicher in Feld und Kampf. **Deinen Mac hinzufügen:** Schalte **Einstellungen > Grafik > Metal HUD** ein, spiele eine Weile mit dem Spiel im Vordergrund und wähle dann **Problem melden > Läuft: Ergebnisse meines Macs teilen**. Der Bericht enthält deinen Mac, macOS und die Einstellungen sowie Speicher, CPU und FPS jeder Minute der letzten Partie (die ersten 5 Minuten nach dem Öffnen des Fensters, meist Titel und Anmeldung, werden getrennt gezählt). Ohne Metal HUD stehen nur Speicher und CPU darin.

## Installation

1. Lade `SilverPalaceLauncher.dmg` unter [Releases](https://github.com/SELCORE/silver-palace-launcher/releases/latest) herunter.
2. Öffne das Image und ziehe **Silver Palace Launcher** in den Ordner **Programme**.
3. Öffne die App aus dem Ordner „Programme“. Sie ist nicht notarisiert, daher blockiert macOS den ersten Start: Öffne **Systemeinstellungen > Datenschutz & Sicherheit** und klicke einmal auf **Dennoch öffnen**.

## Erste Schritte

Der Launcher öffnet sich in der Sprache deines Macs. Du kannst oben auf dem ersten Bildschirm oder später unter **Einstellungen > Allgemein** eine der 12 Sprachen des Spiels wählen, auf Wunsch zusammen mit der Textsprache im Spiel.

Klick einmal auf **Installieren**. Der Launcher nimmt die empfohlenen Einstellungen für deinen Mac und macht die Schritte 1 bis 3 am Stück. Falls etwas unterbrochen wird, zeigt der große Knopf unten rechts den nächsten Schritt:

1. **Einrichten**: lädt das für Silver Palace gebaute Wine (Silver Wine, ca. 295 MB) und richtet die Windows-Umgebung ein.
2. **Herunterladen**: lädt den PC-Installer von der [offiziellen Website](https://silverpalace.elementagames.com), startet ihn in Wine, um den offiziellen Launcher zu installieren, und geht direkt zu Schritt 3 weiter. Das Installationsfenster und die Nutzungsbedingungen klickst du selbst durch.
3. **Spiel herunterladen**: Der offizielle Launcher lädt das Spiel (ca. 42 GB) im Hintergrund mit verstecktem Fenster. Der Fortschritt steht auf der linken Karte.
4. **Spielen**: Der versteckte offizielle Launcher startet das Spiel. Das Spiel läuft nur, wenn der offizielle Launcher es startet, deshalb drückt dieser Launcher dessen Startknopf für dich. Erscheinen offizieller Launcher oder Spiel nicht, drückt er nach 5, 10 und 20 Sekunden erneut. Die Anmeldung beim Konto erfolgt im Spiel.

Spiel-Updates erledigt der offizielle Launcher ebenfalls im Hintergrund. Sein Fenster siehst du mit **Launcher anzeigen**.

Der Startbildschirm zeigt die offiziellen **Ankündigungen** und **Patchnotes**, deine **Spielzeit** auf diesem Mac und die **Ø FPS** der letzten Runde. Der Hintergrund ist das Bild des offiziellen Launchers. Unter **Einstellungen > Allgemein** kannst du stattdessen das Video der offiziellen Website nehmen. Bild und Video werden nur auf diesem Mac gespeichert.

## D3DMetal (Apple GPTK)

Silver Palace ist ein Unreal-Engine-5-Spiel mit DX11 und DX12. Die Standard-Grafik-Engine ist D3DMetal aus Apples GPTK, das beides kann. DXMT kann nur DX11.

- Unter **Einstellungen > Grafik > D3DMetal laden …** stimmst du Apples Lizenz zu, dann lädt und installiert der Launcher es: auf macOS 27 D3DMetal 4 (GPTK 4.0 Beta), auf älteren Versionen 3.0. Prüfsumme und Apples Signatur werden vor der Installation geprüft.
- Friert das Bild mit 4.0 Beta ein oder startet das Spiel nicht, wechsle an derselben Stelle auf 3.0.
- Du kannst „Evaluation environment for Windows games“ auch selbst von developer.apple.com laden und importieren.
- Ohne D3DMetal startet das Spiel mit DXMT im DX11-Modus.

## Einstellungen (⌘,)

Tabs für den Alltag:

- **Allgemein**: Sprache, was nach dem Spiel passiert, Launcher-Fenster und Menüleistensymbol, Hintergrundvideo, Launcher-Updates und Zurücksetzen, Tastenkürzel
- **Grafik**: Grafik-Engine (D3DMetal/DXMT), DirectX, D3DMetal holen, MetalFX (DLSS), Grafikstufen des Spiels (**Leise**, **Ausgewogen**, **Leistung**) mit Backup, leise im Akkubetrieb, Retina, Metal HUD, DX11-Bildratenlimit, Bildwiederholrate des Monitors
- **Spiel**: installiertes Spiel und offizieller Launcher, Spielordner importieren, Datenordner (auf externes Laufwerk verschieben), Aufräumen, Texteingabe, Controller

Tabs **Zur Fehlerbehebung** (normalerweise musst du hier nichts ändern):

- **Erweitert**: eingefrorenes Spiel automatisch beenden, Diagnoseprotokoll, Launcher reparieren, Problem melden, Prüfung, Wine (Standard/Low-Spec), Spiel suchen, Shader-Cache, Umgebungsvariablen und Proxy, Spielstart und offizieller Launcher, macOS-Spielmodus, Grafikspeicher-Limit auf 16-GB-Macs, automatisches Löschen von Logs, Launcher deinstallieren
- **Experimentell**: Funktionen, die kaum getestet sind oder zu einer Kontosperre führen können: tpshell-Kompatibilität, Metal 4, Raytracing, FSR-Frame-Generation über MetalFX, arm64-Wine (ohne Rosetta), Kontowechsel. Schalte sie nur ein, wenn du weißt, was sie tun.

## Praktische Funktionen

- **Menüleistensymbol**: Status und heutige Spielzeit, Spielen, Screenshot, Sofort beenden, Problem melden. Mit Symbol bleibt der Launcher in der Menüleiste, auch wenn du das Fenster schließt
- **Tastenkürzel** (Spiel im Vordergrund): ⌘⇧9 macht einen Screenshot des Spielfensters (gespeichert unter Bilder > Silver Palace), ⌃⌥⌘G beendet Spiel, offiziellen Launcher und Wine sofort
- **Während des Spielens**: Das Launcher-Fenster wandert ins Dock und kommt nach dem Spiel zurück (einstellbar)
- **Spielzeit**: heute, letzte 7 Tage, gesamt. Nur auf diesem Mac gespeichert
- **Grafikstufen des Spiels**: ändern nur Bildratenlimit und Qualität in der Einstellungsdatei des Spiels. Die vorherigen Einstellungen werden gesichert, und nach einem „leisen“ Start im Akkubetrieb kehren sie zurück, sobald der Mac am Strom hängt
- **Hänger-Erkennung**: warnt, wenn das Spielfenster länger als 30 Sekunden nicht reagiert, und beendet das Spiel auf Wunsch eine Minute später
- **Speicherwächter**: Überschreiten die Wine-Prozesse vor dem Erscheinen des Spielfensters 70 % des Mac-Speichers (40 % bei kritischem Speicherdruck), speichert er einen Speicherbericht und beendet das Spiel. Ein Spiel, dessen Fenster schon erschienen ist, wird nie wegen Speicher beendet
- **Offizieller Launcher**: Solange das Launcher-Fenster offen ist, wird der offizielle Launcher versteckt vorgestartet und pausiert, damit der Spielstart schneller geht. Zwei Minuten nach dem Erscheinen des Spielfensters wird er beendet, weil er sonst dauerhaft einen CPU-Kern belegt (**Erweitert > Spielstart und offizieller Launcher**)
- **Controller-Tastensymbole**: Das Spiel erkennt auch den DualSense als Xbox-Controller. Wähle PlayStation unter **Spiel > Controller**, dann siehst du PS5-Symbole
- **Webseiten im Spiel**: Damit User Center oder Anmeldefenster das Spiel nicht beenden, wird für diese Seiten die GPU-Beschleunigung in der Einstellungsdatei des Spiels (Engine.ini) abgeschaltet. Spieldateien bleiben unverändert
- **Texteingabe-Korrektur**: verhindert, dass koreanische, japanische und chinesische Zeichen im Spiel zerfallen
- **macOS-Spielmodus**: kann während des Spielens eingeschaltet bleiben (braucht `gamepolicyctl` aus Xcode)
- **Speicherplatz**: Datenordner (Wine, Windows-Umgebung, Spiel) auf eine externe SSD verschieben, Logs und temporäre Dateien aufräumen oder alles mit oder ohne Spiel deinstallieren

## Silver Wine

Der Launcher nutzt nur ein Wine, gebaut für Silver Palace (CrossOver-26.3-Quellen + DXMT, mit den ACE-Patches). Erscheint eine neue Version, tauscht der Launcher sie an Ort und Stelle aus, sobald Spiel und offizieller Launcher geschlossen sind. Unter **Erweitert > Wine** wählst du zwischen Standard- und Low-Spec-Version (kleinerer Download, weniger Speicherplatz). Das arm64-Wine, das ohne Rosetta läuft, ist eine Testversion unter **Experimentell** (ab macOS 27).

## Launcher-Updates

Beim Start und alle 30 Minuten sucht der Launcher nach einer neuen Version. Ist **Einstellungen > Allgemein > Launcher automatisch aktualisieren** an (Standard), lädt er sie vorab und installiert sie, wenn sein Fenster geschlossen ist oder du ihn beendest. Kleine Updates (0.4.5 → 0.4.6) kommen ohne Hinweis, die Änderungen stehen auf der [Release-Seite](https://github.com/SELCORE/silver-palace-launcher/releases). Bei großen Updates zeigt ein Banner **Aktualisieren** und **Neuerungen ansehen**. Während des Spielens, eines Spielstarts oder eines Downloads wartet er. Prüfsumme und Signatur der Datei werden geprüft, und die vorherige Version bleibt erhalten, damit du unter **Einstellungen > Allgemein** zurückwechseln kannst. Spiel-Updates macht der offizielle Launcher.

## Wenn etwas nicht klappt

- Ist der Spielbildschirm schwarz oder wirkt eingefroren, klick auf das Spielfenster, um es nach vorne zu holen. Verdeckt von anderen Fenstern hört das Spiel auf zu zeichnen.
- **Erweitert > Prüfung > Alles prüfen** prüft Wine, Windows-Umgebung, Spieldateien, freien Speicher, offiziellen Launcher und Internetverbindung, ohne etwas zu ändern, und bietet einen Reparaturknopf an, wo es einen gibt.
- Hilft das nicht, probier **Erweitert > Launcher reparieren**. Das beendet übrig gebliebene Wine-Prozesse und richtet Wine, Windows-Umgebung und Grafikdateien neu ein (Spieldateien bleiben unberührt).
- Hängt das Spiel in Zwischensequenzen oder ist die Grafik kaputt, schalte **Grafik > Leistungsmodus > Schwache Hardware** ein.
- Sonst schick über **Problem melden …** einen englischen Bericht ohne persönliche Daten als GitHub-Issue. Die Beschreibung kannst du auf Deutsch schreiben. Wenn alles läuft, sag es uns mit **Läuft: Ergebnisse meines Macs teilen**.
- Häufige Fragen: [FAQ](FAQ.de.md). Technische Details (Befehlszeile, Build, Wine-Runtime): [englische README](../README.md).
