import CryptoKit
import SwiftUI

struct ArchiveLedger: Codable {
  var known = [String: ArchiveReceipt]()
  var checked: Date?
  var full: Date?
  var missing: Int?
  var warnings: Int?
  var observed: Int?
  static func url(_ root: String) throws -> URL {
    var dir = URL.applicationSupportDirectory.appendingPathComponent("ArchiveLedger")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try dir.setResourceValues(values)
    let key = SHA256.hash(data: Data(root.utf8)).map { String(format: "%02x", $0) }.joined()
    return dir.appendingPathComponent(key + ".json")
  }
  static func read(_ root: String) throws -> ArchiveLedger {
    let path = try url(root)
    if !FileManager.default.fileExists(atPath: path.path) { return ArchiveLedger() }
    return try JSONDecoder().decode(Self.self, from: Data(contentsOf: path))
  }
  func save(_ root: String) throws {
    try JSONEncoder().encode(self).write(
      to: Self.url(root), options: [.atomic, .completeFileProtection])
    NotificationCenter.default.post(name: .backupChanged, object: nil)
  }
  static func record(
    root: String, assetID: String, copies: [CloudCopy], hashes: [String], names: [String]
  ) throws {
    var ledger = try read(root)
    for (index, copy) in copies.enumerated() {
      ledger.known[copy.id] = ArchiveReceipt(
        tag: copy.tag, name: names[index], hash: hashes[index], localID: assetID)
    }
    try ledger.save(root)
  }
}

