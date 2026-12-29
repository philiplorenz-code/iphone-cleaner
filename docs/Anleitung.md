# SwipeClean einrichten und nutzen

[Zurück zur Projektübersicht](../README.md)

## Heute, Suche und Mehr

Seit Version 1.5 startet SwipeClean mit dem Tagesfokus (Entwurf U3). **Heute** zeigt die größte Vorschlagsgruppe. Über **Mehr** erreichst du das bisherige Dashboard. Die folgenden Analysen und Statistiken bleiben auf dem Gerät und sind Teil der optionalen verschlüsselten App-Sicherung. Die App sendet dafür keine Telemetrie.

1. **Persönlicher KI-Cleaner.** Sortiere über **Fotos sortieren**. Medienart, bereits erkannte Motive und Dokumenttypen fließen bei neuen Entscheidungen in ein lokales statistisches Modell ein. Ab acht Entscheidungen je Merkmal und einem Modellwert von mindestens 65 % erscheinen Vorschläge zum Archivieren oder Löschen. Der Prozentwert ist eine Schätzung. Das Zahnrad führt zu den Lernoptionen. Aufnahmen werden erst nach deiner Prüfung gelöscht.
2. **Dokumenten-Inbox.** Starte **Lokale Bilder prüfen**, filtere nach Kategorie und öffne einen Treffer. Markiere ihn als erledigt oder bestätige den PDF-Versand. „Gesendet“ bedeutet, dass Paperless eine Auftrags-ID geliefert hat. Prüfe den fertigen Import dort. Öffne einen Eintrag nur dann erneut zum Versand, wenn du eine zweite Übertragung möchtest. Eine bearbeitete Aufnahme wird neu bewertet.
3. **Videos verkleinern.** Wähle eine lokale Videodatei, 1080p HEVC oder 720p und **Vorschau erstellen**. Prüfe Bild und Ton, dann speichere die kleinere Kopie in Fotos. Bearbeitete Videos ohne lokale Quelldatei werden nicht unterstützt. Beide Versionen belegen zusammen zunächst mehr Speicher. Es erfolgt kein automatischer Upload oder Austausch des Originals.
4. **Suche.** Tippe auf **Lokale Fotos indexieren**. Apple Vision ermittelt Motive aus lokalen Vorschauen. Der Scan lässt sich anhalten und fortsetzen. Probiere „Auto“, „Hund am Strand“ oder „Rechnung“. Die Suche verknüpft Motivbegriffe und Synonyme, ergänzt durch ein deutsches Wortmodell, sofern verfügbar. Sie erkennt weder Besitzverhältnisse noch beliebige freie Beschreibungen. Dokumenttypen kommen aus der Inbox. Setze den Index über **Mehr → Große Videos & Speicher → Lokale Analysen** zurück.
5. **Cleanup Wrapped.** Wähle einen Monat oder ein Jahr. Die Rückschau zählt ab Version 1.5 noch vorhandene Behalten-Markierungen, bestätigte Entfernungen, archivierte Aufnahmen, angenommene PDF-Aufträge und gespeicherte Videokopien. Die Gesamtzähler für Entfernen und Uploadvolumen reichen weiter zurück. Fehler beim Export, Speichern von Videos oder PDF-Versand werden lokal gezählt.
6. **Backup-Dashboard.** Das Datum des lokalen Zurücklesens sagt nichts über den Abschluss der iCloud-Synchronisierung aus. Nach sieben Tagen erscheint ein Hinweis. Prüfe die Datei zusätzlich in iCloud Drive. Der OneDrive-Bereich lädt die Zuordnung zum angemeldeten Archiv und zeigt lokale Nachweise. Für aktuelle Zahlen öffne **Bestand und Prüfsummen prüfen** und starte eine Bestandsprüfung. Fehlende Nachweise können auch durch einen Gerätewechsel oder eingeschränkten Fotozugriff entstehen.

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
4. Für spätere Updates kann Xcode ein gekoppeltes Gerät im selben Netzwerk erreichen. Verwende weiterhin dasselbe Team und dieselbe Bundle-ID. Erstelle vor dem Entfernen ein [App-Backup](#app-backup-in-icloud-drive), um den lokalen Sortierstand wiederherstellen zu können.

Bei kostenloser Signierung läuft das Profil nach sieben Tagen ab. Baue und installiere die App vor Ablauf erneut über Xcode.

## App-Backup in iCloud Drive

Ab Version 1.4 kannst du den Stand von SwipeClean nach einer Neuinstallation auf demselben iPhone zurückholen. Die Sicherung enthält Einstellungen, Sortierentscheidungen, Lernverlauf, Analysewerte, Archivnachweise, gespeicherte API-Schlüssel und das OneDrive-Aktualisierungstoken. Fotos, Videos, Kontakte, Notiztexte und die App selbst sind nicht enthalten. Auf einem anderen Gerät können die Kennungen der Aufnahmen abweichen.

1. Öffne **Zahnrad → App-Backup & Wiederherstellung → Sicherung einrichten** und bestätige deine Identität am iPhone.
2. Speichere den Wiederherstellungscode separat im Passwortmanager. Wer Datei und Code hat, kann auch die Zugangsdaten lesen. Der Schlüsselbund kann den Code später anbieten. Ohne passenden Code lässt sich das Backup nicht entschlüsseln.
3. Bestätige **Code separat gesichert**. Tippe auf **Ordner in Dateien auswählen** und erstelle unter **iCloud Drive** einen privaten Ordner namens **SwipeClean**. Ein Ordner unter „Auf meinem iPhone“ wird nicht mit iCloud Drive synchronisiert.
4. Die erste Sicherung startet sofort. Danach schreibt SwipeClean bei Änderungen während der Nutzung abwechselnd in zwei mit AES-256-GCM verschlüsselte Dateien. Beim Verlassen versucht die App ebenfalls zu sichern. Vorhandene Dateien bleiben beim Deaktivieren der Automatik erhalten.

**Vor dem Löschen** tippe auf **Jetzt sichern**. Warte, bis SwipeClean die Datei zurückgelesen und geprüft hat. Kontrolliere in der Dateien-App das Änderungsdatum und den abgeschlossenen Upload. Im Zweifel prüfe die neue Datei auf einem zweiten Gerät in iCloud Drive.

**Nach der Neuinstallation** öffne **App-Backup & Wiederherstellung → Backup-Datei auswählen**. Wähle die neueste eigene `.swipebackup` nach Änderungsdatum und gib bei Bedarf den Code ein. Prüfe die Vorschau, erteile den Fotozugriff und entscheide, ob du Zugangsdaten und offene Vormerkungen übernehmen willst. Bestätige **Wiederherstellen**. Frühere Löschfreigaben verfallen. Richte anschließend die automatische Sicherung wieder ein. Microsoft kann [eine erneute Anmeldung verlangen](https://learn.microsoft.com/en-us/entra/identity-platform/refresh-tokens).

## OneDrive für private Microsoft-Konten

### Einmalige Konfiguration

Registriere bei Microsoft Entra eine App für private Microsoft-Konten. Konfiguriere für den mobilen Client die Weiterleitung `msauth.<Bundle-ID>://auth` mit der tatsächlichen Bundle-ID. Erlaube in Microsoft Graph die delegierte Berechtigung `Files.ReadWrite.AppFolder`. Trage die Anwendungs-ID als `ONEDRIVE_CLIENT_ID` in die lokale Konfiguration ein und baue die App neu.

SwipeClean nutzt den Microsoft-Anmeldedialog mit PKCE und fordert `offline_access` an. Das Aktualisierungstoken liegt im iOS-Schlüsselbund. Ein Client-Secret ist nicht erforderlich. Die lokale Konfiguration, Signaturdateien und Xcode-Benutzerdaten sind von Git ausgeschlossen.

### Archivieren

Öffne das OneDrive-Archiv und melde dich mit deinem privaten Microsoft-Konto an. Wische Aufnahmen nach oben und starte den Sammelupload in der Auswahl. Lass die App im Vordergrund und beachte die Strom- und WLAN-Regeln. Die App ordnet Dateien im eigenen OneDrive-Ordner nach Aufnahmejahr und Monat. Aufnahmen ohne Datum landen in `Undatiert`.

Zur Kontrolle lädt SwipeClean jede Datei erneut herunter und vergleicht die SHA-256-Prüfsumme. Das benötigt zusätzliche Bandbreite und temporären Speicher. Bei einem Abbruch können einzelne Dateien online verbleiben und bei einem erneuten Versuch doppelt angelegt werden. Eine erfolgreiche Prüfung bezieht sich auf den Zeitpunkt des Vergleichs. Alben, Favoriten und die Bearbeitungshistorie lassen sich aus den exportierten Dateien allein nicht vollständig wiederherstellen.

### Archiv ansehen

Öffne **OneDrive-Archiv** im Dashboard oder **OneDrive-Archiv ansehen** in der Auswahl. Die Galerie zeigt Fotos und Videovorschauen aus dem SwipeClean-App-Ordner und seinen Unterordnern über WLAN. Tippe auf eine Vorschau und wische seitlich. Zum Abspielen eines Videos sichere es in Fotos.

### Regeln und Vorschläge

Über das Zahnrad oben rechts öffnest du **Regeln & Lernen**. Standardmäßig müssen für die Übertragung von OneDrive-Originalen WLAN und eine externe Stromquelle verfügbar sein. Beide Bedingungen sind einzeln abschaltbar. Auch induktives Laden zählt. Bei einer Unterbrechung die Übertragung erneut starten. Für die Galerie sind die Vorschauen weiterhin auf WLAN beschränkt. Apple Fotos verwaltet iCloud-Abrufe separat.

- **Vorschlags-Inbox** sammelt Bildschirmvideos, die älter als 30 Tage sind. Den Grenzwert kannst du in der Inbox oder in den Einstellungen ändern. Das betrifft keine Screenshots. Favoriten und bereits sortierte Aufnahmen werden übersprungen.
- **WhatsApp & Messenger** nutzt den Namen von WhatsApp-Alben. Mit **Dateinamen lokal prüfen** ergänzt du typische WhatsApp-Dateien. Die App merkt sich die Treffer und die negativen Ergebnisse. Umbenannte Dateien können fehlen. Ein Treffer belegt weder die Herkunft noch den Inhalt. Es gibt keinen Chat-Zugriff.
- **Persönliche Vorschläge** zählen ab Version 1.3 deine Einzelentscheidungen je Kategorie. Ab zehn Entscheidungen und mindestens 70 Prozent Übereinstimmung zeigt die Karte deine häufigste Aktion. Nur Empfehlungen für Löschen und Archivieren landen in der Inbox. Rückgängig gemachte Entscheidungen zählen nicht. Nach dem Entfernen bleibt für das Lernen nur der Zähler. Unter **Regeln & Lernen** kannst du das Lernen pausieren und die Zähler löschen.
- **Inbox-Auswahl prüfen** zeigt nur die vorgemerkten Aufnahmen aus der Inbox und der Wochenrunde. Du kannst jede Entscheidung zurücknehmen. Keine Regel löscht automatisch. Bei aktivierten iCloud-Fotos betrifft eine bestätigte Löschung alle synchronisierten Geräte.
- **Digitaler Frühjahrsputz** zeigt die letzten sieben Tage nach Hinzufügedatum, auf älteren Geräten nach Aufnahmezeit. Bei Bedarf lokale Dateigrößen messen und die Wochenrunde öffnen. Neue Newsletter-Absender zählen ab dem zweiten Abgleich mit dem Mac. Für den Vergleich speichert die App lokal einen Hash pro Absender und den Zeitpunkt der ersten Beobachtung. Eine optionale Erinnerung kommt sonntags um 10 Uhr.
- **Video-Highlights** erreichst du über **Highlights** auf der Videokarte. Sechs oder zehn gleichmäßig verteilte Vorschaubilder zeigen den Verlauf. Antippen startet das Video an dieser Stelle.

### Archiv & Sicherheit

**Bestand prüfen** vergleicht den OneDrive-App-Ordner mit lokalen Nachweisen aus Uploads ab Version 1.3 und früheren Bestandsprüfungen. Auch die beiden Teile neuer Live Photos werden einander zugeordnet. Bei bekannten Uploads zeigt die App an, ob die ursprüngliche Aufnahme noch in der freigegebenen Mediathek liegt. Ohne vorherige Referenz lassen sich verschwundene Dateien nicht erkennen. Eine neue Dateiversion kann auch durch Umbenennen entstehen.

**Prüfsummen vergleichen** lädt die Dateien mit Referenzwert einzeln herunter und vergleicht SHA-256. Das kann viele GB übertragen. Bei älteren Archiven dient gegebenenfalls der im Dateinamen hinterlegte Wert als Referenz. Dateien ohne Vergleichswert werden ausgewiesen. Der Check ändert keine Dateien. Die Nachweise liegen pro OneDrive-App-Ordner lokal auf diesem Gerät und sind kein Ersatz für ein Backup.

### Lokale Analysen

Ab Version 1.2.1 teilen sich **Große Videos & Speicher** und **Speicher-Express** die gemessenen Originalgrößen. Best Shot speichert Merkmale für Ähnlichkeit und Schärfe. Der Dokumentenscan merkt sich Kategorie und Dokumentstatus, auch für Bilder ohne Treffer. Der Scanner liest den Volltext beim Öffnen neu. Die lokale Datenbank enthält weder Bildkopien noch OCR-Volltexte und ist vom Gerätebackup ausgeschlossen.

Beim ersten Durchlauf nach dem Update müssen die Werte einmal ermittelt werden. Danach verwendet die App vorhandene Ergebnisse und prüft neue oder bearbeitete Aufnahmen. Fehlende Messwerte werden beim nächsten Scan erneut versucht. Ein gespeicherter Wert sagt nichts darüber aus, ob iCloud das Original gerade auf dem Gerät vorhält.

Unter **Große Videos & Speicher → Lokale Analysen → Analysen zurücksetzen** kannst du die gespeicherten Werte löschen. Fotos, Entscheidungen und Archivnachweise bleiben erhalten. Die geöffnete Speicheransicht beginnt anschließend wieder mit der Videomessung.

### Speicher-Express

1. Wähle 1, 5, 10 GB oder ein eigenes Ziel in GB und tippe auf **Stapel zusammenstellen**. Die App misst zuerst lokale Videos, bei Bedarf auch Fotos. Sie überspringt Favoriten, bereits sortierte Aufnahmen, nicht löschbare Objekte und komplexe Dateisätze wie bearbeitete Fotos. Messungen großer Mediatheken können dauern. Bei einem Stopp kannst du mit den bisherigen Ergebnissen arbeiten.
2. Prüfe den Vorschlag. Wische eine Zeile zur Seite, um sie zu überspringen. Mit **Für OneDrive vormerken** landet die Auswahl in einer eigenen Liste. Sie ist später erneut im Speicher-Express erreichbar.
3. Melde dich bei Microsoft an und starte den Upload. Lass die App während der Übertragung geöffnet. Für den temporären Export muss noch Platz auf dem Gerät sein. Die App prüft jede Datei nach dem Hochladen per Rückdownload und SHA-256. Vor dem Löschen prüft sie die OneDrive-Dateiversionen erneut. Bei einem Fehler bleiben die Originale erhalten. Entferne einen fehlerhaften Eintrag mit **Zurück**, um ihn erneut auszuwählen.
4. Bestätige das Entfernen erst nach der Prüfung. **Bei iCloud-Fotos betrifft das alle synchronisierten Geräte.** Das Ziel bezieht sich auf gemessene Originalgrößen. „Zuletzt gelöscht“ und iCloud-Optimierung beeinflussen den tatsächlich frei werdenden Platz.
5. Mit **Aus OneDrive zurückholen** öffnest du das Archiv. Wähle eine Aufnahme und tippe auf **In Fotos sichern**. Die App prüft neue Express-Dateien und importiert das Original mit Aufnahmedatum als neue Kopie. Die Cloud-Datei bleibt erhalten. Bei einem Live Photo müssen beide Dateien vorhanden sein. Belasse die generierten Dateinamen und die zusammengehörigen Dateien im selben Ordner. Der Name enthält die Prüfsumme und die Zuordnung. Ältere Dateien ohne diese Angaben können nur einzeln und ohne Prüfsummenvergleich zurückgeholt werden.

Alben, Favoritenstatus und Bearbeitungsschritte werden nicht wiederhergestellt. Wiederholtes Importieren erzeugt weitere Kopien.


### Alternativ über die Dateien-App

Aktiviere OneDrive in Dateien. Wähle **Exportieren** und speichere alle Teile einer Aufnahme. Bei Live Photos gehören Bild und Video zusammen. Warte auf die Synchronisierung und wähle über **Kopie prüfen** sämtliche Teile aus OneDrive erneut aus. Beim manuellen Export kann auch eine lokale Kopie den Vergleich bestehen. Kontrolliere den Speicherort selbst.

## Entwicklung

Das Xcode-Projekt ist im Repository enthalten. Ändere die Projektstruktur in `project.yml` und erzeuge das Projekt bei Bedarf mit `xcodegen generate` neu. Die lokale Konfiguration bleibt dabei erhalten.

Ein Build ohne Gerätesignatur prüft die Kompilierung auch ohne persönliche Konfiguration.

```sh
xcodebuild -project SwipeClean.xcodeproj -scheme SwipeClean \
  -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
```

## Dashboard

Die Mediathek-Kachel öffnet den gewohnten Stapel. **Einstellungen & Dienste** befindet sich unten in der Übersicht. Alle Funktionen lassen sich unabhängig voneinander nutzen.

### Zeitreise und Best Shot

- In **Zeitreise** zeigt der gewählte Tag die Aufnahmen desselben Kalendertags aus Vorjahren. Bereits sortierte Aufnahmen zählen zum Fortschritt. Der Kalender markiert abgeschlossene Runden. Die tägliche lokale Erinnerung um 09:00 Uhr ist optional.
- In **Best Shot** startet **Lokale Fotos vergleichen** eine Analyse der verfügbaren Vorschaubilder. Die App gruppiert ähnliche Motive innerhalb von 90 Sekunden und schlägt anhand von Schärfe und Auflösung ein Bild vor. Tippe auf eine Stelle und stelle den gemeinsamen Zoom ein. Wähle deinen Gewinner. Nach deiner Bestätigung werden die übrigen Bilder außer Favoriten zum Löschen vorgemerkt. Prüfe die Auswahl vor dem Löschen.

### Fotos, Videos und Dokumente

- **Screenshots** öffnet den gefilterten Stapel. Lokale Texterkennung schlägt Kategorien wie Ticket, Beleg und Bestellung vor. Der Scanner zeigt den erkannten Text.
- **Dokumente & Paperless** untersucht lokal verfügbare Vorschauen anhand von Text und Dokumentumrissen. Bei Bedarf lässt sich eine einzelne Aufnahme aus dem Fotostapel öffnen. Das Ergebnis ist ein Vorschlag. Der PDF-Export verwendet eine Bildvorschau mit bis zu 3200 Pixeln und enthält auch eventuell sichtbare Ränder oder Hintergrundinhalte.
- Für Paperless-ngx in **Einstellungen & Dienste** den HTTPS-Hostnamen und einen persönlichen Token eintragen. Der optionale Build-Wert `PAPERLESS_HOST` in der lokalen Konfiguration stellt nur den Hostnamen vorein. Nach Bestätigung sendet SwipeClean das PDF an `/api/documents/post_document/`. Eine Auftrags-ID bestätigt die Annahme. Kontrolliere die fertige Verarbeitung in Paperless. Die Aufnahme bleibt in Fotos erhalten.
- **Große Videos & Speicher** sortiert messbare lokale Videodateien nach Größe. Nicht messbare Dateien bleiben sichtbar. Die Statistik summiert nur gemessene Werte ab Version 1.1. Die Größe entfernter Dateien entspricht wegen iCloud und „Zuletzt gelöscht“ nicht unbedingt dem gewonnenen Speicher.

### Kontakte

Die Prüfung läuft lokal nach Freigabe. Gemeinsame E-Mail-Adressen oder normalisierte Telefonnummern sind Hinweise auf mögliche Dubletten. Der Vorschlag zur deutschen Ländervorwahl setzt deutsche Ortsnummern voraus. Prüfe jede Änderung, insbesondere bei ausländischen Nummern und gemeinsam genutzten Anschlüssen.

Unter **Kontakte → Dubletten** siehst du jedes direkt übereinstimmende Paar einmal. Die Zeile „Gemeinsam“ zeigt, warum die Karten zusammen angezeigt werden. Bei drei oder mehr Treffern arbeitest du immer nur mit dem geöffneten Paar.

1. Vergleiche A und B. Mit **Ganze Kontaktkarte ansehen** kannst du auch Angaben kontrollieren, die im Vergleich fehlen.
2. Tippe bei der Karte, die bleiben soll, auf **Behalten**. Bis hierhin ändert sich nichts. **Auswahl prüfen** führt dich zur Vorschau.
3. **Fehlende Angaben übernehmen** ergänzt auf Wunsch fehlende Vor- und Nachnamen, Firma, Position, Telefonnummern, E-Mail-Adressen und Websites. Vorhandene Werte werden nicht überschrieben. **Nur ergänzen und beide behalten** speichert die angezeigten Ergänzungen ohne Löschung.
4. Zum Entfernen der anderen Karte prüfe die grüne und die rote Zeile. Tippe auf **Karte A löschen** oder **Karte B löschen** und bestätige im Dialog. Erst dann schreibt SwipeClean die Änderungen in Apple Kontakte. Das Löschen kann sich über iCloud oder andere Konten auf weitere Geräte übertragen. Nicht übernommene Daten wie Adressen, Fotos, Geburtstage und Notizen gehen mit der gelöschten Karte verloren.
5. Mit **Beide unverändert behalten** schließt du den Vergleich ohne Änderungen. Das Paar bleibt auffindbar. Bei erkannten Verknüpfungen mit weiteren Karten oder veränderten Vergleichsdaten blockiert die App das Speichern.

Über die normale Detailansicht kannst du weiterhin eine Signatur auswerten. Eine aus der E-Mail-Domain abgeleitete Website ist unbestätigt. Es gibt keine automatische Personenrecherche.

### Mac für Notizen und Newsletter

1. In Xcode das Ziel **SwipeCleanMac** für den eigenen Mac bauen und starten. Der Helfer benötigt macOS 14 oder neuer. Auf dem Mac müssen Apple Notizen und Apple Mail mit den gewünschten Konten eingerichtet sein.
2. Beide Geräte im selben vertrauenswürdigen Netzwerk verwenden. Das Mac-Fenster offen lassen. Am iPhone in **Notizen** oder **Newsletter** auf **Mit Mac verbinden** tippen. Lokalen Netzwerkzugriff erlauben und den sechsstelligen Code auf beiden Geräten vergleichen. Nur eigene Verbindungsanfragen bestätigen.
3. Am iPhone Daten laden und bei der ersten Anfrage die Automation am Mac erlauben. Die Sitzung nutzt Multipeer Connectivity mit erforderlicher Verschlüsselung. Über **Trennen** die Sitzung beenden. Zum erneuten Verbinden auf dem Mac **Bereitstellen** wählen.
4. Notizen werden als Text übertragen und nach Alter, kurzen Texten, Links, identischen Texten und Stichwörtern gefiltert. Rechts wischen markiert als behalten. Links wischen fordert eine Löschung an. Der Mac prüft die gespeicherte ID und den Änderungszeitpunkt und verlangt eine weitere Bestätigung. Gesperrte oder geteilte Notizen werden übersprungen. Notizen mit Anhängen lassen sich im Helfer nicht löschen. Der manuelle Export über Dateien sichert nur den Text. Der Todoist-Link übergibt den Titel an die installierte Todoist-App.
5. Die Newsletter-Ansicht gruppiert bis zu 500 Nachrichten aus dem kombinierten Apple-Mail-Posteingang nach Absender. Ausgewertet werden Listenkopfzeilen, Betreff und Absender. Fehlt bei erkannten Kandidaten ein Abmeldeheader, sucht der Mac nach eindeutigen HTML-Abmeldelinks. Übertragen werden Absender, letzter Betreff, Datum, Anzahl und Abmeldeziele. Öffnen eines Links kann bereits eine Abmeldung bewirken. Bei unbekannten Absendern keine Links öffnen. Es werden weder Nachrichten gelöscht noch automatisch Abmeldungen gesendet.

### Optionale KI

Die KI ist anfangs ausgeschaltet. Auf dem privaten Gerät eingegebene Schlüssel liegen im iOS-Schlüsselbund und gehören weder in Git noch in die Build-Konfiguration. Für gemeinsam verteilte Apps einen eigenen abgesicherten Backend-Dienst verwenden.

- **Microsoft** nutzt [Microsoft-Decision-1.1](https://learn.microsoft.com/azure/foundry/foundry-models/how-to/use-foundry-models-microsoft-decision). Benötigt werden Foundry-Host, Deployment-Name und eigener Foundry-Schlüssel.
- **OpenAI** nutzt [GPT-6 Luna über die Decisions API](https://developers.openai.com/api/docs/guides/decisions) mit eigenem OpenAI-Schlüssel.

Bei einer einzelnen Notiz, einem Newsletter-Betreff oder einem OCR-Text lässt sich eine Einschätzung anfordern. Erst nach Bestätigung gehen Frage und maximal 1800 Zeichen an den gewählten Anbieter. Es erfolgt kein automatischer Anbieterwechsel. API-Nutzung kann Kosten verursachen.

### Lokale Tests

```sh
node Tests/MacReaderTests.js
xcrun swiftc SwipeClean/Insights.swift Tests/InsightsTests.swift -o /tmp/SwipeClean-insights-tests
/tmp/SwipeClean-insights-tests
xcrun swiftc SwipeClean/BackupFile.swift Tests/BackupFileTests.swift -o /tmp/SwipeClean-backup-tests
/tmp/SwipeClean-backup-tests
xcrun swiftc SwipeClean/ContactPair.swift Tests/ContactPairTests.swift -o /tmp/SwipeClean-contact-tests
/tmp/SwipeClean-contact-tests
xcrun swiftc SwipeClean/CleanupRules.swift Tests/CleanupRulesTests.swift -o /tmp/SwipeClean-rules-tests
/tmp/SwipeClean-rules-tests
xcrun swiftc SwipeClean/AnalysisCache.swift Tests/AnalysisCacheTests.swift -o /tmp/SwipeClean-cache-tests
/tmp/SwipeClean-cache-tests
xcrun swiftc SwipeClean/Tools.swift Tests/ToolsTests.swift -o /tmp/SwipeClean-tools-tests
/tmp/SwipeClean-tools-tests
xcrun swiftc SwipeClean/ArchiveIndex.swift Tests/ArchiveIndexTests.swift -o /tmp/SwipeClean-index-tests
/tmp/SwipeClean-index-tests
```

Die Tests arbeiten mit synthetischen Daten. Für den Gerätetest zuerst eine entbehrliche, nicht geteilte Testnotiz und eine Testaufnahme verwenden.
