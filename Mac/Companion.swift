import SwiftUI

@main struct Companion: App {
  @StateObject var link = Bridge()
  @State private var pending: Record?
  @State private var snapshot = [String: Record]()
  var body: some Scene {
    Window("SwipeClean · Mac", id: "main") {
      VStack(alignment: .leading, spacing: 18) {
        Label("SwipeClean", systemImage: "iphone.and.arrow.right.inward").font(.largeTitle.bold())
        Text(
          "Öffne Notizen oder Newsletter in SwipeClean auf deinem iPhone. Vergleiche den Code auf beiden Geräten. Lass dieses Fenster während der Sitzung geöffnet."
        )
        Text(link.status).foregroundStyle(.secondary)
        if link.working { ProgressView() }
        HStack {
          Button("Bereitstellen") { link.start() }.disabled(link.connected || link.working)
          Button("Trennen") {
            link.stop()
            snapshot = [:]
          }
        }
      }.padding(30).frame(width: 450)
        .onAppear {
          link.receive = { packet in
            guard !link.working else { return }
            if packet.command == "delete", let note = snapshot[packet.message], note.flags.isEmpty {
              pending = note
              return
            }
            guard ["notes", "mail"].contains(packet.command) else {
              link.send(Packet(command: "error", message: "Bitte zuerst neu laden."))
              return
            }
            process(packet.command)
          }
          link.start()
        }
        .onDisappear { link.stop() }.onChange(of: link.generation) { _, _ in
          snapshot = [:]
          pending = nil
        }
        .alert("Code \(link.code) bestätigen?", isPresented: $link.invitation) {
          Button("Ablehnen", role: .cancel) { link.approve(false) }
          Button("Code stimmt überein") { link.approve(true) }
        } message: {
          Text(
            "Nur bestätigen, wenn dein iPhone gerade diesen Code zeigt. Damit erlaubst du diesem Gerät, Notizen und Newsletter-Informationen anzufordern."
          )
        }
        .alert(
          "Notiz wirklich löschen?",
          isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
          presenting: pending
        ) { n in
          Button("Abbrechen", role: .cancel) {
            link.send(Packet(command: "error", message: "Löschen abgebrochen."))
          }
          Button("Löschen", role: .destructive) { if link.connected { process("delete", note: n) } }
        } message: { n in
          Text(n.title + "\nDie Änderung wird ggf. über iCloud synchronisiert.")
        }
    }.windowResizability(.contentSize)
  }
  func process(_ command: String, note: Record? = nil) {
    link.working = true
    link.status = "Verarbeite Anfrage …"
    let session = link.generation
    Task {
      defer { link.working = false }
      do {
        let rows = try await Task.detached { try readRecords(command, note) }.value
        guard link.connected, link.generation == session else { return }
        if let note {
          snapshot[note.id] = nil
          link.send(Packet(command: "deleted", message: note.id))
        } else {
          if command == "notes" {
            snapshot = Dictionary(rows.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
          }
          link.send(Packet(command: command, rows: rows, message: "\(rows.count) Einträge geladen"))
        }
        link.status = "Verbunden"
      } catch {
        guard link.connected, link.generation == session else { return }
        link.status = error.localizedDescription
        link.send(Packet(command: "error", message: link.status))
      }
    }
  }
}

func readRecords(_ command: String, _ note: Record?) throws -> [Record] {
  let proc = Process()
  let pipe = Pipe()
  proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
  let formatter = ISO8601DateFormatter()
  formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
  guard let script = Bundle.main.path(forResource: "Read", ofType: "js") else {
    throw CocoaError(.fileNoSuchFile)
  }
  proc.arguments =
    ["-l", "JavaScript", script, command]
    + (note.map { [$0.id, formatter.string(from: $0.date)] } ?? [])
  proc.standardOutput = pipe
  proc.standardError = FileHandle.nullDevice
  try proc.run()
  let data = pipe.fileHandleForReading.readDataToEndOfFile()
  proc.waitUntilExit()
  guard proc.terminationStatus == 0 else {
    throw NSError(
      domain: "SwipeClean", code: 1,
      userInfo: [
        NSLocalizedDescriptionKey:
          "Zugriff fehlgeschlagen. Prüfe am Mac unter Datenschutz & Sicherheit → Automation die Freigabe und lade erneut."
      ])
  }
  let decoder = JSONDecoder()
  decoder.dateDecodingStrategy = .custom { d in
    let value = try d.singleValueContainer().decode(String.self)
    guard let date = formatter.date(from: value) else { throw CocoaError(.coderReadCorrupt) }
    return date
  }
  let rows = try decoder.decode([Record].self, from: data)
  if command == "mail" {
    return Dictionary(grouping: rows, by: { $0.id }).values.compactMap { group in
      var sorted = group.sorted { $0.date > $1.date }
      var first = sorted.removeFirst()
      first.count = group.count
      if first.links.isEmpty {
        first.links = sorted.first(where: { !$0.links.isEmpty })?.links ?? []
      }
      return first
    }.sorted { $0.count > $1.count }
  }
  return rows.sorted { $0.date < $1.date }
}
