![SwipeClean – Ein Foto. Ein Wisch. Deine Entscheidung.](assets/swipeclean.png)

**Wieso liegt die Bordkarte vom letzten Sommer noch zwischen den Urlaubsfotos?** Ich wollte beim Aufräumen weniger durch Menüs tippen. Also habe ich SwipeClean gebaut. Die App zeigt dir eine Aufnahme nach der anderen und merkt sich, wo du aufgehört hast.

[Auf dem iPhone installieren](docs/Anleitung.md#auf-dem-iphone-installieren) · [OneDrive einrichten](docs/Anleitung.md#onedrive-für-private-microsoft-konten) · [Wie die App entstanden ist](https://me.philiplorenz.com/projekte/swipeclean)

## Was lohnt sich heute?

<img src="docs/heute.png" width="220" align="right" alt="Heute im iPhone-Simulator mit sechs Archivvorschlägen aus Beispieldaten">

Du hast zuletzt fast alle Screenshots archiviert? Der **persönliche KI-Cleaner** lernt aus deinen Entscheidungen und schlägt dir passende Aufnahmen vor. Du prüfst jedes Bild selbst.

- **Suche** findet Motive wie „Hund am Strand“ lokal auf dem iPhone. Starte dafür einmal die Indexierung.
- **Dokumenten-Inbox** sortiert erkannte Belege nach Kategorie und Bearbeitungsstand. Auf Wunsch sendest du ein PDF an Paperless.
- **Videos verkleinern** zeigt vor dem Speichern, wie viel kleiner die Kopie wird. Das Original bleibt erhalten.
- **Cleanup Wrapped** zählt deine Aktionen pro Monat und Jahr.
- **Backup-Dashboard** zeigt den Stand der App-Sicherung und der OneDrive-Prüfung getrennt.

[Die sechs Funktionen ausprobieren](docs/Anleitung.md#heute-suche-und-mehr)

<br clear="right">

## Was kann diese Woche weg?

Ein langes Video ansehen, nur um herauszufinden, was darin passiert? **Highlights** zeigt dir eine Reihe von Szenen. Tippe auf eine davon und das Video startet an dieser Stelle.

In der **Vorschlags-Inbox** findest du alte Bildschirmvideos, mögliche WhatsApp-Medien und Empfehlungen aus deinen eigenen Entscheidungen. Favoriten sind geschützt. Der **digitale Frühjahrsputz** fasst die letzten sieben Tage zusammen und bietet dir eine kurze Wochenrunde an.

**Archiv & Sicherheit** zeigt dir, welche bekannten OneDrive-Dateien fehlen, sich verändert haben oder zu einem unvollständigen Live Photo gehören. Auf Wunsch prüft die App die Dateiinhalte per Rückdownload. [Regeln und Prüfungen einrichten](docs/Anleitung.md#regeln-und-vorschläge)

## Weitere Wege zum Aufräumen

- **Zeitreise.** Was hast du heute vor einem Jahr fotografiert? Sortiere den gleichen Kalendertag aus früheren Jahren, sieh deinen Fortschritt im Kalender und lass dich auf Wunsch um 9 Uhr erinnern.
- **Best Shot.** Vergleiche ähnliche Aufnahmen mit gemeinsamem Zoom. Du wählst den Gewinner. Favoriten sind geschützt, die übrigen Bilder kommen erst in die Prüfliste.
- **Speicher-Express.** Wähle 1, 5, 10 GB oder ein eigenes Ziel. Lagere ausgewählte Originale in OneDrive aus und hole sie im Archiv einzeln zurück. [So funktioniert der Rückweg](docs/Anleitung.md#speicher-express).

## Drei Gesten für die Mediathek

<img src="docs/dashboard.png" width="220" align="right" alt="Das SwipeClean-Dashboard im iPhone-Simulator">

Wähle einen Monat, nur Screenshots oder die größten Videos. Dann entscheidest du Bild für Bild.

| Wischen | Was passiert |
| --- | --- |
| → Rechts | Behalten |
| ← Links | Zum Löschen vormerken |
| ↑ Oben | Für OneDrive vormerken |

**Falsch gewischt?** Mit dem Zurück-Pfeil holst du die letzte Aufnahme wieder in den Stapel. Erst in der Auswahl bestätigst du, was wirklich weg kann.

### Warum das Archiv zweimal Daten überträgt

Nach dem Upload lädt SwipeClean jede Datei zur Kontrolle noch einmal herunter und vergleicht ihre SHA-256-Prüfsumme mit dem Original. Bei Live Photos müssen auch die Videodaten übereinstimmen. Fehlt ein Teil, bleibt die Aufnahme für das Löschen gesperrt.

<br clear="right">

> [!IMPORTANT]
> Bei aktiven iCloud-Fotos löscht du auf allen synchronisierten Geräten. Die Dateiprüfung ersetzt kein Backup deiner Fotos-Mediathek. Neue Express-Kopien lassen sich als Foto, Video oder Live Photo zurückholen. Alben und Bearbeitungsverlauf werden nicht rekonstruiert.

## Kann die Bordkarte weg?

Im Fotostapel taucht das Ticket nach Lissabon auf. Der Scanner erkennt die Bordkarte. Vor dem Löschen kannst du noch einmal durchsehen, was im Archiv landen soll und was weg darf.

| Fotostapel | Texterkennung | Auswahl prüfen |
| :---: | :---: | :---: |
| <a href="docs/screenshots/stapel.png"><img src="docs/screenshots/stapel.png" alt="Bordkarte von Berlin nach Lissabon im Fotostapel" width="244"></a> | <a href="docs/screenshots/scanner.png"><img src="docs/screenshots/scanner.png" alt="Der Scanner erkennt das Ticket auf dem iPhone" width="244"></a> | <a href="docs/screenshots/auswahl.png"><img src="docs/screenshots/auswahl.png" alt="Für OneDrive und zum Löschen vorgemerkte Fotos" width="244"></a> |

Die Aufnahmen stammen aus dem iPhone-Simulator und zeigen Beispieldaten. Ein Klick öffnet das jeweilige Bild in voller Größe.

## Was sonst noch liegen bleibt

- **Screenshots und Belege.** Die lokale Texterkennung hilft beim Finden von Tickets und Rechnungen. Einen Beleg kannst du als PDF an Paperless-ngx schicken.
- **Große Videos.** Sieh dir die größten messbaren Originale zuerst an. Die Statistik trennt Dateigrößen vom freien Gerätespeicher.
- **Kontakte.** Vergleiche [mögliche Dubletten](docs/Anleitung.md#kontakte) als Paar, wähle die Karte, die bleiben soll, und prüfe fehlende Angaben. Löschen erfordert eine eigene Bestätigung.
- **Notizen und Newsletter.** Der [Mac-Helfer](docs/Anleitung.md#mac-für-notizen-und-newsletter) findet alte Notizen und gruppiert Newsletter nach Absender. Du entscheidest, ob du ein Abmeldeziel öffnest.

| Doppelte Notizen | Newsletter nach Absender |
| :---: | :---: |
| <a href="docs/screenshots/notizen.png"><img src="docs/screenshots/notizen.png" alt="Identische Einkaufszettel in der Notizübersicht" width="244"></a> | <a href="docs/screenshots/newsletter.png"><img src="docs/screenshots/newsletter.png" alt="Häufigkeit und Abmeldemöglichkeiten pro Absender" width="244"></a> |

## Selbst bauen

Du brauchst Xcode und ein iPhone mit iOS 17 oder neuer. Der optionale Mac-Helfer läuft ab macOS 14. Das Projekt verwendet SwiftUI und Apples Systemframeworks.

```sh
git clone https://github.com/philiplorenz-code/iphone-cleaner.git
cd iphone-cleaner
open SwipeClean.xcodeproj
```

Wähle in Xcode **SwipeClean** als Ziel, richte [dein eigenes Team und deine Bundle-ID](docs/Anleitung.md#auf-dem-iphone-installieren) ein und starte mit **⌘R**. Für die erste Runde genügen ein paar Testfotos. Nach dem Start erscheint **Heute**. Mit **⌘.** stoppst du den Lauf. Für Beiträge bitte die [lokalen Tests](docs/Anleitung.md#lokale-tests) ausführen und Änderungen an SwiftUI im Simulator prüfen. Der separate [TestFlight-Workflow](.github/workflows/testflight.yml) startet manuell auf `main` und prüft standardmäßig nur die signierte IPA. [Einrichtung und optionaler Upload](docs/TestFlight.md).

## Was bleibt auf dem Gerät?

SwipeClean wertet Bilder auf dem iPhone aus und speichert den Sortierstand lokal. SwipeClean merkt sich [Dateigrößen, Bildmerkmale und Dokumentkategorien](docs/Anleitung.md#lokale-analysen) über Neustarts hinweg. Für OneDrive, Paperless und den Mac-Helfer richtest du die Verbindung selbst ein. Die [optionale KI](docs/Anleitung.md#optionale-ki) ist zunächst ausgeschaltet. Vor jeder Anfrage siehst du den Text, den du an den gewählten Anbieter schickst. Schlüssel gehören in den Geräte-Schlüsselbund.

**Vor einer Neuinstallation** kannst du ein [verschlüsseltes App-Backup in iCloud Drive](docs/Anleitung.md#app-backup-in-icloud-drive) einrichten. Es enthält auch die OneDrive-Anmeldung und gespeicherte API-Schlüssel. Bewahre den Wiederherstellungscode separat auf. Fotos und Videos sicherst du weiterhin unabhängig davon.

[Anleitung und Tests](docs/Anleitung.md) · [Fehler melden](https://github.com/philiplorenz-code/iphone-cleaner/issues) · [Philip Lorenz](https://me.philiplorenz.com)
