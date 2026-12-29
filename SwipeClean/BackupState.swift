import Foundation
import Security
import UserNotifications

enum BackupKeys {
  static func read(_ query: [String: Any]) throws -> String? {
    var q = query
    q[kSecReturnData as String] = true
    var item: CFTypeRef?
    let status = SecItemCopyMatching(q as CFDictionary, &item)
    if status == errSecItemNotFound { return nil }
    guard status == errSecSuccess, let bytes = item as? Data,
      let string = String(data: bytes, encoding: .utf8)
    else { throw BackupError.vault }
    return string
  }
  static func query(_ id: String, sync: Bool) -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "SwipeClean.Recovery.v1",
      kSecAttrAccount as String: id, kSecAttrSynchronizable as String: sync,
    ]
  }
  static func code(_ id: String) throws -> String? {
    if let local = try read(query(id, sync: false)) { return local }
    return try read(query(id, sync: true))
  }
  static func store(_ code: String) throws {
    let id = try BackupFile.keyID(code)
    for sync in [false, true] {
      var values = query(id, sync: sync)
      values[kSecAttrAccessible as String] =
        sync ? kSecAttrAccessibleWhenUnlocked : kSecAttrAccessibleWhenUnlockedThisDeviceOnly
      values[kSecValueData as String] = Data(code.utf8)
      let status = SecItemAdd(values as CFDictionary, nil)
      if !sync && status != errSecSuccess && status != errSecDuplicateItem {
        throw BackupError.vault
      }
    }
    guard try Self.code(id) == code else { throw BackupError.vault }
  }
}

struct BackupState: Codable {
  let created: Date
  let marks: [Mark]
  let learning: PreferencesModel
  let switches: [String: Bool]
  let counters: [String: Int]
  let trips: [Date]
  let notes: Data
  let senders: [String: Date]
  let mailDate: Date?
  let services: [String: String]
  let secrets: [String: String]
  let client: String
  let refresh: String?
  let ledgers: [String: ArchiveLedger]
  let analysis: [String: AnalysisRecord]
  let reminders: [String]
  var insights: Insights? = nil
  static let flags = ["wifiOnly", "powerOnly", "personalHints"]
  static let numeric = ["removedTotal", "removedVideoBytes", "uploadedSize"]
  static let providers = ["OpenAI", "Microsoft", "Paperless"]
  static let hosts = ["paperHost", "foundry", "deployment", "provider"]

  @MainActor static func capture(_ library: Library, drive: OneDrive) async throws -> Self {
    let notifications = await UNUserNotificationCenter.current().pendingNotificationRequests()
    let prefs = UserDefaults.standard
    var values = [String: String]()
    for name in providers { values[name] = try BackupKeys.read(Vault.query(name)) }
    let flags = Dictionary(
      uniqueKeysWithValues: flags.map { ($0, prefs.object(forKey: $0) as? Bool ?? true) })
    var counts = Dictionary(uniqueKeysWithValues: numeric.map { ($0, prefs.integer(forKey: $0)) })
    counts["recordingDays"] = prefs.object(forKey: "recordingDays") as? Int ?? 30
    var settings = Dictionary(
      uniqueKeysWithValues: hosts.map { ($0, prefs.string(forKey: $0) ?? "") })
    settings["paperHost"] = Services.paperHost
    settings["deployment"] = prefs.string(forKey: "deployment") ?? "microsoft-decision-1.1"
    settings["provider"] = prefs.string(forKey: "provider") ?? "Aus"
    let ledgers = try await Task.detached { try Self.readLedgers() }.value
    let token = try drive.backupToken()
    return Self(
      created: Date(), marks: library.marks, learning: library.historyModel, switches: flags,
      counters: counts, trips: prefs.array(forKey: "trips") as? [Date] ?? [],
      notes: prefs.data(forKey: "keptNotes") ?? Data(),
      senders: prefs.dictionary(forKey: "senderFirstSeen") as? [String: Date] ?? [:],
      mailDate: prefs.object(forKey: "mailSnapshot") as? Date, services: settings, secrets: values,
      client: drive.backupClient, refresh: token, ledgers: ledgers,
      analysis: library.cache?.rows ?? [:],
      reminders: notifications.map(\.identifier).filter {
        ["dailyTrip", "weeklyClean"].contains($0)
      }, insights: Insights.load())
  }

  static let directory = URL.applicationSupportDirectory.appendingPathComponent("ArchiveLedger")
  static func validName(_ name: String) -> Bool {
    name.count == 69 && name.hasSuffix(".json")
      && name.prefix(64).allSatisfy { $0.isASCII && $0.isHexDigit }
  }
  static func readLedgers() throws -> [String: ArchiveLedger] {
    var out = [String: ArchiveLedger]()
    guard FileManager.default.fileExists(atPath: directory.path) else { return out }
    for path in try FileManager.default.contentsOfDirectory(
      at: directory, includingPropertiesForKeys: nil)
    where validName(path.lastPathComponent) {
      out[path.lastPathComponent] = try JSONDecoder().decode(
        ArchiveLedger.self, from: Data(contentsOf: path))
    }
    return out
  }

