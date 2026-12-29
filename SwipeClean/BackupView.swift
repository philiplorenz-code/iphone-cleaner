import Photos
import SwiftUI
import UniformTypeIdentifiers

struct BackupView: View {
  @EnvironmentObject var backup: BackupManager
  @EnvironmentObject var library: Library
  @EnvironmentObject var drive: OneDrive
  @Environment(\.scenePhase) private var phase
  @State private var masked = false
  @State private var setupCode = ""
  @State private var confirmed = false
  @State private var choosing = false
  @State private var restoring = false
  @State private var file: Data?
  @State private var entered = ""
  @State private var preview: BackupState?
  @State private var pending = false
  @State private var credentials = true
  @State private var confirmRestore = false
  @State private var stop = false
  @State private var loading = false
  @State private var showingExisting = false
  var body: some View {
    Form {
      if backup.working || loading { ProgressView("Sicherung verarbeiten …") }
      if !backup.message.isEmpty {
        Text(backup.message).foregroundStyle(backup.failed ? Color.orange : Color.secondary)
      }
      if let target = backup.target {
        Section("Automatische Sicherung") {
          LabeledContent("Ordner", value: target.name)
          if let date = target.last {
            Text("Zuletzt geprüft · " + date.formatted(date: .abbreviated, time: .standard))
            Text(target.filename).font(.caption.monospaced()).textSelection(.enabled)
          } else {
            Text("Noch keine bestätigte Sicherung").foregroundStyle(.orange)
          }
          Button("Jetzt sichern", systemImage: "arrow.up.doc") {
            Task { await backup.save(library, drive: drive) }
          }
          Button("Wiederherstellungscode anzeigen") { begin(existing: true) }
          Button("Automatik deaktivieren", role: .destructive) { stop = true }
            .confirmationDialog(
              "Sicherung beenden? Vorhandene Dateien bleiben im Ordner.", isPresented: $stop,
              titleVisibility: .visible
            ) {
              Button("Deaktivieren", role: .destructive) {
                do {
                  try backup.disable()
                  clear()
                } catch { backup.report(error) }
              }
            }
        }
      } else {
        Section {
          Text(
            "Wähle einen privaten Ordner in iCloud Drive. SwipeClean sichert Einstellungen, Entscheidungen, Lernverlauf, Analysewerte, Archivnachweise, API-Schlüssel und die OneDrive-Anmeldung verschlüsselt."
          )
          Button("Sicherung einrichten", systemImage: "lock.icloud") { begin(existing: false) }
        } header: {
          Text("iCloud Drive")
        } footer: {
          Text(
            "Das iPhone speichert zwei wechselnde Dateien. Nach Änderungen sichert die App während der Nutzung und versucht es auch beim Verlassen. Fotos, Kontakte, Notiztexte und die App selbst sind nicht enthalten."
          )
        }
      }
      if !setupCode.isEmpty {
        Section {
          Text(
            "Speichere den Code getrennt von der Datei in deinem Passwortmanager. Wer beides hat, kann auch Zugangsdaten lesen."
          )
          if masked {
            Button("Code wieder anzeigen") {
              Task {
                do {
                  try await BackupManager.authenticate()
                  masked = false
                } catch { backup.report(error) }
              }
            }
          } else if !UIScreen.main.isCaptured && phase == .active {
            Text(setupCode).font(.system(.body, design: .monospaced)).textSelection(.enabled)
              .privacySensitive()
            Button("Code für 60 Sekunden kopieren") {
              UIPasteboard.general.setItems(
                [[UTType.plainText.identifier: setupCode]],
                options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(60)])
            }
          }
          if !showingExisting && !masked {
            Toggle("Code separat gesichert", isOn: $confirmed)
            Button("Ordner in Dateien auswählen") { choosing = true }.disabled(!confirmed)
          }
          Button("Schließen") {
            setupCode = ""
            confirmed = false
          }
        } header: {
          Text("Wiederherstellungscode")
        } footer: {
          Text(
            "Der Code wird im Schlüsselbund hinterlegt. Bei aktivierter Synchronisierung kann er über iCloud verfügbar sein. Ohne passenden Code ist die Datei nicht lesbar."
          )
        }
      }
      Section {
        Button("Backup-Datei auswählen", systemImage: "arrow.down.doc") {
          clear()
          restoring = true
        }
        if file != nil && preview == nil {
          SecureField("Wiederherstellungscode", text: $entered).textInputAutocapitalization(.never)
            .autocorrectionDisabled()
          Button("Entschlüsseln") { unlock() }
        }
        if let preview {
          Text("Sicherung vom " + preview.created.formatted())
          LabeledContent(
            "Behalten", value: String(preview.marks.filter { $0.choice == .keep }.count))
          LabeledContent("Analysewerte", value: String(preview.analysis.count))
          if !library.allowed && !preview.analysis.isEmpty {
            Text("Für die gespeicherten Analysewerte vor dem Import den Fotozugriff erlauben.")
              .font(.caption)
            Button("Fotozugriff erlauben") {
              if library.access == .notDetermined {
                Task {
                  _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
                  library.load()
                }
              } else {
                UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!)
              }
            }
          }
          if preview.marks.contains(where: { $0.choice != .keep }) {
            Toggle("Offene Vormerkungen übernehmen", isOn: $pending)
            Text(
              "Alte Freigaben zum Löschen verfallen. Archivdateien müssen erneut gesichert und geprüft werden."
            ).font(.caption)
          }
          if !preview.secrets.isEmpty || preview.refresh != nil {
            Toggle("Enthaltene Zugangsdaten übernehmen", isOn: $credentials)
            if !credentials {
              Text("Vorhandene Zugänge bleiben erhalten. Zum Ersetzen die Übernahme einschalten.")
                .font(.caption)
            }
            Text(
              (preview.secrets.keys.sorted() + (preview.refresh == nil ? [] : ["OneDrive"])).joined(
                separator: " · ")
            ).font(.caption)
          }
          Button("Wiederherstellen …") { confirmRestore = true }.disabled(
            library.loading || library.busy || library.analysis != nil
          )
          .confirmationDialog(
            "Einstellungen, Sortierstand und Lernverlauf ersetzen?", isPresented: $confirmRestore,
            titleVisibility: .visible
          ) {
            Button("Wiederherstellen", role: .destructive) { apply(preview) }
          } message: {
            Text(
              "Vorhandene Vormerkungen werden ersetzt. Ausgewählte Zugangsdaten werden überschrieben. Die automatische Sicherung wird pausiert. Deine Mediathek bleibt unverändert."
            )
          }
        }
        if file != nil || preview != nil { Button("Abbrechen") { clear() } }
      } header: {
        Text("Nach Neuinstallation")
      } footer: {
        Text(
          "Nur eigene .swipebackup-Dateien öffnen. Wähle die neueste Datei nach Änderungsdatum. Microsoft kann eine erneute Anmeldung verlangen. Vor dem Löschen der App in Dateien prüfen, ob der iCloud-Upload abgeschlossen ist."
        )
      }
    }.navigationTitle("App-Backup").navigationBarTitleDisplayMode(.inline)
      .disabled(loading || backup.working)
      .fileImporter(isPresented: $choosing, allowedContentTypes: [.folder]) { result in
        do {
          let destination = try BackupTarget.pick(result.get(), code: setupCode)
          try BackupKeys.store(setupCode)
          try backup.persist(destination)
          clear()
          Task { await backup.save(library, drive: drive) }
        } catch { backup.report(error) }
      }
      .fileImporter(isPresented: $restoring, allowedContentTypes: [.data]) { result in
        do { unlock(url: try result.get()) } catch { backup.report(error) }
      }
      .onChange(of: phase) { _, state in
        if state == .background { if !setupCode.isEmpty { masked = true } else { clear() } }
      }
  }
  func clear() {
    masked = false
    setupCode = ""
    confirmed = false
    file = nil
    entered = ""
    preview = nil
    pending = false
    credentials = true
  }
  func begin(existing: Bool) {
    clear()
    Task {
      do {
        try await BackupManager.authenticate()
        showingExisting = existing
        if let target = backup.target {
          guard let code = try BackupKeys.code(target.keyID) else { throw BackupError.key }
          setupCode = code
        } else {
          setupCode = BackupFile.newCode()
        }
      } catch { backup.report(error) }
    }
  }
  func unlock(url: URL? = nil) {
    loading = true
    Task {
      defer { loading = false }
      do {
        try await BackupManager.authenticate()
        if let url { file = try await Task.detached { try BackupTarget.read(url) }.value }
        guard let file else { throw BackupError.invalid }
        let id = try BackupFile.identifier(file)
        let manual = entered.trimmingCharacters(in: .whitespacesAndNewlines)
        let code = try manual.isEmpty ? BackupKeys.code(id) : manual
        guard let code else { throw BackupError.key }
        let data = try await Task.detached {
          try BackupFile.decrypt(BackupState.self, from: file, code: code)
        }.value
        try data.validate()
        credentials = !drive.connected && BackupState.providers.allSatisfy { Vault.get($0).isEmpty }
        preview = data
        entered = ""
        self.file = nil
        backup.message = "Datei geprüft. Noch nichts übernommen."
        backup.failed = false
      } catch { backup.report(error) }
    }
  }
  func apply(_ value: BackupState) {
    loading = true
    Task {
      defer { loading = false }
      do {
        try backup.disable()
        backup.message = try await value.restore(
          library, drive: drive, includePending: pending, credentials: credentials)
        clear()
      } catch { backup.report(error) }
    }
  }
}
