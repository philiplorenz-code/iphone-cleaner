<img src="SwipeClean/Assets.xcassets/AppIcon.appiconset/Icon.png" width="100" alt="SwipeClean">

# SwipeClean

Mit SwipeClean sortierst du Fotos, Videos und Live Photos direkt auf dem iPhone. Wähle einen Monat oder Medientyp und entscheide Aufnahme für Aufnahme. Die App speichert deinen Fortschritt lokal.

| Geste | Aktion |
| --- | --- |
| Rechts | Aufnahme behalten und beim nächsten Durchgang überspringen |
| Links | Für die Löschliste vormerken |
| Oben | Für das OneDrive-Archiv vormerken |
| Zurück-Pfeil | Letzte Entscheidung rückgängig machen |

## Erste Runde

1. Gib zum Ausprobieren ein paar entbehrliche Fotos frei. Weitere Aufnahmen kannst du später in den iOS-Einstellungen freigeben.
2. Sortiere mit Gesten oder den drei Tasten. Im Menü kannst du behaltene Bilder wieder anzeigen und lokal verfügbare Vorschauen auf Ähnlichkeit und Unschärfe prüfen. Die Analyse liefert nur Hinweise.
3. Öffne **Auswahl prüfen**. Mit **Zurück** entfernst du einzelne Aufnahmen aus der Liste.
4. Kontrolliere vor dem Löschen die Auswahl und bestätige anschließend den iOS-Dialog. Für das Archiv vorgemerkte Aufnahmen werden erst nach erfolgreichem Dateivergleich freigegeben.

> **Bei aktivierten iCloud-Fotos wirkt sich das Löschen auf alle synchronisierten Geräte aus.** Prüfe vor dem ersten größeren Durchgang mit einer Testaufnahme, ob du das Original aus OneDrive wieder öffnen kannst.

## Auf dem iPhone installieren

Du brauchst einen Mac mit Xcode, ein iPhone mit iOS 17 oder neuer und zum Signieren einen Apple-Account. Das Projekt verwendet SwiftUI, PhotoKit, AVKit und CryptoKit ohne externe Swift-Pakete.

1. Klone das Repository. Lege neben `Config.xcconfig` eine lokale Datei namens `Local.xcconfig` an. Wenn sie bereits existiert, behalte die vorhandenen Werte. Ersetze die Platzhalter durch deine eigenen Angaben. Die letzte Zeile ist optional.

   ```xcconfig
   PRODUCT_BUNDLE_IDENTIFIER = de.beispiel.swipeclean
   DEVELOPMENT_TEAM = DEINE_TEAM_ID
   ONEDRIVE_CLIENT_ID = DEINE_MICROSOFT_CLIENT_ID
   ```
2. Öffne `SwipeClean.xcodeproj`. Melde dich in Xcode unter **Settings → Accounts** an und prüfe unter **Signing & Capabilities** dein Team.
3. Kopple das iPhone per USB, aktiviere den Entwicklermodus und wähle es in Xcode als Ziel. Starte die App mit ⌘R. Vertraue dem Entwicklerprofil bei Bedarf unter **Einstellungen → Allgemein → VPN und Geräteverwaltung**.
4. Für spätere Updates kann Xcode ein gekoppeltes Gerät im selben Netzwerk erreichen. Verwende weiterhin dasselbe Team und dieselbe Bundle-ID. Wenn du die App entfernst, geht der lokale Sortierstand verloren.

Bei kostenloser Signierung läuft das Profil nach sieben Tagen ab. Vor Ablauf erneut über Xcode installieren. Die alternative Verlängerung über AltStore Classic muss noch auf dem Gerät getestet werden.

## OneDrive für private Microsoft-Konten

### Einmalige Konfiguration

Registriere bei Microsoft Entra eine App für private Microsoft-Konten. Konfiguriere für den mobilen Client die Weiterleitung `msauth.<Bundle-ID>://auth` mit der tatsächlichen Bundle-ID. Erlaube in Microsoft Graph die delegierte Berechtigung `Files.ReadWrite.AppFolder`. Trage die Anwendungs-ID als `ONEDRIVE_CLIENT_ID` in die lokale Konfiguration ein und baue die App neu.

SwipeClean nutzt den Microsoft-Anmeldedialog mit PKCE und fordert `offline_access` an. Das Aktualisierungstoken liegt im iOS-Schlüsselbund. Ein Client-Secret ist nicht erforderlich. Die lokale Konfiguration, Signaturdateien und Xcode-Benutzerdaten sind von Git ausgeschlossen.

### Archivieren

Tippe auf die Wolke und melde dich mit deinem privaten Microsoft-Konto an. Wische Aufnahmen nach oben und starte den Sammelupload in der Auswahl. Lass die App im Vordergrund und bleibe im WLAN. Die App ordnet Dateien im eigenen OneDrive-Ordner nach Aufnahmejahr und Monat. Aufnahmen ohne Datum landen in `Undatiert`.

Zur Kontrolle lädt SwipeClean jede Datei erneut herunter und vergleicht die SHA-256-Prüfsumme. Das benötigt zusätzliche Bandbreite und temporären Speicher. Bei einem Abbruch können einzelne Dateien online verbleiben und bei einem erneuten Versuch doppelt angelegt werden. Eine erfolgreiche Prüfung bezieht sich auf den Zeitpunkt des Vergleichs. Alben, Favoriten und die Bearbeitungshistorie lassen sich aus den exportierten Dateien allein nicht vollständig wiederherstellen.

### Archiv ansehen

Tippe oben links auf die Wolke oder in der Auswahl auf **OneDrive-Fotos ansehen**. Die Galerie zeigt Fotos aus dem SwipeClean-App-Ordner und seinen Unterordnern, auch wenn sie in Apple Fotos bereits gelöscht wurden. Andere OneDrive-Ordner und Videos bleiben außen vor. Live Photos erscheinen als Standbild.

Tippe eine Vorschau für die Vollbildansicht an und wische seitlich zum nächsten Bild. Das Pfeilsymbol aktualisiert die Galerie. Zum Anzeigen brauchst du WLAN. Die Galerie liest Vorschaubilder und lädt für die große Ansicht die Bilddatei. Sie schreibt nichts in die iPhone-Mediathek und bietet keine Löschaktion an.

### Alternativ über die Dateien-App

Aktiviere OneDrive in Dateien. Wähle **Exportieren** und speichere alle Teile einer Aufnahme. Bei Live Photos gehören Bild und Video zusammen. Warte auf die Synchronisierung und wähle über **Kopie prüfen** sämtliche Teile aus OneDrive erneut aus. Beim manuellen Export kann auch eine lokale Kopie den Vergleich bestehen. Kontrolliere den Speicherort selbst.

## Entwicklung

Das Xcode-Projekt ist im Repository enthalten. Ändere die Projektstruktur in `project.yml` und erzeuge das Projekt bei Bedarf mit `xcodegen generate` neu. Die lokale Konfiguration bleibt dabei erhalten.

Ein Build ohne Gerätesignatur prüft die Kompilierung auch ohne persönliche Konfiguration.

```sh
xcodebuild -project SwipeClean.xcodeproj -scheme SwipeClean \
  -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
```