struct ArchiveHealth: View {
  @EnvironmentObject var drive: OneDrive
  @EnvironmentObject var lib: Library
  @State private var job: Task<Void, Never>?
  @State private var progress = ""
  @State private var failure: String?
  @State private var summary = ""
  @State private var problems = [String]()
  @State private var local = [String]()
  @State private var confirm = false
  @State private var ledger = ArchiveLedger()
  var body: some View {
    List {
      Section {
        if !drive.connected {
          Button("Mit Microsoft anmelden") { Task { await drive.login() } }
          if let notice = drive.notice { Text(notice) }
        } else if job != nil {
          ProgressView(progress)
          Button("Prüfung abbrechen") { job?.cancel() }
        } else {
          Button("Bestand prüfen", systemImage: "list.bullet.clipboard") { start(false) }
          Button("Prüfsummen vergleichen", systemImage: "checkmark.shield") { confirm = true }
        }
        if let failure {
          Label(failure, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
        }
        if !summary.isEmpty {
          Label(
            summary,
            systemImage: problems.isEmpty
              ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
          )
          .foregroundStyle(problems.isEmpty ? Color.green : Color.orange)
        }
        if let date = ledger.checked { Text("Bestandsprüfung · " + date.formatted()) }
        if let date = ledger.full { Text("Prüfsummenvergleich · " + date.formatted()) }
      } footer: {
        Text(
          "Vergleicht Dateiversionen mit lokalen Uploadnachweisen und früheren Bestandsprüfungen. Vor der ersten Erfassung verlorene Dateien sind nicht erkennbar. Ein Versionswechsel kann auch eine Umbenennung sein."
        )
      }
      if !problems.isEmpty {
        Section("Bitte prüfen") {
          ForEach(problems.indices, id: \.self) { i in Text(problems[i]) }
        }
      }
      if !local.isEmpty {
        Section("Auch in Fotos · \(local.count)") {
          ForEach(local.indices, id: \.self) { i in Text(local[i]) }
        }
      }
      NavigationLink {
        Gallery()
      } label: {
        Label("Archiv öffnen", systemImage: "cloud")
      }
    }.navigationTitle("Archiv & Sicherheit").navigationBarTitleDisplayMode(.inline)
      .confirmationDialog(
        "Alle Dateien mit Referenz-Prüfsumme nacheinander herunterladen und prüfen? Das kann viele GB übertragen.",
        isPresented: $confirm, titleVisibility: .visible
      ) {
        Button("Vergleich starten") { start(true) }
      }
      .onDisappear { job?.cancel() }
      .task(id: drive.connected) {
        guard drive.connected else {
          ledger = ArchiveLedger()
          return
        }
        do {
          let root = try await DriveArchive(token: drive.authorize()).rootID()
          ledger = try ArchiveLedger.read(root)
        } catch { failure = error.localizedDescription }
      }
  }

  func start(_ full: Bool) {
    guard job == nil else { return }
    failure = nil
    summary = ""
    problems = []
    local = []
    progress = "Bestand wird gelesen …"
    job = Task { @MainActor in
      let gate = full ? TransferGate() : nil
      let session = gate?.session ?? URLSession(configuration: .ephemeral)
      defer {
        gate?.close()
        session.invalidateAndCancel()
        job = nil
      }
      do {
        try await gate?.start()
        let client = GalleryClient(drive: drive, session: session)
        var inventory = Inventory()
        try await ArchiveIndex(read: { url in
          var request = try await client.request(url)
          request.allowsCellularAccess =
            !(UserDefaults.standard.object(forKey: "wifiOnly") as? Bool ?? true)
          let (data, response) = try await session.data(for: request)
          try client.check(response)
          return data
        }).load(inspect: { entry, folder in inventory.add(entry, folder: folder) }) { _ in }
        try Task.checkCancellation()
        var baseline = try ArchiveLedger.read(inventory.root)
        var warnings = inventory.issues(baseline.known)
        var present = [String: String]()
        var verified = 0
        var unknown = 0
        for (index, pair) in inventory.files.enumerated() {
          try Task.checkCancellation()
          let (id, file) = pair
          let part = ArchivePart(file.name)
          let receipt =
            baseline.known[id]
            ?? ArchiveReceipt(
              tag: file.eTag, name: part?.filename ?? file.name, hash: part?.hash, localID: nil)
          baseline.known[id] = receipt
          if let key = receipt.localID, lib.byID[key] != nil { present[key] = receipt.name }
          if file.eTag == nil { warnings.append("Keine Versionsangabe · " + receipt.name) }
          guard full else { continue }
          guard let expected = receipt.hash else {
            unknown += 1
            continue
          }
          progress = "Prüfe \(index+1) von \(inventory.files.count)"
          try gate?.check()
          let url = ArchiveIndex.root.appendingPathComponent("items").appendingPathComponent(
            file.id
          ).appendingPathComponent("content")
          var request = try await client.request(url)
          request.allowsCellularAccess = session.configuration.allowsCellularAccess
          try gate?.check()
          let (tmp, response) = try await session.download(for: request)
          defer { try? FileManager.default.removeItem(at: tmp) }
          try client.check(response)
          let value = try await Task.detached { try digest(tmp) }.value
          if value != expected {
            warnings.append("Prüfsumme abweichend · " + receipt.name)
          } else {
            verified += 1
          }
        }
        try Task.checkCancellation()
        try gate?.check()
        if full && unknown > 0 {
          warnings.append("Für \(unknown) Dateien fehlt eine Referenz-Prüfsumme.")
        }
        if full && verified > 0 && warnings.isEmpty { baseline.full = Date() }
        baseline.missing = baseline.known.keys.filter { inventory.files[$0] == nil }.count
        baseline.warnings = warnings.count
        baseline.observed = inventory.files.count
        baseline.checked = Date()
        try baseline.save(inventory.root)
        ledger = baseline
        local = present.values.sorted()
        problems = warnings
        summary = "\(inventory.files.count) Dateien · \(warnings.count) Hinweise"
        if full { summary += "\n\(verified) Prüfsummen bestätigt · \(unknown) ohne Referenz" }
      } catch {
        if !Task.isCancelled {
          failure = gate?.stopped == true ? TransferGate.notice : error.localizedDescription
        }
      }
    }
  }
}
