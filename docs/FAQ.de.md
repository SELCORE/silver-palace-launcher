# Silver Palace Launcher für Mac: FAQ

[English](FAQ.en.md) · [한국어](FAQ.ko.md) · [日本語](FAQ.ja.md) · [简体中文](FAQ.zh-Hans.md) · [繁體中文](FAQ.zh-Hant.md) · [ไทย](FAQ.th.md) · [Français](FAQ.fr.md) · **Deutsch** · [Español](FAQ.es.md) · [Русский](FAQ.ru.md) · [Português (Brasil)](FAQ.pt-BR.md) · [Bahasa Indonesia](FAQ.id.md)

Häufige Probleme, was du tun kannst und welche Einstellung dafür da ist. Die Einstellungen haben fünf Tabs: **Allgemein**, **Grafik** und **Spiel** für den Alltag, **Erweitert** und **Experimentell** zur Fehlersuche. Wenn hier nichts hilft, schick einen Bericht aus dem Launcher oder frag auf [Discord](https://discord.gg/y9mxJv2ctT).

## Installation und Download

### 1. macOS öffnet die App beim ersten Mal nicht

Öffne sie aus dem Programme-Ordner. Die App ist nicht notarisiert, deshalb blockiert macOS den ersten Start: Geh zu **Systemeinstellungen > Datenschutz & Sicherheit** und klick einmal auf **Trotzdem öffnen**.

### 2. Der Download hängt bei „Offizielles Installationsprogramm wird geprüft“

In manchen Netzen antwortet der offizielle Server nicht. Der Launcher wartet höchstens 45 Sekunden pro Versuch und holt das Installationsprogramm dann direkt vom offiziellen CDN, also aktualisiere zuerst den Launcher. Hängt es immer noch? Lade das PC-Installationsprogramm selbst von der offiziellen Seite und wähle es mit **Spiel > Mit Installationsprogramm installieren …**.

### 3. Erstinstallation: Was passiert, wenn der offizielle Launcher aufgeht?

Bei einer frischen Installation drückt der Launcher für dich den Download-Button im offiziellen Launcher. Klappt das nicht (z. B. weil vorher ein anderes Fenster aufgeht), bleibt das Fenster des offiziellen Launchers offen und du drückst selbst. Der Fortschritt steht so oder so auf dem Hauptbildschirm.

### 4. Es heißt „Download hängt“, während der offizielle Launcher „Installiere“ zeigt (z. B. bei 44,1 GB)

Der Download ist fertig und der offizielle Launcher entpackt. Der Ordner wächst dabei nicht, deshalb hielten alte Versionen das für hängen. Jetzt steht dort „Spieldateien werden entpackt“. Drück nicht auf **Fortsetzen**, warte einfach und lass genug Speicherplatz zum Entpacken frei.

### 5. Bei der Installation auf eine externe Festplatte zeigt das Installationsprogramm `Storage available: -1B`

Behoben in Silver Wine sp12. Prüf die Version unter **Erweitert** > Wine. Lass den Standard-Installationsordner `C:\Program Files\SilverPalaceLauncherGlobal`: Er liegt auf der Festplatte mit den Launcher-Daten, landet also sowieso auf der externen Platte.

### 6. Ich will das Spiel auf eine andere Festplatte legen

Nimm **Spiel > Auf ein anderes Laufwerk verschieben …**. Das verschiebt die Launcher-Daten (Wine, die Windows-Umgebung und das Spiel) und prüft vorher den freien Platz. Wird die Platte abgesteckt, sagt dir der Launcher, welche du wieder anschließen musst.

### 7. Das Spiel ist installiert, aber der Launcher will es neu laden (etwa 123 GB)

Der Launcher hat das Spiel aus den Augen verloren. Solange er offen ist, sucht er alle 30 Sekunden neu; sofort suchen geht mit **Erweitert > Spiel finden und prüfen > Erneut suchen**. Findet er es immer noch nicht, nimm **Erweitert > Spiel finden und prüfen > Ausführbare Dateien manuell wählen** oder **Spiel > Spielordner importieren …**, wenn der Spielordner woanders liegt. Schick einen Bericht, bevor du 123 GB neu lädst. ([#11](https://github.com/SELCORE/silver-palace-launcher/issues/11))

### 8. Wie prüfe oder repariere ich die Spieldateien?

Der Launcher fasst Spieldateien nie an. Herunterladen, patchen und reparieren macht der offizielle Launcher; um ihn zu sehen, drück **Launcher anzeigen** auf dem Hauptbildschirm.

### 9. Kann der Launcher das nächste Update vorab laden?

Noch nicht. Der offizielle Launcher von Silver Palace hat bisher keinen Vorab-Download angeboten. Sobald es den gibt, klinkt sich der Launcher ein. Patches selbst werden automatisch geladen, siehe **Erweitert > Spielstart und offizieller Launcher > Automatisch nach Spiel-Patches suchen**.

## Starten und Beenden

### 10. Spielen drücken tut nichts, und Show Launcher zeigt „no Qt platform plugin could be initialized“

Dem offiziellen Launcher fehlt nach einem Engine-Wechsel eine Datei (d3d9.dll). Sie wird jetzt beim Drücken von Spielen von selbst zurückgelegt. Passiert es trotzdem, drück **Erweitert > Fehlerbehebung > Launcher reparieren**. Das beendet übrige Wine-Prozesse und setzt Wine, die Windows-Umgebung und die Grafikdateien neu auf; Spieldateien bleiben unberührt.

### 11. Das Spielfenster erscheint nie und der Speicher wächst immer weiter

Das passiert unter macOS 26.2 und älter (auch 15). Ein Update auf macOS 27 hat es bei allen behoben, die es probiert haben. Die Speicherüberwachung des Launchers (immer an) stoppt das Spiel, bevor es den ganzen Speicher frisst.

### 12. Das Spiel ist eingefroren, oder Wine läuft nach dem Beenden weiter

Drück den roten **Sofort beenden**-Button auf dem Hauptbildschirm oder ⌃⌥⌘G von überall (**Spiel sofort beenden**). Das beendet das Spiel, den versteckten offiziellen Launcher und alle übrigen Wine-Prozesse dieses Launchers, auch wenn Wine selbst hängt. Andere Apps (CrossOver, Whisky, …) bleiben unberührt. Automatisch geht das mit **Erweitert > Fehlerbehebung > Eingefrorenes Spiel automatisch beenden**: Reagiert das Spiel im Vordergrund 30 s nicht, wartet es noch eine Minute und beendet es dann.

### 13. Kann das Spiel direkt starten, wenn ich den Launcher öffne?

Ja, schalte **Allgemein > Spiel beim Öffnen des Launchers starten** ein. Für einen schnelleren Start lass **Erweitert > Spielstart und offizieller Launcher > Offiziellen Launcher beim Öffnen dieses Launchers vorab starten** an: Der offizielle Launcher startet unsichtbar, sucht nach Updates und ruht dann, ohne CPU zu brauchen. Den offiziellen Launcher zu überspringen geht nicht: Das Spiel nimmt nur einen Start von ihm an.

### 14. Spielen klappt ab und zu nicht

**Erweitert > Spielstart und offizieller Launcher > Bei fehlgeschlagenem Start erneut versuchen** drückt bis zu dreimal erneut (nach 5, 10 und 20 s).

### 15. Der Spielbildschirm ist schwarz oder wirkt eingefroren

Klick ins Spielfenster, damit es nach vorne kommt. Wenn andere Fenster es verdecken, hört das Spiel auf zu zeichnen.

### 16. Das User Center zeigt einen „fatal error“ und das Spiel schließt sich

Webseiten im Spiel nutzen einen eingebauten Browser, der unter Wine keine GPU nutzen kann. Der Launcher setzt vor jedem Start `r.CEFGPUAcceleration=0` in Engine.ini, also einfach aktualisieren. ([#12](https://github.com/SELCORE/silver-palace-launcher/issues/12))

### 17. macOS-Spielmodus

**Erweitert > Spielstart und offizieller Launcher > macOS-Spielmodus beim Spielen einschalten** erzwingt den Spielmodus, solange du spielst, und stellt ihn danach zurück. Dafür muss Xcode installiert sein (es nutzt gamepolicyctl aus Xcode).

## Anmelden und Konten

### 18. Die Anmeldung endet mit „Authentication failed“

Die Anmeldung öffnet sich in deinem Standardbrowser. Mit Safari als Standard schlug sie bei manchen fehl; Chrome oder ein anderer Browser als Standard hat es gelöst.

### 19. Das Anmeldefenster im Spiel ist schwarz

Das ist DX11. Stell **Grafik > Grafik-Engine** > DirectX auf **Automatisch** oder DX12.

### 20. Die Anmeldung scheitert mit Fehler -21001, oder die Anmeldeseite lädt endlos

Das Spiel erreicht seine Config- oder Login-Server nicht. Windows-Spieler haben das auch, also liegt es am Netz, nicht an Wine. Prüf, ob `login.elementagames.com` im Browser aufgeht, und probier ein anderes Netz (ein Handy-Hotspot hat bei einem Spieler geklappt) oder ein VPN nach Singapur oder Japan. Wenn du einen Proxy nutzt, trag ihn unter **Erweitert > Umgebungsvariablen > Proxy** als `host:port` oder `socks5://host:port` ein. Er wird an den offiziellen Launcher, das Spiel und seine Login-Seite übergeben, aber welche davon ihn wirklich nutzen, ist noch nicht bestätigt. Leer lassen schaltet ihn aus.

### 21. Ich spiele mit mehreren Konten. Kann ich schnell wechseln?

Es gibt einen experimentellen Schalter: **Experimentell > Konten > Kontowechsel** einschalten. Im Spiel anmelden, Spiel beenden, dann **Aktuelle Anmeldung speichern** drücken. Später ein Konto wählen und **Verwenden** drücken. Der Zustand vor dem Wechsel bleibt als „vorheriger“ erhalten. **Lies die Warnung:** Es kopiert die Login-Dateien und Registry-Werte des Spiels, und wenn der Publisher das als Konto-Teilen wertet, kann dein Konto gesperrt werden. Gespeicherte Konten bleiben nur auf diesem Mac (nie in Berichten oder Exporten). Wechseln geht nur zwischen Konten, die mit derselben Wine-Art gespeichert wurden. Will das Spiel nach dem Wechsel eine neue Anmeldung, melde dich an und speichere das Konto neu.

## Bild und Grafik

### 22. Welche Engine soll ich nehmen?

**Grafik > Grafik-Engine > Engine**: D3DMetal (Standard) kann DX11 und DX12 und hat MetalFX. DXMT kann nur DX11 und hat ein paar bekannte Grafikfehler. Wenn D3DMetal 4.0 Beta einfriert oder nicht startet, stell im selben Bereich auf 3.0.

### 23. Das Bild wirkt ausgewaschen, zu hell und grau

Das ist die HDR-Ausgabe des Spiels. Der Launcher schaltet HDR vor jedem Start aus, also beenden und aus dem Launcher neu starten. Immer noch blass? Nimm D3DMetal.

### 24. Schwarze Flecken oder Löcher an Bäumen, Haaren, Säulen

Bekanntes DXMT-Problem. Stell die Engine auf D3DMetal. ([#10](https://github.com/SELCORE/silver-palace-launcher/issues/10))

### 25. Auf einem 4K-Monitor rendert das Spiel in 8K

Schalte **Grafik > Anzeige > Retina-Auflösung (schärfer, aber aufwendiger)** aus. Es schaltet sich selbst ab, wenn die macOS-Skalierung 1x ist.

### 26. Das Spiel friert komplett ein (GPU-Hänger), manchmal mit dem Hinweis „Metal 4 ausschalten“

Alle GPU-Hänger, die wir bisher gesehen haben, passierten mit Metal 4. Es ist jetzt standardmäßig aus; wenn du es eingeschaltet hast, schalte **Experimentell > Grafik > Mit Metal 4 rendern** aus oder drück **Metal 4 ausschalten** im Hinweis. Friert es in schweren Szenen weiter ein, schalte auch **Grafik > Grafik-Engine > MetalFX-Upscaler (DLSS)** aus und senk im Spiel volumetrischen Nebel und Beleuchtung.

### 27. Hänger in Zwischensequenzen, kaputte Grafik oder ein schwächerer Mac

Probier zuerst **Erweitert > Fehlerbehebung > Low-Spec-Modus**. Ein Schalter macht Metal 4, MetalFX, Raytracing und FSR-Frame-Generation aus, senkt den Grafikspeicher, stellt die Spielgrafik auf **Leise** und nimmt das schlanke Wine, wenn es bereit ist. Ausschalten stellt genau das wieder her, was du vorher hattest.

### 28. Kann ich die Bildrate unter DX11 begrenzen?

Ja, **Grafik > Anzeige > DX11-Framelimit** (30/40/60/90/120 oder Auto). Das wirkt nur mit DXMT (und auf arm64-Wine). Auto teilt deine Bildwiederholrate sauber: 120 Hz → 60, 144 Hz → 72. Es ist unabhängig vom Limit im Spiel.

### 29. Wie sehe ich die FPS?

Schalte **Grafik > Anzeige > Metal HUD (zeigt FPS und GPU-Zeit)** ein.

### 30. Die ersten Runden ruckeln stark

Die Grafik-Engine baut ihren Shader-Cache auf. Das verschwindet nach ein paar Runden und übersteht Neuinstallationen von Launcher und Wine. Unter **Erweitert > Shader-Cache** kannst du ihn sichern (**Sichern**, zwei werden behalten) und mit **Sicherung wiederherstellen** zurückholen, falls ein macOS- oder D3DMetal-Update ihn gelöscht hat. **Exportieren…** / **Importieren …** bringen ihn auf einen anderen Mac; benutzt wird er nur, wenn GPU-Generation und D3DMetal-Version passen, der Dateiname zeigt Spielversion und Chip.

### 31. Raytracing im Spiel?

Experimentell: **Experimentell > Grafik > Raytracing**. Das Spiel zeigt die Option nur bei starken NVIDIA-Karten, deshalb meldet der Launcher diesen Mac als NVIDIA RTX 5090. Das ist sehr schwer und das Anti-Cheat (ACE) mag es vielleicht nicht, also Sperr-Risiko. Nur mit D3DMetal.

### 32. FSR-Frame-Generation mit MetalFX?

Experimentell: **Experimentell > Grafik > FSR-Frame-Generierung über MetalFX (experimentell)**. Apples MetalFX erzeugt die Zwischenbilder. Der MetalFX-Upscaler muss an sein. Das Spiel nutzt die Datei des Launchers statt der von AMD signierten, ACE könnte das melden: Sperr-Risiko.

## Controller, Eingabe und Ton

### 33. Der Controller wird nicht erkannt, oder die Tasten spinnen

Prüf unter **Erweitert** > Wine, dass Silver Wine sp11 oder neuer ist, und steck das Pad neu an. Immer noch nicht? Schalte **Spiel > Controller > Controller-Kompatibilität (über SDL lesen)** ein, dann wird das Pad nur über SDL gelesen. Gilt ab dem nächsten Start.

### 34. Ich nutze einen DualSense, sehe aber Xbox-Tasten (Y A X)

Wähl PlayStation unter **Spiel > Controller > Tastensymbole**. Gilt, solange das Spiel geschlossen ist.

### 35. Koreanisch / Japanisch / Chinesisch kommt im Chat kaputt an

Lass **Spiel > Eingabe > Texteingabe im Spiel korrigieren (Koreanisch, Japanisch, Chinesisch)** an. Erscheint der letzte koreanische Buchstabe erst nach der Leertaste, drück vor Enter einmal die Leertaste.

### 36. Ich will, dass Command wie Ctrl funktioniert

Schalte **Spiel > Eingabe > Linke Befehlstaste als Strg verwenden** ein.

### 37. Aktive Ecken lösen im Vollbild aus / der Ton knackt oder stockt

Beides ist in Silver Wine sp14 (Launcher 0.4.2) behoben: Aktive Ecken lösen im Vollbild nicht mehr aus ([#14](https://github.com/SELCORE/silver-palace-launcher/issues/14)) und das Knacken, wenn das Spiel seinen Web-Helfer startet, ist weg. Aktualisieren, das neue Wine wird von selbst eingesetzt.

## Leistung, Wine und Fortgeschrittenes

### 38. Weniger als 16 GB Speicher, und das Spiel ruckelt oder stürzt ab

Das Spiel will 16 GB oder mehr. Schließ andere Apps, probier dann **Erweitert** > Wine > **Art** > **Schwache Hardware**, lass **Erweitert > Grafik > Grafikspeicher auf 16-GB-Macs verringern** an oder schalt einfach **Erweitert > Fehlerbehebung > Low-Spec-Modus** ein.

### 39. Die Lüfter werden laut

Wähl **Grafik > Spielgrafik > Leise** (60 FPS, niedrigere Qualität) und schalte **Im Akkubetrieb ‚Leise‘ verwenden** ein. Lass auch **Erweitert > Spielstart und offizieller Launcher > Offiziellen Launcher beenden, sobald das Spielfenster offen ist** an, sonst hält der offizielle Launcher einen CPU-Kern dauerhaft beschäftigt.

### 40. Was ist arm64-Wine?

**Experimentell > Wine > arm64-Wine (ohne Rosetta)** lässt Wine und Grafik ohne Rosetta laufen. Braucht macOS 27 oder neuer. Es ist experimentell: nur bis zum Spielfenster geprüft, es zeichnet mit einem anderen Übersetzer statt D3DMetal (MetalFX nur, wenn du DirectX 11 wählst), und wie das Anti-Cheat es sieht, weiß noch niemand. Ausschalten geht zurück zum normalen Wine.

### 41. Eigene Umgebungsvariablen

**Erweitert > Umgebungsvariablen**: `NAME=Wert` mit Leerzeichen getrennt eintippen und Return drücken. Wine, der offizielle Launcher und das Spiel bekommen sie alle, ab dem nächsten Start. **Vorschlag einfügen** hat fertige Werte (Metal HUD, DX11-Limit 60/30 fps). Namen, die Wine zum Starten braucht (DYLD_*, WINEPREFIX, PATH, …), sind gesperrt. Startet das Spiel nicht mehr, leer das Feld.

### 42. Wine neu installieren oder beenden

**Erweitert** > Wine > **Silver Wine neu installieren** lädt es neu. **Werkzeuge** > **Alle Wine-Prozesse beenden** beendet alle Wine-Prozesse dieses Launchers, **Protokollordner** öffnet die Logs.

### 43. Wine lässt nach dem Beenden Prozesse zurück

Drück **Sofort beenden** (oder **Alle Wine-Prozesse beenden**). Wenn das oft passiert, schick einen Bericht.

## Über diesen Launcher

### 44. Ich versteh das alles nicht, mach es einfach für mich heil

Ehrlich gesagt, dann spiel einfach auf einem Windows-PC. Das ist ein inoffizieller Mac-Launcher ohne offiziellen Support, der ein Windows-Spiel über Wine laufen lässt, also geht ab und zu was kaputt. Damit wir was reparieren können, musst du uns sagen, was passiert ist, und **Erweitert > Fehlerbehebung > Problem melden …** schicken. Wenn dir das zu viel ist, ist Windows viel einfacher und die richtige Wahl.

## Immer noch nicht gelöst?

- Schalte **Erweitert > Fehlerbehebung > Diagnoseprotokoll (macht das Spiel langsamer)** ein, lass den Fehler einmal passieren, schick dann **Erweitert > Fehlerbehebung > Problem melden …** (jede Sprache ist okay) und schalte das Protokoll danach wieder aus.
- Frag in der [Discord-Community](https://discord.gg/y9mxJv2ctT).
- Bekannte Probleme und andere Berichte: [GitHub Issues](https://github.com/SELCORE/silver-palace-launcher/issues).
