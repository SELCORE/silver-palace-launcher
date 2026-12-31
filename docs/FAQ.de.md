# Silver Palace Launcher für Mac: Häufige Fragen

[English](FAQ.en.md) · [한국어](FAQ.ko.md) · [日本語](FAQ.ja.md) · [简体中文](FAQ.zh-Hans.md) · [繁體中文](FAQ.zh-Hant.md) · [ไทย](FAQ.th.md) · [Français](FAQ.fr.md) · **Deutsch** · [Español](FAQ.es.md) · [Русский](FAQ.ru.md) · [Português (Brasil)](FAQ.pt-BR.md) · [Bahasa Indonesia](FAQ.id.md)

Such nach deinem Problem. Jede Antwort nennt Ursache, Lösung und die passende Einstellung (Stand: Launcher 0.5.0). Die Einstellungen öffnest du mit dem Knopf **Einstellungen** im Hauptfenster oder mit ⌘,. Es gibt sieben Tabs: **Allgemein**, **Grafik**, **Spiel** und **Speicher** für den Alltag, **Fehlerbehebung**, **Erweitert** und **Experimentell** für die Fehlersuche. Selten gebrauchte Einstellungen sind zu einer Zeile zusammengeklappt, ein Klick öffnet sie. Keine Ahnung, wo du anfangen sollst? Drück **Fehlerbehebung > Automatisch reparieren**, dann **Nur prüfen**. Wenn das nicht hilft, melde das Problem oder frag im [Discord](https://discord.gg/y9mxJv2ctT).

- [Bevor du anfängst](#bevor-du-anfängst) (9)
- [Installation und Download](#installation-und-download) (18)
- [Updates](#updates) (8)
- [Starten und Beenden](#starten-und-beenden) (14)
- [Anmeldung und Account](#anmeldung-und-account) (7)
- [Bild und Grafik](#bild-und-grafik) (21)
- [Controller, Eingabe und Ton](#controller-eingabe-und-ton) (13)
- [Sprache](#sprache) (4)
- [Leistung, Wärme und Speicher](#leistung-wärme-und-speicher) (8)
- [Wine und erweiterte Einstellungen](#wine-und-erweiterte-einstellungen) (8)
- [Den Launcher benutzen](#den-launcher-benutzen) (4)
- [Melden und Hilfe](#melden-und-hilfe) (7)

## Bevor du anfängst

### 1. Was ist dieser Launcher? Ist er offiziell?

Er ist inoffiziell. Das ist ein kostenloser Launcher, der die Windows-Version von Silver Palace auf Macs mit Apple Chip ausführt, mit Wine (Software, die Windows-Programme auf dem Mac laufen lässt) und Apples D3DMetal. Er hat nichts mit Elementa Games, Apple oder CodeWeavers zu tun.

Download, Installation und Patches übernimmt weiterhin der offizielle Launcher des Betreibers. Dieser Launcher lässt ihn versteckt im Hintergrund laufen und richtet alles passend für deinen Mac ein. Der Support des Spiels hilft bei Macs nicht weiter, also melde Launcher-Probleme hier.

### 2. Werde ich dafür gebannt?

Niemand kann versprechen, dass es sicher ist. Der Betreiber unterstützt Mac und Wine nicht offiziell, und von außen lässt sich nicht erkennen, wie der Anti-Cheat (ACE) entscheidet. Was mit deinem Account passiert, ist dein eigenes Risiko.

Um das Risiko klein zu halten, lass den Tab **Experimentell** in Ruhe. Raytracing, MetalFX für die FSR-Bildgenerierung, die tpshell-Behandlung, das arm64-Wine und der Account-Wechsel haben jeweils eine eigene Bann-Warnung. Wenn du den Account auf keinen Fall verlieren darfst, ist Windows am sichersten.

### 3. Läuft es auf meinem Mac?

- **Chip**: nur Apple Chip (M1 oder neuer). Intel-Macs gehen nicht.
- **macOS**: 27 wird empfohlen. Auch ab 26.6 startet das Spiel nachweislich. Unter 26.2 und 15.5 erschien nie ein Spielfenster. Zu 26.3 bis 26.5 gibt es noch keine Berichte. Der Launcher selbst öffnet sich ab macOS 14.
- **Arbeitsspeicher**: 16 GB sind das Minimum. Mit 8 GB ist das Spiel kaum spielbar: Auf einem M2 mit 8 GB waren es laut einem Bericht nur etwa 1 bis 10 FPS, trotz **Schwache Hardware** und niedrigster Grafik.
- **Freier Speicher**: etwa 124 GB für den ersten Download, dazu ein paar GB für Wine und die Windows-Umgebung.
- **Rosetta 2**: erforderlich.

Welche Macs schon getestet wurden, steht in der [Kompatibilitätstabelle](README.de.md#mac-kompatibilität-bisherige-berichte).

### 4. Wie viele FPS bekomme ich?

Das hängt stark von Mac, Auflösung und Szene ab. Einige Berichte bisher:

- **M1 Pro 16 GB** (Ausgewogen, Upscaling, 1728x1117, Limit 60): etwa 30 in frühen Gebieten, laut Launcher im Schnitt 41 bis 51 FPS
- **M5 Pro 24 GB** (Limit 60): 50 bis 58 FPS im Schnitt bei langen Sitzungen, in schweren Momenten nur 10 bis 36

Die ersten Male sind langsamer, weil noch Shader erstellt werden. Dein Ergebnis kannst du teilen: **Problem melden …** öffnen und **Läuft: Ergebnisse meines Macs teilen** wählen.

### 5. Das Spiel hat 42 GB. Warum brauche ich 124 GB?

Der Download hat etwa 42 GB, aber die gepackten Teile und die entpackten Spieldateien liegen eine Weile gleichzeitig auf der Platte. Auch die offiziellen PC-Anforderungen nennen 115 GB (nach Windows-Zählung), das sind auf dem Mac etwa 124 GB.

Der Launcher prüft den freien Speicher vor dem ersten Download. Ist es zu wenig, warnt er dich. Du kannst dann **Trotzdem herunterladen** wählen, aber wenn die Platte unterwegs voll wird, schlägt die Installation fehl. Wenn der Platz nicht reicht, zieh vor dem Download auf eine externe SSD um.

### 6. Wie installiere ich Rosetta 2?

Öffne das Terminal, füg diese Zeile ein und drück Return.

`softwareupdate --install-rosetta --agree-to-license`

Geh danach zurück zum Launcher und drück den großen Knopf noch einmal. Das ist nur einmal nötig. Ob es installiert ist, siehst du unter **Fehlerbehebung > Nur prüfen**.

### 7. Kann ich das Spiel von meinem Windows-PC übernehmen?

Ja. Kopier den Spielordner mit einer externen Platte oder Ähnlichem auf den Mac und wähl ihn mit **Spiel > Spielordner importieren …**. Er wird nach `C:\Games\SilverPalace` in der Windows-Umgebung des Launchers kopiert.

- Richte zuerst Wine mit **Einrichten** fertig ein.
- Ein Spiel, das dort schon liegt, wird ersetzt.
- Kommt es von einer anderen Platte, brauchst du freien Speicher für das ganze Spiel.
- Erkennt der offizielle Launcher den Ordner nicht, will er das Spiel vielleicht trotzdem neu laden.
- Zum Spielen brauchst du außerdem den offiziellen Launcher. Falls er fehlt, installier ihn mit **Herunterladen** oder **Spiel > Mit Installationsprogramm installieren …**.

### 8. Ich habe schon CrossOver oder Whisky. Ist das ein Problem?

Nein. Der Launcher nutzt sein eigenes Wine und seine eigene Windows-Umgebung, und auch **Sofort beenden** beendet nur seine eigenen Prozesse. Ein Spiel, das du dort schon geladen hast, holst du mit **Spiel > Heruntergeladenes Spiel suchen…** herüber. Externe Laufwerke werden auch durchsucht.

### 9. Wo werden die Dateien gespeichert?

Wine, die Windows-Umgebung, das Spiel, Einstellungen und Protokolle liegen alle in einem Ordner.

`~/Library/Application Support/Silver Palace Launcher`

Unter **Speicher > Datenordner** siehst du die Größe, mit **Im Finder zeigen** öffnest du ihn. Lösch oder verschieb darin nichts von Hand. Zum Umziehen nimm **Auf eine externe SSD verschieben …**, zum Aufräumen **Aufräumen**.

## Installation und Download

### 10. Wie installiere ich alles von Anfang bis Ende?

- Lade `SilverPalaceLauncher.dmg` von der [Release-Seite](https://github.com/SELCORE/silver-palace-launcher/releases/latest), öffne die Datei und zieh die App in den Ordner **Programme**.
- Öffne sie aus „Programme“. Wenn macOS sie blockiert, siehe die nächste Frage.
- Drück einmal **Installieren**. Der Launcher nimmt die empfohlenen Einstellungen für deinen Mac und lädt alles, auch das Spiel. Damit stimmst du auch Apples D3DMetal-Lizenz zu, die du direkt unter dem Knopf lesen kannst.
- Den Bedingungen der Spielefirma stimmst du selbst zu, und auch das Einloggen machst du selbst, sobald das Fenster kommt. Wenn auf dem Knopf **Spielen** steht, kannst du spielen.

Eine Anleitung mit Bildern gibt es unter [Hier anfangen](START.de.md).

### 11. macOS lässt mich die App beim ersten Mal nicht öffnen

Die App ist nicht notarisiert, deshalb blockiert macOS sie einmal. Das ist normal.

- Öffne den Launcher aus „Programme“ und drück bei der Warnung **Fertig**. Drück nicht **In den Papierkorb legen**.
- Öffne **Systemeinstellungen > Datenschutz & Sicherheit**, scroll ganz nach unten und drück **Dennoch öffnen**.
- Drück noch einmal **Dennoch öffnen** und gib auf Nachfrage dein Mac-Passwort ein oder nutz Touch ID.

Heißt es, die App sei beschädigt, lösch sie und lade die DMG neu von der Release-Seite.

### 12. Brauche ich die eigene Einrichtung?

Nein. **Installieren** nimmt schon die empfohlenen Einstellungen für deinen Mac. **Eigene Einrichtung** direkt darunter ist für Leute, die Grafik-Engine, DirectX, Verhalten beim Spielen und Eingabe gleich selbst wählen wollen. Du kannst später alles in den Einstellungen ändern.

### 13. Die Einrichtung (Windows-Umgebung) bleibt hängen oder zeigt einen kernel32.dll-Fehler

Das passiert, wenn die Platte voll läuft oder die Einrichtung mittendrin abgebrochen wird. In unseren Tests erschien `could not load kernel32.dll (c0000135)` in beiden Fällen genau gleich. ([#17](https://github.com/SELCORE/silver-palace-launcher/issues/17))

- Aktualisier den Launcher auf 0.4.6 oder neuer. Er erkennt eine halb fertige Umgebung und baut sie neu.
- Mach mindestens 2,5 GB frei.
- Drück den großen Knopf noch einmal oder **Fehlerbehebung > Automatisch reparieren**.
- Der Aufbau dauert 1 bis 2 Minuten. Beende dabei nichts.

Danach musst du dich vielleicht neu anmelden.

### 14. Der Download hängt bei „Offizieller Installer wird geprüft“

In manchen Netzen antwortet der Installer-Server des Betreibers nicht. Der Launcher wartet pro Versuch höchstens 45 Sekunden und lädt dann direkt vom offiziellen CDN.

- Aktualisier den Launcher und warte ein, zwei Minuten.
- Probier ein anderes Netz, zum Beispiel den Hotspot deines Handys.
- Geht es immer noch nicht? Lade den PC-Installer selbst von der [offiziellen Seite](https://silverpalace.elementagames.com) und wähl ihn mit **Spiel > Mit Installationsprogramm installieren …**.

### 15. Ein Installationsfenster ist aufgegangen. Was soll ich drücken?

Das ist der offizielle Installer des Betreibers. Lies die Bedingungen, stimm zu und drück auf Installieren. Zustimmen musst du selbst, deshalb drückt der Launcher das nicht für dich.

Lass den Installationsort auf dem Standard `C:\Program Files\SilverPalaceLauncherGlobal`. Dieses Laufwerk C: ist ein virtuelles Laufwerk im Datenordner des Launchers. Hast du den Datenordner auf eine externe Platte verschoben, landet das Spiel also dort.

### 16. Was passiert bei der ersten Installation, nachdem sich der offizielle Launcher öffnet?

Der Launcher drückt den Download-Knopf im offiziellen Launcher für dich. Falls zuerst ein kleines Fenster erscheint und das nicht klappt, bleibt der offizielle Launcher offen. Prüf dann den Installationsort und mach selbst weiter. In beiden Fällen siehst du den Fortschritt im Hauptfenster dieses Launchers.

### 17. Der Download schlägt mit „Failed to fetch settings (- 4 )“ fehl

Der offizielle Launcher hat deine Gerätedaten an den Server des Betreibers geschickt, und der Server hat abgelehnt. Der Server wurde also erreicht, dein Internet ist nicht weg. Warum er ablehnt, ist noch nicht bekannt. Was du probieren kannst (nichts davon ist eine bestätigte Lösung):

- Prüf unter **Systemeinstellungen > Allgemein > Datum & Uhrzeit**, ob die Uhrzeit automatisch eingestellt wird
- Schalte ein VPN aus, falls du eins nutzt. Sonst probier ein anderes Netz
- Versuch es etwas später noch einmal

Wenn es bleibt, melde das Problem und schreib dazu, in welchem Land du bist und ob du ein VPN nutzt.

### 18. Der offizielle Launcher sagt, meine Hardware sei zu schwach

Er vergleicht die Teile deines Macs mit denen eines Windows-PCs, deshalb kann diese Meldung kommen. Bestätige sie und mach weiter. Sie blockiert weder Download noch Spiel. Ob es wirklich läuft, sagt dir eher die [Kompatibilitätstabelle](README.de.md#mac-kompatibilität-bisherige-berichte).

### 19. Der Download ist sehr langsam

Geladen wird vom offiziellen Launcher, das Tempo hängt also vom Server des Betreibers und deiner Leitung ab.

- Nimm ein Kabel oder geh näher an den Router. Nutzt du ein VPN, vergleich mit und ohne.
- Schläft der Mac, stoppt auch der Download. Schließ das Netzteil an und schalte den automatischen Ruhezustand aus.
- Bewegt sich die Zahl lange nicht, lies „Download hängt“ weiter unten.

### 20. Kann ich den Launcher oder den Mac beim Download ausschalten?

Ja. Was geladen ist, bleibt, und beim nächsten Mal geht es weiter. Schließt du nur das Launcher-Fenster, bleibt er in der Menüleiste und lädt weiter. Nach dem Ausschalten oder Ruhezustand öffne den Launcher und drück **Fortsetzen**.

Beende nichts, während Dateien entpackt werden oder der Datenordner umzieht.

### 21. Es heißt, der Download hängt

Drück **Fortsetzen**, dann lädt der offizielle Launcher weiter. Hilft das nicht, öffne sein Fenster mit **Launcher anzeigen** und drück dort auf Fortsetzen. Steht dort ein Fehler, ist das die Ursache. Während das Spiel läuft, kann der Download nicht weitergehen.

### 22. Der offizielle Launcher zeigt „Installing“, aber hier steht, der Download hängt (z. B. bei 44,1 GB)

Der Download ist fertig und der offizielle Launcher entpackt gerade. Der Ordner wächst dabei nicht, deshalb hielten ältere Versionen das für einen Stillstand. Jetzt steht dort „Spieldateien werden entpackt“. Drück nicht **Fortsetzen**, sondern warte. Je nach Mac und Platte kann das lange dauern, und freier Speicher wird weiter gebraucht.

### 23. Kann ich es auf einer externen SSD installieren?

Ja. Am schnellsten geht es, wenn du **Speicher > Auf eine externe SSD verschieben …** vor dem Spiel-Download nutzt.

- Die Platte muss **APFS** oder **Mac OS Extended** sein. exFAT und NTFS gehen nicht. Beim Formatieren im Festplattendienstprogramm wird alles gelöscht, also mach vorher ein Backup.
- Lass sie beim Spielen angeschlossen. Fehlt sie, sagt dir der Launcher, welche Platte er braucht.
- Festplatten und langsame USB-Sticks laden lange und ruckeln, davon raten wir ab.

### 24. Ich möchte das installierte Spiel auf eine andere Platte verschieben

Drück **Speicher > Auf eine externe SSD verschieben …** und wähl einen Ort. Wine, die Windows-Umgebung und das Spiel ziehen zusammen um, am alten Ort bleibt nur ein Link. Der Launcher prüft zuerst den Platz, kopiert, vergleicht mit dem Original und räumt erst dann den alten Ort. Schlägt das Kopieren fehl, bleiben deine Daten, wie sie waren.

Beende vorher das Spiel und den offiziellen Launcher. Beende den Launcher nicht und zieh die Platte nicht ab, bis alles fertig ist. Zurück geht es an derselben Stelle mit **Zurück auf diesen Mac**.

### 25. Der Installer zeigt `Storage available: -1B`

Der freie Speicher wurde bei Pfaden auf externen Platten falsch gelesen. Behoben in Silver Wine sp12. Prüf unter **Erweitert** > Wine, ob du sp12 oder neuer hast, und lass den Installationsordner auf dem Standard.

### 26. Das Spiel ist installiert, aber der Launcher will es neu laden

Der Launcher weiß nicht mehr, wo das Spiel liegt. Probier das der Reihe nach, bevor du neu lädst. ([#11](https://github.com/SELCORE/silver-palace-launcher/issues/11))

- Bei einer externen Platte: prüf, ob sie angeschlossen ist
- Drück **Spiel > Spiel suchen > Erneut suchen** (solange der Launcher offen ist, sucht er auch alle 30 Sekunden selbst)
- Wähl an derselben Stelle mit **Ausführbare Dateien manuell wählen** die Programmdatei des Spiels
- Liegt der Spielordner woanders, nimm **Spiel > Spielordner importieren …**

### 27. Wie prüfe oder repariere ich die Spieldateien?

Um die Spieldateien kümmert sich der offizielle Launcher. Öffne sein Fenster mit **Launcher anzeigen** im Hauptfenster und mach es dort. **Automatisch reparieren** und **Nur prüfen** in diesem Launcher sehen sich nur Wine und die Umgebung an, nicht, ob Spieldateien innen kaputt sind.

## Updates

### 28. Wie wird der Launcher aktualisiert?

Von selbst, solange **Allgemein > Launcher automatisch aktualisieren** an ist (Standard). Er prüft beim Start und alle 30 Minuten, lädt im Hintergrund und tauscht sich aus, wenn du das Fenster schließt oder den Launcher beendest. Während du spielst, wartet er. Kleine Updates kommen ohne Hinweis.

Sofort geht es mit **Allgemein > Jetzt prüfen**. Was neu ist, steht auf der [Release-Seite](https://github.com/SELCORE/silver-palace-launcher/releases).

### 29. Der Launcher aktualisiert sich nicht

- Er muss im Ordner **Programme** liegen. Hast du ihn aus „Downloads“ oder aus der DMG geöffnet, verschieb ihn und öffne ihn neu.
- Solange das Spiel oder der offizielle Launcher läuft, wird nichts ausgetauscht. Beende beide und versuch es noch einmal.
- In Netzen, die GitHub blockieren, findet er keine neue Version.

Wenn das nicht hilft, lade die DMG selbst und ersetz die App in „Programme“. Spiel und Einstellungen liegen in einem anderen Ordner und bleiben erhalten.

### 30. Die neue Version macht Probleme. Kann ich zurück?

Ja, die Version vor dem Update wird aufgehoben. Drück den Knopf mit der Version unter **Fehlerbehebung > Zurück zu einer früheren Version**. Hast du noch nie in der App aktualisiert, gibt es den Knopf nicht. Melde danach, was nicht stimmte, damit es behoben werden kann.

### 31. Wie werden Spiel-Patches installiert?

Drück **Spielen**. Der offizielle Launcher sucht nach einem Patch und lädt ihn. Wenn er fertig ist, drück noch einmal **Spielen**. Vorher nachsehen kannst du mit **Nach Spielupdates suchen** im Hauptfenster.

Ist **Erweitert > Spielstart und offizieller Launcher > Automatisch nach Spiel-Patches suchen** an (Standard), wird auch alle 6 Stunden geprüft und geladen, solange das Fenster zu ist, der Launcher in der Menüleiste läuft und das Netzteil angeschlossen ist.

### 32. Das Update beginnt bei jedem Drücken auf „Spielen“ von vorn

Ältere Versionen konnten den offiziellen Launcher anhalten oder beenden, während er noch einen Patch einspielte. Seit 0.4.6 wartet der Launcher, bis sich die Spieldateien nicht mehr ändern. Aktualisier ihn und lass den Patch einmal ganz durchlaufen.

Passiert es immer noch, lass den offiziellen Launcher mit **Launcher anzeigen** offen, bis das Update fertig ist, und melde das Problem.

### 33. Das Spiel hat ein kleines Update geladen, sich beendet und kam nicht wieder

Das Spiel lädt Hotfixes selbst, beendet sich und erwartet, dass der offizielle Launcher es wieder öffnet. Ältere Versionen schlossen den offiziellen Launcher manchmal vorher. Seit 0.4.7 bleibt er bis zum Ende der Prüfung, und wenn das Spiel trotzdem nicht zurückkommt, startet der Launcher es einmal neu. Passiert es danach noch, drück einfach noch einmal **Spielen**.

### 34. Kann ich die nächste Version vorab laden?

Noch nicht. Bisher haben wir keinen Vorab-Download im offiziellen Launcher von Silver Palace gesehen. Sobald es ihn gibt, kommt er auch hier.

### 35. Muss ich auch Wine aktualisieren?

Nein, das macht der Launcher. Gibt es ein neues Silver Wine, tauscht er es aus, wenn Spiel und offizieller Launcher geschlossen sind. Sofort geht es mit **Jetzt ersetzen** unter **Erweitert** > Wine. Spiel und Anmeldung bleiben. Ein Wine, das du selbst installiert hast, wird nicht angerührt.

## Starten und Beenden

### 36. Das Spiel startet nicht. Was zuerst?

- Lies die Meldung neben dem großen Knopf, dort steht meist der Grund.
- Drück **Fehlerbehebung > Automatisch reparieren**. Die Spieldateien bleiben, wie sie sind.
- Drück **Fehlerbehebung > Nur prüfen**. Erscheint neben einer Zeile ein Knopf, drück ihn
- Hast du macOS 26.2 oder älter, aktualisier macOS
- Öffne mit **Launcher anzeigen** den offiziellen Launcher und schau, ob dort ein weiteres Fenster oder ein Fehler wartet
- Starte den Mac neu und versuch es noch einmal
- Geht es immer noch nicht, nimm **Fehlerbehebung > Problem melden …**

### 37. Wie lange dauert es, bis das Spielfenster erscheint?

Auf dem Mac des Entwicklers etwa 16 bis 26 Sekunden beim ersten Start und 9 bis 13 Sekunden, wenn der offizielle Launcher schon im Hintergrund wartet. Mit anderem Mac, anderer Platte oder einem Patch kann es länger dauern. Der allererste Start kann wegen der Shader einige Minuten brauchen. Bewegt sich im Live-Protokoll Speicher oder CPU, warte noch.

### 38. Der Start klappt manchmal nicht

Ist **Erweitert > Spielstart und offizieller Launcher > Bei fehlgeschlagenem Start erneut versuchen** an (Standard), wird bis zu dreimal neu gedrückt, nach 5, 10 und 20 Sekunden. Klappt keiner der drei Versuche, sieh mit **Launcher anzeigen** im offiziellen Launcher nach. Oft wartet dort ein Update oder ein Dialog.

### 39. Es erscheint „no Qt platform plugin could be initialized“

Nach dem Wechsel der Grafik-Engine fehlt eine Datei, die der offizielle Launcher braucht (d3d9.dll). Aktuelle Versionen legen sie zurück, wenn du **Spielen** drückst. Kommt die Meldung weiter, drück **Fehlerbehebung > Automatisch reparieren**.

### 40. Das Spielfenster erscheint nie, aber der Speicherverbrauch steigt immer weiter

Dieses Problem wurde unter macOS 26.2 und 15.5 gemeldet. Ein Wechsel der Engine half nicht, aber auf demselben Mac startete das Spiel nach dem Update auf macOS 27. Aktualisier unter **Systemeinstellungen > Allgemein > Softwareupdate**. ([#6](https://github.com/SELCORE/silver-palace-launcher/issues/6)) ([#9](https://github.com/SELCORE/silver-palace-launcher/issues/9))

Damit der Mac nicht einfriert, schließt der Launcher das Spiel, wenn es vor dem ersten Fenster mehr als 70 % des Arbeitsspeichers braucht (40 % bei sehr hohem Speicherdruck). War das Fenster einmal da, schließt er es nie wegen des Speichers.

### 41. Das Spiel läuft, aber ich finde das Fenster nicht

Vielleicht ist es auf einem anderen Schreibtisch, im Vollbild oder im Dock abgelegt. Such es mit Mission Control (F3 oder ⌃↑) oder über das Spielsymbol im Dock, und schau auch auf den externen Monitor. Das Live-Protokoll im Hauptfenster zeigt, wo das Fenster ist.

### 42. Das Spielfenster ist ganz schwarz oder wirkt eingefroren

Klick auf das Spielfenster, damit es vorn ist. Ist es komplett von anderen Fenstern verdeckt, zeichnet das Spiel nicht mehr. Ändert der Klick nichts und du hörst nur Ton, lies die nächste Frage.

### 43. Es hängt bei der Epilepsie-Warnung (Ton läuft)

macOS nimmt keine Grafikbefehle des Spiels mehr an, Warten hilft also nicht. ([#18](https://github.com/SELCORE/silver-palace-launcher/issues/18))

- Seit 0.4.6 meldet der Launcher das nach 10 bis 40 Sekunden und startet das Spiel einmal neu, wenn es in den ersten 5 Minuten nach dem Start passiert.
- Von Hand: drück **Sofort beenden** und starte neu. Bei manchen ging es nach einem Neustart weiter.
- Passiert es oft, schalte **Grafik > Grafik-Engine > MetalFX-Upscaler (DLSS)** aus, und ebenso **Mit Metal 4 rendern** und **FSR-Frame-Generierung über MetalFX (experimentell)** in **Experimentell > Grafik**, falls du sie eingeschaltet hast.

Die genaue Ursache suchen wir noch.

### 44. Das Spiel beendet sich kurz nach dem Start

- Aktualisier den Launcher auf 0.4.6 oder neuer. Früher konnte Raytracing in den Einstellungen des Spiels an bleiben, obwohl es im Launcher aus war, und das Spiel stürzte binnen einer Minute ab. Das ist behoben.
- Wähl **Schwache Hardware** in **Grafik > Leistungsmodus** und versuch es noch einmal. Läuft es damit, liegt es an einer Grafikeinstellung.
- Hast du etwas in **Erweitert > Umgebungsvariablen** eingetragen, leer das Feld.
- Beendet es sich weiter, melde das Problem direkt danach. Die Daten der letzten Sitzung sind dann dabei.

### 45. Das Spiel ist eingefroren. Wie beende ich es?

Drück das rote **Sofort beenden** im Hauptfenster oder ⌃⌥⌘G. Das beendet das Spiel, den versteckten offiziellen Launcher und alle übrigen Wine-Prozesse dieses Launchers, auch wenn Wine selbst hängt. Andere Apps bleiben unberührt. Nicht gespeicherter Fortschritt kann verloren gehen.

Automatisch geht es mit **Fehlerbehebung > Eingefrorenes Spiel automatisch beenden**. Reagiert das Spiel im Vordergrund länger als 30 Sekunden nicht, wartet der Launcher noch eine Minute und schließt es dann.

### 46. Wine-Prozesse laufen weiter, nachdem ich das Spiel beendet habe

Vielleicht ruht nur der offizielle Launcher im Hintergrund, bereit für den nächsten Start. Dann braucht er kaum CPU. Alles schließen kannst du mit **Sofort beenden** oder über **Erweitert** > Wine > **Werkzeuge** > **Alle Wine-Prozesse beenden**. Wenn du Prozesse einzeln in der Aktivitätsanzeige beendest oder den Launcher sofort beendest, bleiben eher welche übrig.

### 47. Kann ich den offiziellen Launcher überspringen?

Nein. Das Spiel läuft nur, wenn der offizielle Launcher es öffnet. Dieser Launcher startet ihn deshalb versteckt und drückt die Knöpfe für dich. Mit **Erweitert > Spielstart und offizieller Launcher > Offiziellen Launcher beim Öffnen dieses Launchers vorab starten** sucht er vorab nach Updates und wartet, dann startet das Spiel schneller.

### 48. Kann das Spiel gleich starten, wenn ich den Launcher öffne?

Schalte **Allgemein > Spiel beim Öffnen des Launchers starten** ein. Mit **Wenn das Spiel endet** direkt darüber legst du fest, ob der Launcher nach dem Spielen wieder erscheint, sich beendet oder bleibt, wie er ist.

### 49. Beim Öffnen des Nutzerzentrums stürzt das Spiel mit „fatal error“ ab

Die Webseiten im Spiel konnten die GPU unter Wine nicht nutzen. Aktuelle Versionen schalten die GPU für diese Seiten bei jedem Start in der Einstellungsdatei des Spiels (Engine.ini) aus. Aktualisier den Launcher und öffne das Spiel immer über ihn. ([#12](https://github.com/SELCORE/silver-palace-launcher/issues/12))

## Anmeldung und Account

### 50. Beim Anmelden steht „Authentication failed“

Die Anmeldung öffnet sich im Standardbrowser. Bei einer Person schlug sie mit Safari als Standard fehl und klappte nach dem Wechsel zu Chrome. Was in Safari stört, wissen wir noch nicht. ([#7](https://github.com/SELCORE/silver-palace-launcher/issues/7))

- Stell unter **Systemeinstellungen > Schreibtisch & Dock > Standard-Webbrowser** Chrome oder einen anderen Browser ein
- Starte die Anmeldung aus dem Spiel neu

### 51. Das Anmeldefenster ist schwarz

Das passiert mit DX11. Beende das Spiel, stell DirectX in **Grafik > Grafik-Engine** auf **Automatisch** oder DX12 und starte neu. Die DXMT-Engine kann nur DX11, stell also auch die Engine auf D3DMetal.

### 52. Die Anmeldung schlägt mit -21001 fehl oder lädt endlos

Das Spiel erreicht den Konfigurations- oder Anmeldeserver nicht. Das kommt auch unter Windows vor und ist ein Netzwerkproblem.

- Schau, ob `login.elementagames.com` im Browser aufgeht
- Probier ein anderes Netz. Bei jemandem half der Handy-Hotspot
- Probier ein VPN mit Standort Singapur oder Japan
- Nutzt du schon ein VPN, schalte es aus

### 53. Ich möchte einen Proxy nutzen

Trag `host:port` oder `socks5://host:port` in **Erweitert > Umgebungsvariablen > Proxy** ein und drück Return (Beispiel: `127.0.0.1:7890`). Er wird an den offiziellen Launcher, das Spiel und die Anmeldeseiten übergeben, aber wir haben noch nicht geprüft, wer davon ihn wirklich nutzt. Klappt es nicht, ist ein VPN für den ganzen Mac zuverlässiger. Ein leeres Feld schaltet ihn aus.

### 54. Ich muss mich jedes Mal neu anmelden

Einmal nach einem Update oder nach dem Neuaufbau der Windows-Umgebung ist normal. Auch nach dem Ein- oder Ausschalten des arm64-Wine kann es vorkommen. Passiert es jedes Mal, beende das Spiel über sein Menü statt mit **Sofort beenden**. Hilft das nicht, melde das Problem.

### 55. Kann ich schnell zwischen Accounts wechseln?

Es gibt eine experimentelle Funktion. Schalte **Experimentell > Konten > Kontowechsel** ein, dann:

- Meld dich im Spiel an, beende das Spiel und drück **Aktuelle Anmeldung speichern**.
- Wähl später einen Account und drück **Verwenden**. Der Stand vor dem Wechsel bleibt als **Vor dem letzten Wechsel** erhalten.

**Bitte vorher lesen.** Die Funktion kopiert Anmeldedateien und Registry-Werte des Spiels. Wenn der Betreiber etwas dagegen hat, kann dein Account gesperrt werden. Gespeicherte Accounts verlassen diesen Mac nie und stehen nie in Problemberichten. Wechseln kannst du nur zwischen Accounts, die mit derselben Art von Wine gespeichert wurden.

### 56. Kann ich meinen Account von Windows oder vom Handy nutzen?

Du meldest dich mit deinem Account beim Betreiber an. Der Launcher startet die normale Windows-Version, nimm also denselben Account und Server wie unter Windows. Wie Fortschritt zwischen Geräten geteilt wird, entscheidet der Betreiber, schau in die Ankündigungen des Spiels. Dieser Launcher fragt nie nach deinem Passwort und verschickt es nie. Ein Launcher, der danach fragt, ist eine Fälschung.

## Bild und Grafik

### 57. D3DMetal oder DXMT?

Das stellst du in **Grafik > Grafik-Engine > Engine** ein.

- **D3DMetal (Standard, empfohlen)**: von Apple, unterstützt DX11 und DX12 und kann MetalFX nutzen.
- **DXMT**: nur DX11. Praktisch zum Vergleich, wenn D3DMetal Probleme macht. Hat Probleme mit schwarzen Punkten und einem schwarzen Anmeldefenster.

Eine neue Engine gilt ab dem nächsten Start.

### 58. Wie installiere ich D3DMetal?

Drück **Grafik > D3DMetal laden …**, lies Apples Lizenz und stimm zu. Der Launcher lädt und installiert es dann: 4.0 Beta unter macOS 27, sonst 3.0. Er prüft auch die Prüfsumme und Apples Signatur.

Du kannst auch „Evaluation environment for Windows games“ selbst bei Apple laden und das Image mit **Importieren …** hinzufügen. Ohne D3DMetal startet das Spiel mit DXMT.

### 59. D3DMetal 4.0 Beta oder 3.0?

Unter macOS 27 ist 4.0 Beta der Standard. Friert das Bild ein oder startet das Spiel nicht, wechsel in **Grafik > D3DMetal-Version** auf 3.0. Die Version wird geladen und ausgetauscht. Danach werden die Shader neu erstellt, die ersten Male kann es also ruckeln. **Mit Metal 4 rendern** und die experimentellen Bildgenerierungen gehen nur mit 4.0. Wenn blaue Linien flackern, aktualisiere zuerst macOS und probiere 3.0, falls sie bleiben.

### 60. DirectX: Automatisch, DX11 oder DX12?

Lass es auf **Automatisch**. Mit DX11 kann das Anmeldefenster im Spiel schwarz werden, nimm es also nur mit gutem Grund. Mit der DXMT-Engine muss es DX11 sein.

### 61. Was ist MetalFX (DLSS) und wie schalte ich es ein?

Das Spiel rendert in niedrigerer Auflösung und Apples Technik rechnet das Bild hoch, das bringt mehr FPS.

- Schalte **Grafik > Grafik-Engine > MetalFX-Upscaler (DLSS)** ein und starte das Spiel neu. Bei Neuinstallationen ist es aus.
- Wähl in den Grafikeinstellungen des Spiels bei der Kantenglättung DLSS.

Jemand meldete nach etwa 15 Minuten mit sehr hohen Einstellungen (4K Ultra) ein eingefrorenes Bild. Passiert dir das, schalte MetalFX aus und wähl im Spiel TSR oder FSR.

### 62. Die FPS sind niedrig. Wie bekomme ich mehr?

Eins nach dem anderen, das Wirksamste zuerst.

- Spiel noch ein paarmal. Am Anfang werden Shader erstellt, das bremst.
- Schalte **Grafik > Anzeige > Retina-Auflösung (schärfer, aber aufwendiger)** aus
- Nutz im Spiel einen Upscaler (DLSS, TSR, FSR) mit Qualität „Ausgewogen“ oder „Leistung“
- Drück **Ausgewogen** oder **Leise** in **Grafik > Leistungsmodus**
- Senk im Spiel volumetrischen Nebel, Beleuchtung und Schatten
- Schließ das Netzteil an, schalte den Stromsparmodus aus und schließ schwere Apps wie Browser

### 63. Was ändern die Knöpfe für Leise, Ausgewogen und Leistung?

Die ersten drei ändern nur das FPS-Limit und die Qualitätsstufe in der Einstellungsdatei des Spiels. Auflösung, Kantenglättung und Bildgenerierung bleiben gleich. **Schwache Hardware** schaltet auch aufwendige Funktionen wie MetalFX und Raytracing aus.

- **Leise**: 60 FPS, niedrige Qualität. Schont Lüfter und Akku.
- **Ausgewogen**: 60 FPS, mittlere Qualität. Beim Start im Akkubetrieb gilt ‚Leise‘.
- **Leistung**: 120 FPS, hohe Qualität. Beim Start im Akkubetrieb gilt ‚Leise‘.
- **Schwache Hardware**: 60 FPS, niedrige Qualität. Aufwendige Funktionen aus, dazu das Low-Spec-Wine.

Sind die Knöpfe grau, läuft das Spiel gerade. Beende es und drück noch einmal. Wurde das Spiel noch nie gestartet, gilt die Grafik ab dem zweiten Start. Deine alten Spieleinstellungen werden gesichert, mit **Zurücksetzen** darunter holst du sie zurück. Hast du einzeln etwas geändert und es passt keiner der vier Modi, leuchtet kein Knopf und die Zeile darunter sagt, was anders ist.

### 64. Wie sehe ich die FPS?

Schalte **Grafik > Anzeige > Metal HUD (zeigt FPS und GPU-Zeit)** ein und starte das Spiel neu. In einer Bildschirmecke siehst du dann FPS und GPU-Zeit. Auch ohne das zeigt der Launcher im Hauptfenster die durchschnittlichen FPS deiner letzten Sitzung.

### 65. Die FPS bleiben bei 48 oder 60

- Prüf im Spiel FPS-Limit und V-Sync. **Leise** und **Ausgewogen** begrenzen auf 60.
- Auf einem 60-Hz-Bildschirm sind höchstens 60 normal.
- Bleibt DXMT auf einem 144-Hz-Monitor bei 48 FPS, wähl in **Grafik > Anzeige > Bildwiederholrate des Monitors** den echten Wert.

### 66. Kann ich die FPS in DX11 begrenzen?

Wähl in **Grafik > Anzeige > DX11-Framelimit** 30, 40, 60, 90, 120 oder **An Bildschirm anpassen**. „An Bildschirm anpassen“ teilt die Bildwiederholrate gleichmäßig: 60 bei 120 Hz, 72 bei 144 Hz. Das wird nur mit DXMT (und dem arm64-Wine) angezeigt. Mit D3DMetal nimm das FPS-Limit im Spiel.

### 67. Die ersten Male ruckelt es stark

Die Grafik-Engine baut ihren Shader-Cache auf. Am meisten ruckelt es, wenn du ein Gebiet oder einen Gegner zum ersten Mal siehst, und nach ein paar Sitzungen wird es besser. Der Cache übersteht eine Neuinstallation von Launcher oder Wine, wird aber nach einem Wechsel von macOS oder D3DMetal eventuell neu erstellt.

### 68. Kann ich den Shader-Cache sichern oder umziehen?

Ja, in **Speicher > Shader-Cache**.

- **Sichern**: behält die letzten 2 Sicherungen im Launcher. Zurück geht es mit **Sicherung wiederherstellen**.
- **Exportieren…** / **Importieren …**: auf einen anderen Mac umziehen. Wird nur genutzt, wenn GPU-Generation und D3DMetal-Version gleich sind.
- **Löschen…**: probier das bei Bildfehlern. Die nächsten Male ruckelt es dann wieder.

Das geht nur, wenn das Spiel geschlossen ist. Importier keine Cache-Dateien von Fremden.

### 69. Das Bild ist ausgewaschen (zu hell und gräulich)

Die HDR-Ausgabe des Spiels ist an. Der Launcher schaltet HDR bei jedem Start aus, also beende das Spiel und öffne es über den Launcher. Schalte HDR im Spiel nicht ein. Bleibt es so, stell die Engine auf D3DMetal.

### 70. Schwarze Punkte oder Löcher in Bäumen, Haaren oder Säulen

Ein bekanntes DXMT-Problem. Stell **Grafik > Grafik-Engine > Engine** auf D3DMetal und DirectX auf **Automatisch**. ([#10](https://github.com/SELCORE/silver-palace-launcher/issues/10))

### 71. Das Spiel friert komplett ein (GPU-Hänger)

Alle GPU-Hänger, die wir auf dem Mac des Entwicklers erwischt haben, traten mit eingeschaltetem Metal 4 auf. Jetzt ist es standardmäßig aus.

- Schalte **Experimentell > Grafik > Mit Metal 4 rendern** aus
- Schalte **MetalFX-Upscaler (DLSS)** aus und wähl im Spiel TSR oder FSR
- Stell volumetrischen Nebel und Beleuchtung auf mittel
- Nutzt du D3DMetal 4.0 Beta, probier 3.0

Ist es eingefroren, hilft Warten nicht. Nimm **Sofort beenden**.

### 72. Zwischensequenzen hängen oder das Bild ist kaputt

Wähl zuerst **Schwache Hardware** in **Grafik > Leistungsmodus**. Ein Klick schaltet Metal 4, MetalFX, Raytracing und FSR-Bildgenerierung aus, senkt den Grafikspeicher, stellt die Spielgrafik wie bei **Leise** ein und nutzt das schlanke Wine. Mit **Zurück zu den Einstellungen vor ‚Schwache Hardware‘** kommen deine alten Einstellungen zurück.

Hilft es, schalte alles einzeln wieder ein, dann findest du die Ursache.

Flackern helle blaue Linien im Bild? Aktualisiere zuerst macOS (**Systemeinstellungen > Allgemein > Softwareupdate**). Sind sie noch da, stell **Grafik > D3DMetal-Version** auf 3.0. Gemeldet wurde das von einem M6-Mac mit der 4.0 Beta: Mit 3.0 waren sie weg, und nach einem macOS-Update auch mit 4.0.

### 73. Der Text ist winzig oder das Bild unscharf

Schalte **Grafik > Anzeige > Retina-Auflösung (schärfer, aber aufwendiger)** ein und starte das Spiel neu. Das sind viel mehr Pixel und viel mehr Last, nutz also auch den Upscaler im Spiel. Auch eine zu niedrige Upscaler-Qualität macht das Bild unscharf.

### 74. Auf einem 4K-Monitor rendert das Spiel in 8K

Schalte **Retina-Auflösung (schärfer, aber aufwendiger)** aus. Bei macOS-Skalierung 1x (4K direkt mit 3840x2160) schaltet es sich von selbst aus. ([#8](https://github.com/SELCORE/silver-palace-launcher/issues/8))

### 75. Die Notch des MacBooks verdeckt den oberen Rand

Das Vollbild nutzt auch den Bereich neben der Notch. Schalte in den Einstellungen **Grafik > Anzeige > Spiel unterhalb der Notch anzeigen** ein und starte das Spiel neu. Die Streifen neben der Notch bleiben beim Spielen schwarz, nach dem Spiel ist der Bildschirm wieder normal. Den Schalter siehst du nur auf Macs mit Notch.

### 76. Kann ich Raytracing nutzen?

Es gibt **Experimentell > Grafik > Raytracing** als Experiment, aber wir raten davon ab. Das Spiel zeigt die Option nur auf starken NVIDIA-Karten, deshalb gibt der Launcher deinen Mac als RTX 5090 aus. Die FPS sinken stark, und wenn der Anti-Cheat etwas dagegen hat, kann dein Account gesperrt werden. Geht nur mit D3DMetal.

### 77. Kann ich die Bildgenerierung nutzen?

Es gibt **Experimentell > Grafik > FSR-Frame-Generierung über MetalFX (experimentell)** als Experiment. Es braucht D3DMetal 4 und den MetalFX-Upscaler. Auf dem M5 Pro des Entwicklers stiegen die angezeigten Bilder in der Welt von 79 auf etwa 97, die wirklich gerenderten fielen aber auf etwa 49. Es sieht flüssiger aus, reagiert aber nicht schneller.

Im Spiel wird eine Datei des Launchers statt der von AMD signierten genutzt, es besteht also ein Bann-Risiko. Solange es an ist, ist das FPS-Limit im Spiel gesperrt, begrenz deshalb mit **Bildratenlimit der Frame-Generierung**.

## Controller, Eingabe und Ton

### 78. Welche Controller funktionieren?

Der DualSense funktioniert im Spiel nachweislich. Das Spiel sieht jeden Controller als Xbox-Controller. Verbinde ihn zuerst per Bluetooth oder USB mit dem Mac und starte dann das Spiel. Andere Controller gehen vielleicht auch, wir haben nicht alle getestet. Sag uns, welche klappen und welche nicht.

### 79. Der Controller wird nicht erkannt oder die Tasten stimmen nicht

- Prüf die Verbindung unter **Systemeinstellungen > Bluetooth**, trenn sie und verbinde neu
- Beende das Spiel und starte es mit verbundenem Controller neu
- Prüf unter **Erweitert** > Wine, ob Silver Wine sp17 oder neuer ist
- Schalte **Spiel > Controller > Controller-Kompatibilität (über SDL lesen)** ein und starte das Spiel neu
- Beende Programme zur Tastenbelegung und Steam

### 80. Ich habe einen DualSense, sehe aber Xbox-Tasten (Y A X)

Wähl PlayStation in **Spiel > Controller > Tastensymbole**, dann siehst du ✕ ○ □ △. Das ändert sich, während das Spiel geschlossen ist, und die Tasten machen weiterhin dasselbe.

### 81. Die Hinweise springen ständig zwischen Tastatur und Controller

In älteren Silver-Wine-Versionen lag das an winzigen Stick-Bewegungen, behoben in sp11. Prüf deine Version unter **Erweitert** > Wine. Passiert es mit der neuesten noch, schau, ob du Maus oder Trackpad berührst oder ein Stick driftet.

### 82. Koreanisch, Japanisch oder Chinesisch ist im Chat kaputt oder unsichtbar

Lass **Spiel > Eingabe > Texteingabe im Spiel korrigieren (Koreanisch, Japanisch, Chinesisch)** an. Text, den du gerade tippst, bleibt eventuell unsichtbar, bis du die Leertaste drückst. Das Problem ist bekannt. Damit das letzte Zeichen nicht fehlt, drück vor Enter einmal die Leertaste.

Mit dem arm64-Wine funktioniert die koreanische Eingabe im Chat noch nicht richtig.

### 83. WASD geht nicht, wenn die Eingabequelle nicht Englisch ist

Das normale Silver Wine und das arm64-Wine (ab 0.4.4) sind so gebaut, dass WASD mit jeder Eingabequelle ankommt. Geht es nicht, prüf, ob Launcher und Wine aktuell sind, und stell den Mac vorerst auf eine englische Eingabequelle. Passiert es trotz neuester Version, sag uns, welche Eingabequelle du nutzt.

### 84. Ich möchte die Befehlstaste als Strg nutzen

**Spiel > Eingabe > Linke Befehlstaste als Strg verwenden** macht die linke ⌘ im Spiel zur Strg-Taste von Windows. Standardmäßig an, schalte es aus, wenn es dich stört.

### 85. Der Mac-Zeiger bleibt beim Spielen sichtbar

Manchmal verschwindet ein Zeiger aus einem Menü nicht. Daran arbeiten wir noch. Meist blieb er, nachdem beim Spielen mit Controller Maus oder Trackpad berührt wurde, und verschwand nach einer weiteren kleinen Mausbewegung. Berührt er den unteren Bildschirmrand, kann er auch wegen des Docks erscheinen.

### 86. Aktive Ecken lösen im Vollbild aus

Behoben in Silver Wine sp14. Prüf deine Version unter **Erweitert** > Wine. Passiert es noch, schalte sie vorerst unter **Systemeinstellungen > Schreibtisch & Dock > Aktive Ecken** aus. ([#14](https://github.com/SELCORE/silver-palace-launcher/issues/14))

### 87. Der Ton knackt oder setzt aus

Das Knacken beim Start und nach etwa 3 Minuten ist seit Silver Wine sp14 behoben. Falls es noch auftritt:

- Schau, ob es nur bei starken FPS-Einbrüchen passiert. Dann senk die Grafik
- Vergleich Bluetooth-Kopfhörer mit den Mac-Lautsprechern oder einem Kabel
- Beende andere Audio-Software (virtuelle Audiogeräte, Aufnahme-Apps)

### 88. Es gibt gar keinen Ton

- Prüf die Lautstärke des Macs und das Gerät unter **Systemeinstellungen > Ton > Ausgabe**
- Hast du die Kopfhörer erst nach dem Spielstart verbunden, starte das Spiel neu
- Prüf im Spiel die Gesamt- und die Stimmenlautstärke

Haben andere Apps Ton und nur das Spiel nicht, melde das Problem.

### 89. Wie mache ich einen Screenshot?

Drück ⌘⇧9, während das Spiel vorn ist. Nur das Spielfenster wird aufgenommen und in deinem Benutzerordner unter **Bilder > Silver Palace** gespeichert. Beim ersten Mal wird nach der Erlaubnis zur Bildschirmaufnahme gefragt. Hast du abgelehnt, schalte den Launcher unter **Systemeinstellungen > Datenschutz & Sicherheit > Bildschirm- & Systemaudioaufnahme** ein und öffne ihn neu. ⌘⇧4 von macOS geht auch.

### 90. Ich möchte die Kurzbefehle ausschalten

Wenn du **Allgemein > Tastenkürzel verwenden** ausschaltest, sind ⌘⇧9 (Screenshot) und ⌃⌥⌘G (sofort beenden) beide aus. Praktisch, wenn sie mit einer anderen App kollidieren. Über das Symbol in der Menüleiste geht beides weiterhin.

## Sprache

### 91. Wie ändere ich die Sprache des Launchers?

Wähl eine von 12 Sprachen in **Allgemein > Sprache des Launchers**. Der Launcher öffnet sich neu, um sie zu übernehmen. Klingt eine Übersetzung komisch, sag es uns auf Discord oder GitHub.

### 92. Wie ändere ich die Textsprache des Spiels?

Ist **Allgemein > Spielsprache mitändern** an, folgt der Spieltext der Sprache des Launchers. Für eine andere Sprache schalte es aus und ändere sie in den Einstellungen des Spiels. Bleibt es an, stellt der nächste Start wieder die Sprache des Launchers ein. Die Sprachausgabe bleibt gleich.

### 93. Das Spiel erscheint in der falschen Sprache

Russisch, Französisch, Deutsch, Thai, Spanisch, Portugiesisch und Indonesisch wurden früher verwechselt. Behoben in 0.4.7, also aktualisier und drück noch einmal **Spielen**. Stimmt es immer noch nicht, sag uns, welche Sprache du gewählt und welche du bekommen hast. Vorerst kannst du **Spielsprache mitändern** ausschalten und sie im Spiel wählen.

### 94. Wie ändere ich die Sprache der Stimmen?

In den Einstellungen des Spiels. Der Launcher ändert die Stimmen nicht. Wählst du eine neue Sprache, lädt das Spiel vielleicht weitere Sprachdateien.

## Leistung, Wärme und Speicher

### 95. Die Lüfter sind laut und der Mac wird heiß

Das ist normal, wenn das Spiel die ganze GPU nutzt, aber du kannst es stark senken. Auf dem Mac des Entwicklers wurden die Lüfter leise, nachdem die FPS auf 60 begrenzt, die Bildgenerierung aus und der Energiemodus auf „Automatisch“ war.

- Drück **Leise** in **Grafik > Leistungsmodus** oder stell das FPS-Limit im Spiel auf 60
- Stell unter **Systemeinstellungen > Batterie** den Energiemodus von hoher Leistung auf „Automatisch“
- Lass **Erweitert > Spielstart und offizieller Launcher > Offiziellen Launcher beenden, sobald das Spielfenster offen ist** an. Sonst belegt der offizielle Launcher dauernd einen CPU-Kern

### 96. Ich möchte mit Akku länger spielen

Schalte **Grafik > Leistungsmodus > Im Akkubetrieb ‚Leise‘ verwenden** ein. Ein Start mit Akku stellt auf 60 FPS und niedrige Qualität um, ein Start am Netzteil holt deine Einstellungen zurück. Ziehst du mitten im Spiel den Stecker, ändert sich nicht sofort etwas. Auch ein dunklerer Bildschirm hilft.

### 97. 16 GB Speicher oder weniger, und es ruckelt oder stürzt ab

- Schließ Browser, Discord und andere Apps
- Schalte **Grafik > Grafikspeicher auf 16-GB-Macs verringern** ein. Dem Spiel wird dann nur die Hälfte des Mac-Speichers als Grafikspeicher gemeldet. Wird nur auf Macs mit 16 GB oder weniger angezeigt und gilt nur für D3DMetal
- Senk im Spiel die Texturqualität
- Schalte **Retina-Auflösung (schärfer, aber aufwendiger)** aus

Alles auf einmal geht mit **Schwache Hardware** in **Grafik > Leistungsmodus**.

### 98. Je länger ich spiele, desto langsamer wird es

- Vielleicht drosselt der Mac wegen der Wärme, besonders ein MacBook Air ohne Lüfter. Wechsel auf **Leise** und vergleich.
- Vielleicht fehlt Speicher und der Mac weicht auf die Platte aus. Ist der Speicherdruck in der Aktivitätsanzeige gelb oder rot, schließ andere Apps.
- Schau, ob ein Neustart des Spiels hilft

Berichte enthalten Speicher, CPU und FPS pro Minute der letzten Sitzung. Ein Bericht direkt nach dem Langsamwerden hilft also sehr.

### 99. Was ist am schlanken Wine anders?

Es lässt Teile weg, die das Spiel kaum nutzt. Du wählst es unter **Grafik > Leistungsmodus > Einzeln wählen > Wine-Art**. Der Download hat etwa 56 MB (das normale etwa 295 MB) und es spart rund 1 GB Platz. Mehr FPS bringt es nicht. Macht es Probleme, wechsel jederzeit zurück auf **Standard**. Spiel und Anmeldung bleiben.

### 100. Soll ich den Spielmodus von macOS nutzen?

Der Spielmodus gibt dem Spiel Vorrang bei CPU und GPU und senkt die Verzögerung von Controller und AirPods. macOS erkennt Wine-Spiele oft nicht, deshalb schaltet **Erweitert > Spielstart und offizieller Launcher > macOS-Spielmodus beim Spielen einschalten** ihn nur ein, während du spielst. Der Schalter erscheint nur, wenn Xcode installiert ist. Nötig ist er nicht.

### 101. Nach dem Beenden des Spiels bleibt der ganze Mac langsam

Hast du den Schalter für den Spielmodus genutzt, ist der Modus vielleicht noch an. Dann laufen alle Apps, die nicht vorn sind, langsamer. Seit 0.4.8 prüft der Launcher, ob er wirklich zurückgesetzt wurde, und versucht es sonst jede Minute neu, solange der Launcher offen ist. Aktualisier und lass den Launcher eine Weile offen. Hast du den Schalter nie genutzt, beende übrige Prozesse mit **Sofort beenden**.

### 102. Ich möchte Speicherplatz freimachen

Unter **Speicher > Aufräumen** kannst du Protokolle, temporäre Dateien und alte Wine-Versionen löschen. Spiel und Einstellungen werden nicht gelöscht. Beende vorher Spiel und offiziellen Launcher.

Damit sich keine Protokolle ansammeln, leg in **Speicher > Protokolle und Problemberichte automatisch löschen** fest, wie lange und wie groß sie sein dürfen. Standardmäßig ist das aus.

## Wine und erweiterte Einstellungen

### 103. Was macht „Automatisch reparieren“? Löscht es mein Spiel?

Dein Spiel wird nicht gelöscht. **Fehlerbehebung > Automatisch reparieren** beendet übrige Wine-Prozesse, installiert Wine neu, falls es kaputt ist, und stellt die Windows-Einstellungen und Grafikdateien wieder her. Während das Spiel läuft oder lädt, geht das nicht. Wenn etwas nicht stimmt, kannst du diesen Knopf bedenkenlos zuerst drücken.

### 104. Was macht „Nur prüfen“?

**Fehlerbehebung > Nur prüfen** prüft Wine, die Windows-Umgebung, Rosetta, macOS, Speicher, Grafik-Engine, Ort des Spiels, freien Platz und Internet. Es schaut nur und ändert nichts. Was sich beheben lässt, bekommt einen Knopf daneben.

### 105. Wie installiere ich Wine neu?

Beende das Spiel und den offiziellen Launcher, dann drück **Erweitert** > Wine > **Silver Wine neu installieren**. Spiel, Anmeldung und Shader-Cache bleiben. **Automatisch reparieren** geht schneller, probier das zuerst.

### 106. Kann ich ein anderes Wine oder CrossOver nutzen?

Dafür gibt es keine Einstellung. Der Launcher nutzt nur Silver Wine, das für Silver Palace gebaut wurde. Darin stecken Korrekturen für Eingabe, Ton, externe Platten und Anti-Cheat. Mit einem anderen Wine kämen die Probleme auf dieser Seite vielleicht zurück.

### 107. Was ist das arm64-Wine? Ist es schneller?

**Experimentell > Wine > arm64-Wine (ohne Rosetta)** ist eine Testversion, die Wine und Grafik ohne Rosetta ausführt. Im Moment empfehlen wir das normale Wine.

- Braucht macOS 27 oder neuer.
- Statt D3DMetal zeichnet etwas anderes. MetalFX geht nur, wenn du DX11 wählst.
- Beim ersten Start kann die Vorbereitung der Shader sehr lange dauern, und es ruckelt dabei stark.
- Es besteht ein Bann-Risiko, weil wir nicht wissen, wie der Anti-Cheat es sieht.

Ausgeschaltet kommt das normale Wine zurück.

### 108. Was ist die tpshell-Behandlung? Brauche ich sie?

Sie liefert Ersatz für zwei Windows-Funktionen, nach denen die Schutzhülle des Spiels sucht (**Experimentell > Anti-Cheat**). Startet das Spiel normal, lass sie in Ruhe. Hält der Anti-Cheat das für Manipulation, kann dein Account gesperrt werden. Bei Neuinstallationen ist sie aus, bei älteren Installationen vielleicht an.

### 109. Ich möchte Umgebungsvariablen setzen

Trag `NAME=value` in **Erweitert > Umgebungsvariablen** ein, durch Leerzeichen getrennt, und drück Return (Beispiel: `MTL_HUD_ENABLED=1`). Ab dem nächsten Start bekommen Wine, der offizielle Launcher und das Spiel sie. In **Vorschlag einfügen** gibt es fertige Werte.

Namen, die Wine zum Starten braucht, wie DYLD_*, WINEPREFIX und PATH, sind gesperrt. Startet das Spiel nicht mehr, leer zuerst dieses Feld. Trag keine Werte aus dem Internet ein, die du nicht verstehst.

### 110. Wie deinstalliere ich den Launcher?

Legst du nur die App in den Papierkorb, bleiben Spiel und Wine auf der Platte. Nimm **Erweitert > Launcher deinstallieren …**.

- **Entfernen, Spiel behalten**: nach einer Neuinstallation spielst du einfach weiter. Gespeicherte Accounts, Launcher-Einstellungen und Shader-Sicherungen werden gelöscht.
- **Alles entfernen, auch das Spiel**: löscht den ganzen Datenordner. Das lässt sich nicht rückgängig machen.

Screenshots bleiben im Ordner „Bilder“. Dein Spielstand liegt auf den Servern des Spiels.

## Den Launcher benutzen

### 111. Ich habe das Fenster geschlossen, aber der Launcher läuft weiter

Er ist in der Menüleiste. Dort siehst du Status und Spielzeit, startest das Spiel, machst Screenshots, beendest sofort und meldest Probleme. Ganz beenden: Symbol anklicken und **Launcher beenden** wählen. Soll das Schließen des Fensters den Launcher beenden, schalte **Allgemein > Symbol in der Menüleiste anzeigen** aus.

### 112. Das Launcher-Fenster verschwindet, wenn das Spiel startet

Es legt sich ins Dock, damit es nicht stört, und kommt nach dem Spiel zurück. In **Allgemein > Wenn das Spiel endet** kannst du **Launcher beenden** oder **Nichts tun** wählen. Mit der letzten Option bleibt das Fenster auch beim Spielstart da.

### 113. Wie werden Spielzeit und durchschnittliche FPS gemessen?

Spielzeit ist die Zeit, die du mit diesem Launcher gespielt hast. Sie wird nur auf diesem Mac gespeichert, Windows oder andere Macs zählen nicht. Die durchschnittlichen FPS zählen nur, solange das Spielfenster vorn ist, ohne Titel und Anmeldung. Für Live-FPS schalte **Grafik > Anzeige > Metal HUD (zeigt FPS und GPU-Zeit)** ein.

### 114. Kann der Hintergrund ein Video sein?

Schalte **Allgemein > Video der offiziellen Website als Hintergrund** ein. Das Video wird einmal von der offiziellen Seite geladen, auf diesem Mac gespeichert und pausiert, während du spielst. Schaltest du es aus, kommt das Bild aus dem offiziellen Launcher zurück.

## Melden und Hilfe

### 115. Wie melde ich ein Problem?

- Drück **Fehlerbehebung > Problem melden …** direkt, nachdem es passiert ist.
- Wähl die Art des Problems und schreib in einer beliebigen Sprache, was passiert ist.
- Drück **Issue auf GitHub öffnen**, dann öffnet sich eine ausgefüllte Seite. Lies sie durch und schick sie ab.
- Ist der Bericht zu lang, erscheint eine Datei im Finder. Zieh sie in das Feld für den Launcher-Bericht ganz unten auf der Seite.

Schreib nicht nur „geht nicht“. Etwas wie „gestern ging es, seit dem Update hängt es bei der Warnung“, also wann, wo und was du getan hast, macht alles viel schneller.

### 116. Ich habe keinen GitHub-Account

Frag im [Discord](https://discord.gg/y9mxJv2ctT). Schreib Mac-Modell, macOS-Version, Launcher-Version, den genauen Text auf dem Bildschirm und was du schon probiert hast. Du kannst den Bericht auch mit **Kopieren** im Berichtsfenster kopieren. Lies ihn vor dem Posten einmal durch.

### 117. Stehen persönliche Daten im Bericht?

E-Mail-Adressen, dein Benutzername, der Pfad deines Benutzerordners und Start-Token werden unkenntlich gemacht, und gespeicherte Accounts sind nie dabei. Enthalten sind Mac-Modell, macOS, Einstellungen, neueste Protokolle und Leistungsdaten. GitHub-Issues sind öffentlich, lies den Bericht also vor dem Abschicken und schreib niemals Passwörter oder Account-Daten hinein. Bis du ihn abschickst, wird nichts hochgeladen.

### 118. Wann nutze ich das Diagnoseprotokoll?

Nur wenn das Spiel nicht startet und du nicht weißt warum, oder wenn wir darum bitten. Schalte **Fehlerbehebung > Diagnoseprotokoll (macht das Spiel langsamer)** ein, starte das Spiel einmal, damit das Problem auftritt, und schick dann einen Bericht. Es macht das Spiel langsamer und die Protokolle groß, schalte es danach also aus.

### 119. Wo sind die Protokolle?

Öffne **Protokoll** im Hauptfenster für die neuesten Einträge, **Protokollordner** darin zeigt dir die Dateien. Stell keine rohen Protokolldateien öffentlich ein. **Problem melden …** macht persönliche Daten unkenntlich und ist sicherer.

### 120. Kostet es etwas? Wie kann ich helfen?

Es ist kostenlos. Wer es verkauft, betrügt dich. Am meisten hilfst du, wenn du mit **Läuft: Ergebnisse meines Macs teilen** mitteilst, wie es läuft, genaue Berichte schickst oder Übersetzungen verbesserst. Wie das geht, steht in [CONTRIBUTING](../CONTRIBUTING.md).

### 121. Keine Ahnung, repariert es einfach

Ehrlich, dann spiel auf einem Windows-PC. Das hier ist ein inoffizieller Mac-Launcher ohne offiziellen Support, der ein Windows-Spiel mit Wine ausführt. Probleme gehören dazu. Um sie zu beheben, müssen wir wissen, was passiert ist, und du musst **Fehlerbehebung > Problem melden …** schicken. Ist dir auch das zu viel, ist Windows viel einfacher und die richtige Wahl.

## Immer noch nicht gelöst?

- Schick einen Bericht über **Fehlerbehebung > Problem melden …** (jede Sprache ist okay).
- Frag in der [Discord-Community](https://discord.gg/y9mxJv2ctT).
- Bekannte Probleme und andere Berichte: [GitHub Issues](https://github.com/SELCORE/silver-palace-launcher/issues).
