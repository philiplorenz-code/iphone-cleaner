![SwipeClean – Ein Foto. Ein Wisch. Deine Entscheidung.](assets/swipeclean.png)

**Wieso liegt die Bordkarte vom letzten Sommer noch zwischen den Urlaubsfotos?** Ich wollte beim Aufräumen weniger durch Menüs tippen. Also habe ich SwipeClean gebaut. Die App zeigt dir eine Aufnahme nach der anderen und merkt sich, wo du aufgehört hast.

[Auf dem iPhone installieren](docs/Anleitung.md#auf-dem-iphone-installieren) · [OneDrive einrichten](docs/Anleitung.md#onedrive-für-private-microsoft-konten) · [Wie die App entstanden ist](https://me.philiplorenz.com/projekte/swipeclean)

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

Nach dem Upload lädt SwipeClean jede Datei über WLAN noch einmal herunter und vergleicht ihre SHA-256-Prüfsumme mit dem Original. Bei Live Photos müssen auch die Videodaten übereinstimmen. Fehlt ein Teil, bleibt die Aufnahme für das Löschen gesperrt.

<br clear="right">

> [!IMPORTANT]
> Bei aktiven iCloud-Fotos löscht du auf allen synchronisierten Geräten. Die Dateiprüfung ersetzt kein Backup deiner Fotos-Mediathek. Aus dem Archiv lassen sich Bilder zurückholen, Live Photos derzeit nur als Standbild.

## Was sonst noch liegen bleibt

- **Screenshots und Belege.** Die lokale Texterkennung hilft beim Finden von Tickets und Rechnungen. Einen Beleg kannst du als PDF an Paperless-ngx schicken.
- **Große Videos.** Sieh dir die größten messbaren Originale zuerst an. Die Statistik trennt Dateigrößen vom freien Gerätespeicher.
- **Kontakte.** Vergleiche Einträge mit derselben Nummer oder E-Mail-Adresse und ergänze fehlende Daten aus einer Signatur.
- **Notizen und Newsletter.** Der [Mac-Helfer](docs/Anleitung.md#mac-für-notizen-und-newsletter) findet alte Notizen und gruppiert Newsletter nach Absender. Du entscheidest, ob du ein Abmeldeziel öffnest.

## Selbst bauen

Du brauchst Xcode und ein iPhone mit iOS 17 oder neuer. Der optionale Mac-Helfer läuft ab macOS 14. Das Projekt verwendet SwiftUI und Apples Systemframeworks.

```sh
git clone https://github.com/philiplorenz-code/iphone-cleaner.git
cd iphone-cleaner
open SwipeClean.xcodeproj
```

Wähle in Xcode **SwipeClean** als Ziel, richte [dein eigenes Team und deine Bundle-ID](docs/Anleitung.md#auf-dem-iphone-installieren) ein und starte mit **⌘R**. Für die erste Runde genügen ein paar Testfotos.

## Was bleibt auf dem Gerät?

Sortierstand und Bilderkennung bleiben lokal. Für OneDrive, Paperless und den Mac-Helfer richtest du die Verbindung selbst ein. Die [optionale KI](docs/Anleitung.md#optionale-ki) ist zunächst ausgeschaltet. Vor jeder Anfrage siehst du den Text, den du an den gewählten Anbieter schickst. Schlüssel gehören in den Geräte-Schlüsselbund.

[Anleitung und Tests](docs/Anleitung.md) · [Fehler melden](https://github.com/philiplorenz-code/iphone-cleaner/issues) · [Philip Lorenz](https://me.philiplorenz.com)