  func validate() throws {
    guard Set(marks.map(\.id)).count == marks.count,
      counters["recordingDays"].map({ (1...3650).contains($0) }) == true,
      counters.values.allSatisfy({ (0...Int.max / 4).contains($0) }),
      learning.counts.count < 10000,
      insights?.valid != false,
      learning.counts.values.allSatisfy({
        $0.count <= 3 && $0.values.allSatisfy({ (0...100_000_000).contains($0) })
      }),
      ledgers.keys.allSatisfy(Self.validName), secrets.keys.allSatisfy(Self.providers.contains),
      analysis.values.allSatisfy({ (0...1_000_000_000_000).contains($0.bytes ?? 0) }),
      ["Aus", "OpenAI", "Microsoft"].contains(services["provider"] ?? "")
    else { throw BackupError.invalid }
  }

  func restoreLedgers() throws {
    guard !ledgers.isEmpty else { return }
    var folder = Self.directory
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try folder.setResourceValues(values)
    let current = try Self.readLedgers()
    for (name, var ledger) in ledgers {
      guard Self.validName(name) else { throw BackupError.invalid }
      if let newer = current[name] {
        ledger.known.merge(newer.known) { _, local in local }
        if let localDate = newer.checked, localDate > (ledger.checked ?? .distantPast) {
          ledger.missing = newer.missing
          ledger.warnings = newer.warnings
          ledger.observed = newer.observed
        }
        ledger.checked = [ledger.checked, newer.checked].compactMap { $0 }.max()
        ledger.full = [ledger.full, newer.full].compactMap { $0 }.max()
      }
      try JSONEncoder().encode(ledger).write(
        to: folder.appendingPathComponent(name), options: [.atomic, .completeFileProtection])
    }
  }

  @MainActor func restore(
    _ library: Library, drive: OneDrive, includePending: Bool, credentials: Bool
  ) async throws -> String {
    try validate()
    guard !library.busy, !library.loading, library.analysis == nil else {
      throw DriveError("Bitte warte, bis die laufende Verarbeitung beendet ist.")
    }
    let prefs = UserDefaults.standard
    var messages = [String]()
    try restoreLedgers()
    if credentials {
      for name in Self.providers {
        if let key = secrets[name] { try Vault.set(name, key) }
      }
      if let refresh {
        if client == drive.backupClient && !client.isEmpty {
          try drive.restoreToken(refresh)
          messages.append("Microsoft prüft die Anmeldung beim nächsten Zugriff.")
        } else {
          messages.append("Für diese App-ID bitte OneDrive erneut anmelden.")
        }
      }
    }
    for key in Self.hosts {
      // Never send an existing credential to a destination supplied by an unrelated backup.
      if key == "paperHost" && (!credentials || secrets["Paperless"] == nil)
        && !Vault.get("Paperless").isEmpty
      {
        continue
      }
      if key == "foundry" && (!credentials || secrets["Microsoft"] == nil)
        && !Vault.get("Microsoft").isEmpty
      {
        continue
      }
      prefs.set(services[key], forKey: key)
    }
    for key in Self.flags { prefs.set(switches[key], forKey: key) }
    for key in Self.numeric + ["recordingDays"] { prefs.set(counters[key], forKey: key) }
    prefs.set(trips, forKey: "trips")
    prefs.set(notes, forKey: "keptNotes")
    prefs.set(senders, forKey: "senderFirstSeen")
    prefs.set(mailDate, forKey: "mailSnapshot")
    prefs.set(try JSONEncoder().encode(learning), forKey: "pastChoices")
    insights?.save()
    library.historyModel = learning
    library.marks = marks.compactMap { original in
      if original.choice == .keep { return original }
      guard includePending else { return nil }
      var item = original
      item.verified = false
      item.copies = nil
      item.hashes = nil
      return item
    }
    if library.allowed {
      library.importAnalysis(analysis)
      if library.cache?.failed == true {
        messages.append("Analysewerte konnten nicht vollständig gespeichert werden.")
      }
    } else if !analysis.isEmpty {
      messages.append("Für Analysewerte Fotozugriff erlauben und erneut importieren.")
    }
    library.rebuild()
    if !reminders.isEmpty {
      messages.append("Erinnerungen für Zeitreise oder Wochenrunde bei Bedarf wieder aktivieren.")
    }
    return (["Wiederhergestellt."] + messages).joined(separator: " ")
  }
}
