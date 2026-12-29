import Photos
import SwiftUI

struct Wrapped: View {
  @EnvironmentObject var lib: Library
  @AppStorage(Insights.key) var saved = Data()
  @AppStorage("removedTotal") var removed = 0
  @AppStorage("uploadedSize") var uploaded = 0
  @State var yearly = false
  @State var date = Date()
  var body: some View {
    let month = Activity.month(date)
    let prefix = yearly ? String(month.prefix(4)) : month
    let report = Activity.total(Insights.decode(saved).months, prefix: prefix)
    List {
      Picker("Zeitraum", selection: $yearly) {
        Text("Monat").tag(false)
        Text("Jahr").tag(true)
      }.pickerStyle(.segmented)
      DatePicker("Zeitraum wählen", selection: $date, in: ...Date(), displayedComponents: .date)
      VStack(spacing: 10) {
        Text(
          yearly
            ? prefix
            : date.formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "de_DE"))))
        Text("\(report.removed)").font(.system(size: 56, weight: .bold, design: .rounded))
        Text("Aufnahmen entfernt")
      }.frame(maxWidth: .infinity).padding().foregroundStyle(.white).listRowBackground(
        LinearGradient(
          colors: [.indigo, .blue], startPoint: .topLeading, endPoint: .bottomTrailing))
      Section {
        let keeps = lib.marks.filter { mark in
          guard mark.choice == .keep, let time = mark.decided else { return false }
          return Activity.month(time).hasPrefix(prefix)
        }.count
        LabeledContent("Als behalten markiert", value: String(keeps))
        LabeledContent("Archivierte Aufnahmen", value: String(report.uploaded))
        LabeledContent("Paperless-Aufträge", value: String(report.documents))
        LabeledContent("Kleinere Videokopien", value: String(report.compressed))
        LabeledContent("Größenunterschied", value: space(report.bytes))
        LabeledContent("Video- und PDF-Fehler", value: String(report.failures))
      } footer: {
        Text(
          "Monatswerte ab Version 1.5. Größenunterschiede sind keine Messung des freien Speichers. Originale bleiben beim Komprimieren erhalten."
        )
      }
      Section("Insgesamt · inklusive früherer Versionen") {
        LabeledContent("Entfernt", value: String(removed))
        LabeledContent("Hochgeladen", value: space(Int64(uploaded)))
      }
    }.navigationTitle("Cleanup Wrapped")
  }
}

struct SafetyOverview: View {
  @EnvironmentObject var backup: BackupManager
  @EnvironmentObject var lib: Library
  @EnvironmentObject var drive: OneDrive
  @State var ledger: ArchiveLedger?
  @State var error: String?
  var body: some View {
    List {
      Section("App-Daten") {
        if backup.working { ProgressView("Sicherung läuft …") }
        if let target = backup.target {
          LabeledContent("Ordner", value: target.name)
          if let date = target.last {
            LabeledContent("Zurückgelesen", value: date.formatted())
            if Date().timeIntervalSince(date) > 7 * 86400 {
              Label("Älter als sieben Tage", systemImage: "exclamationmark.triangle")
                .foregroundStyle(.orange)
            }
          } else {
            Text("Noch keine bestätigte Sicherung")
          }
        } else {
          Text("Automatik aus").foregroundStyle(.orange)
        }
        if backup.failed { Text(backup.message).foregroundStyle(.orange) }
        NavigationLink("App-Backup & Wiederherstellung") { BackupView() }
        Text(
          "Den Abschluss des iCloud-Uploads in Dateien prüfen. Die App-Sicherung enthält keine Originale."
        ).font(.caption)
      }
      Section("OneDrive · letzte Bestandsprüfung") {
        if !drive.connected {
          Text("OneDrive ist nicht verbunden.")
        } else if let error {
          Text(error).foregroundStyle(.orange)
        } else if let ledger {
          if let date = ledger.checked {
            Text(date.formatted())
          } else {
            Text("Noch nicht geprüft")
          }
          if let count = ledger.observed {
            LabeledContent("Gefundene Dateien", value: String(count))
          }
          if let missing = ledger.missing {
            LabeledContent("Fehlende Dateien", value: String(missing))
          }
          if let warnings = ledger.warnings {
            LabeledContent("Hinweise insgesamt", value: String(warnings))
          }
          LabeledContent(
            "Letzter erfolgreicher Hashvergleich", value: ledger.full?.formatted() ?? "Ausstehend")
          if lib.allowed {
            let ids = Set(ledger.known.values.compactMap(\.localID))
            let overlap = ids.filter { lib.byID[$0] != nil }.count
            LabeledContent("Mit Uploadnachweis", value: String(overlap))
            LabeledContent("Ohne Uploadnachweis", value: String(max(0, lib.assets.count - overlap)))
            LabeledContent("Nicht lokal sichtbar", value: String(ids.count - overlap))
            Text(
              "Historische Zuordnung anhand lokaler Kennungen. Eingeschränkter Fotozugriff und bearbeitete Aufnahmen können die Aussagekraft begrenzen. Ein Nachweis garantiert keine aktuelle Kopie."
            ).font(.caption)
          }
        } else {
          ProgressView("Archiv zuordnen …")
        }
        NavigationLink("Bestand und Prüfsummen prüfen") { ArchiveHealth() }
      }
    }.navigationTitle("Backup-Dashboard").task(id: drive.connected) {
      ledger = nil
      error = nil
      guard drive.connected else { return }
      do {
        let root = try await DriveArchive(token: drive.authorize()).rootID()
        ledger = try await Task.detached { try ArchiveLedger.read(root) }.value
      } catch { self.error = error.localizedDescription }
    }
  }
}
