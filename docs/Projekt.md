# Warum ich jedes archivierte Foto zweimal übertrage

Ich wollte eigentlich nur ein paar Screenshots loswerden. Am Ende hatte ich eine iPhone-App gebaut und meinem Mac mini einen Nebenjob gegeben.

## Ein Wisch ist schnell passiert

In meiner Mediathek wohnen Urlaubsfotos neben Parkscheinen, Paketnummern und Screenshots von Fehlermeldungen. Was davon in einem Jahr noch wichtig ist, weiß ich meistens selbst am besten. Nur das Aussortieren schiebe ich gerne auf.

In SwipeClean nehme ich mir einen Monat vor. Nach rechts behalte ich ein Bild, nach links merke ich es zum Löschen vor. Nach oben kommt es auf die Liste für OneDrive. Wenn der Daumen schneller war als der Kopf, gehe ich einen Schritt zurück.

## Der teuerste Fehler wäre ein fehlendes Original

Beim Archivieren wollte ich eine konkrete Frage beantworten. Bekomme ich von OneDrive exakt die Datei zurück, die ich gerade hochgeladen habe?

Dafür berechnet die App auf dem iPhone eine SHA-256-Prüfsumme, lädt die Datei hoch und liest die Kopie wieder aus OneDrive. Erst wenn beide Prüfsummen übereinstimmen, gibt SwipeClean die Aufnahme für die Löschliste frei. Bei einem Live Photo muss das auch für den Videoteil klappen.

Der Preis dafür ist ein zweiter Transfer. Deshalb läuft der Archiv-Upload über WLAN. Und die Prüfung hat eine Grenze. Sie bestätigt den Inhalt der Datei zu diesem Zeitpunkt. Ob ich die Aufnahme später mitsamt Alben und Bearbeitungen wiederherstellen kann, ist eine andere Frage. Seit Version 1.2 kann SwipeClean die beiden Teile neu ausgelagerter, unbearbeiteter Live Photos beim Import wieder zusammenfügen. Ältere Archivdateien lassen sich einzeln importieren.

## Der Nebenjob für den Mac mini

Ein alter Einkaufszettel in Apple Notizen ist im Grunde das gleiche Problem wie eine abgelaufene Bordkarte. An meine Notizen komme ich aus einer iPhone-App allerdings nicht so heran wie an die Fotomediathek.

Deshalb gibt es einen kleinen Helfer für macOS. Nach dem Koppeln kann ich auf dem iPhone alte Notizen sichten und Newsletter nach Absender gruppieren. Der Mac sucht in Apple Mail unter anderem nach dem Feld `List-Unsubscribe`. Ich prüfe das Ziel, bevor ich einen Link öffne. Eine Notiz zu löschen muss ich zusätzlich am Mac bestätigen.

## Selbst ausprobieren

SwipeClean ist ein Projekt zum Selbstbauen. Für die erste Runde reichen Xcode, ein iPhone ab iOS 17 und ein paar Testfotos. OneDrive, Paperless-ngx und die KI-Funktionen kannst du später einzeln einrichten.

[Zurück zur Projektübersicht](../README.md) · [Beitrag mit Bildergalerie im Blog lesen](https://me.philiplorenz.com/projekte/swipeclean)
