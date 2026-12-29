import Network
import SwiftUI

struct CleanupSettings: View {
  @EnvironmentObject var lib: Library
  @AppStorage("wifiOnly") private var wifi = true
  @AppStorage("powerOnly") private var power = true
  @AppStorage("recordingDays") private var days = 30
  @AppStorage("personalHints") private var learn = true
  @State private var reset = false
  var body: some View {
    Form {
      NavigationLink {
        BackupView()
      } label: {
        Label("App-Backup & Wiederherstellung", systemImage: "lock.icloud")
      }
      Section {
        Toggle("Nur über WLAN", isOn: $wifi)
        Toggle("Nur am Strom", isOn: $power)
      } header: {
        Text("OneDrive · Originaldateien")
      } footer: {
        Text(
          "Gilt für Upload, Rücksicherung und vollständige Archivprüfung. Strom schließt kabelloses Laden ein. Nach einer Unterbrechung erneut starten. Die Galerie lädt Vorschauen über WLAN."
        )
      }
      Section("Vorschlags-Inbox") {
        Stepper("Bildschirmvideos älter als \(days) Tage", value: $days, in: 1...3650)
        Label("Favoriten sind geschützt", systemImage: "heart.fill")
        Text("Keine automatische Löschung. Vorschläge prüfst du einzeln.").font(.caption)
      }
      Section {
        Toggle("Persönliche Empfehlungen", isOn: $learn)
        ForEach(lib.model.counts.keys.sorted(), id: \.self) { group in
          LabeledContent(group, value: String(lib.model.counts[group]?.values.reduce(0, +) ?? 0))
        }
        Button("Lernverlauf löschen", role: .destructive) { reset = true }
          .confirmationDialog(
            "Lernverlauf löschen? Fotos und Auswahl bleiben erhalten.", isPresented: $reset,
            titleVisibility: .visible
          ) {
            Button("Löschen", role: .destructive) { lib.forgetLearning() }
          }
      } header: {
        Text("Lokal lernen")
      } footer: {
        Text(
          "Nur neue Einzelentscheidungen zählen. Bei mindestens 10 je Kategorie und 70 % Übereinstimmung erscheint ein Hinweis. Ausschalten pausiert das Lernen. Keine Bilder oder Texte gehen an einen KI-Dienst."
        )
      }
    }.navigationTitle("Regeln & Lernen").navigationBarTitleDisplayMode(.inline)
  }
}

@MainActor final class TransferGate {
  let session: URLSession
  private let path = NWPathMonitor()
  private var monitor: Task<Void, Never>?
  private var wifi: Bool?
  private(set) var stopped = false
  private let wifiOnly = UserDefaults.standard.object(forKey: "wifiOnly") as? Bool ?? true
  private let powerOnly = UserDefaults.standard.object(forKey: "powerOnly") as? Bool ?? true
  init() {
    let config = URLSessionConfiguration.ephemeral
    config.allowsCellularAccess = !wifiOnly
    session = URLSession(configuration: config)
    UIDevice.current.isBatteryMonitoringEnabled = true
  }
  private var allowed: Bool {
    let state = UIDevice.current.batteryState
    return CleanupRules.permitted(
      wifiOnly: wifiOnly, powerOnly: powerOnly, wifi: wifi == true,
      powered: state == .charging || state == .full)
  }
  func start() async throws {
    path.pathUpdateHandler = { [weak self] value in
      let connected = value.status == .satisfied && value.usesInterfaceType(.wifi)
      Task { @MainActor in
        self?.wifi = connected
        if let self, !self.allowed { self.stop() }
      }
    }
    path.start(queue: DispatchQueue(label: "SwipeClean.transfer"))
    for _ in 0..<60 {
      if wifi != nil { break }
      try await Task.sleep(for: .milliseconds(50))
    }
    try check()
    monitor = Task { [weak self] in
      while !Task.isCancelled {
        try? await Task.sleep(for: .milliseconds(500))
        guard let self, !Task.isCancelled else { return }
        if !self.allowed {
          self.stop()
          return
        }
      }
    }
  }
  func check() throws {
    try Task.checkCancellation()
    guard allowed && !stopped else { throw DriveError(Self.notice) }
  }
  static let notice =
    "Übertragung gestoppt. Prüfe WLAN und Stromversorgung oder ändere die Regeln in den Einstellungen. Originale bleiben erhalten."
  func stop() {
    guard !stopped else { return }
    stopped = true
    session.getAllTasks { tasks in tasks.forEach { $0.cancel() } }
  }
  func close() {
    monitor?.cancel()
    path.cancel()
    session.invalidateAndCancel()
  }
}
