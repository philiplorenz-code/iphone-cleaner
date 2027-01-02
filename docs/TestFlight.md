# SwipeClean über TestFlight testen

Der [Workflow](../.github/workflows/testflight.yml) baut ausschließlich die iPhone-App. Er startet manuell auf `main`. Die normale CI erhält keine Signierschlüssel.

## Einmalige Einrichtung

1. Im Apple-Entwicklerkonto eine explizite App-ID registrieren und in App Store Connect einen App-Eintrag mit derselben Bundle-ID anlegen. Vorgabe ist `de.philiplorenz.swipeclean`. Bei abweichender Registrierung die GitHub-Variable `IOS_BUNDLE_ID` setzen. Das private CloudKit-Backup bleibt wie im Standardbuild ausgeschaltet. Dafür wäre ein Profil mit passendem iCloud-Container nötig.
2. Ein gültiges Apple-Distribution-Zertifikat mit privatem Schlüssel als passwortgeschützte P12 exportieren und ein [App Store Connect-Profil](https://developer.apple.com/help/account/provisioning-profiles/create-an-app-store-provisioning-profile) für genau dieses Zertifikat und diese App-ID erstellen.
3. Als Repo-Inhaber unter **Settings → Environments** die Umgebung `testflight` anlegen. Deployments auf den Branch `main` beschränken, einen erforderlichen Reviewer festlegen und vor Freigabe den konkreten Commit einschließlich Workflow und Skript prüfen. Die Umgebung im YAML allein erzwingt diese Regeln nicht.
4. Die folgenden Werte ausschließlich als **Environment secrets** in `testflight` hinterlegen. Repository-Secrets wären auch für andere Workflows verfügbar. Dateien direkt aus den Originalbytes Base64-kodieren. Base64 schützt keine Geheimnisse. Dateien und Werte niemals einchecken oder im Chat teilen.

| Secret | Inhalt |
| --- | --- |
| `BUILD_CERTIFICATE_BASE64` | P12 inklusive privatem Schlüssel, Base64 |
| `P12_PASSWORD` | Passwort des P12-Exports |
| `BUILD_PROVISION_PROFILE_BASE64` | App Store Connect-Profil (.mobileprovision), Base64 |
| `APPLE_TEAM_ID` | Team-ID des Apple-Entwicklerkontos |
| `APP_STORE_CONNECT_API_KEY_BASE64` | Privater Schlüssel eines App Store Connect Team-API-Keys (.p8), Base64, nur für Upload |
| `APP_STORE_CONNECT_KEY_ID` | Key ID, nur für Upload |
| `APP_STORE_CONNECT_ISSUER_ID` | Issuer ID, nur für Upload |

## Ausführen

Unter **Actions → TestFlight → Run workflow** den Branch `main` auswählen und den Upload zunächst ausgeschaltet lassen. Nach der Freigabe erwartet der Lauf ein signiertes Archiv und eine IPA mit gültiger Signatur, passender Bundle-ID und Buildnummer. Die IPA bleibt auf dem temporären Runner. Dieser Test prüft keine App Store Connect-Zugangsdaten.

Für die Übertragung einen neuen Lauf mit Upload starten. Die Buildnummer setzt sich aus 100 plus Workflow-Laufnummer und der Versuchsnummer zusammen. Bei bereits vorhandenen höheren Builds den Startwert im [Skript](../scripts/testflight.sh) vorab anpassen. Nach dem Upload die Verarbeitung in App Store Connect prüfen, gegebenenfalls Fragen zur Exportkonformität beantworten und den Build der internen Testgruppe zuweisen. Eine Veröffentlichung im App Store ist kein Teil des Workflows.

Bei abgelaufenem Profil ein neues Profil hinterlegen. Nach einem Zertifikatswechsel auch das Profil für das neue Zertifikat ausstellen. Bei einem fehlgeschlagenen Upload vor einem erneuten Lauf prüfen, ob Apple den Build bereits verarbeitet.
