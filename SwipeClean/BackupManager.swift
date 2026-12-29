import Foundation
import LocalAuthentication
import SwiftUI

struct BackupTarget: Codable {
  let bookmark: Data
  let name: String
  let keyID: String
  let series: String
  var slot = 0
  var last: Date?
  var filename: String { "SwipeClean-\(series)-\(slot).swipebackup" }
  static func pick(_ url: URL, code: String) throws -> Self {
    guard url.startAccessingSecurityScopedResource() else { throw BackupError.folder }
    defer { url.stopAccessingSecurityScopedResource() }
    let bookmark = try url.bookmarkData(
      options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
    return Self(
      bookmark: bookmark, name: url.lastPathComponent, keyID: try BackupFile.keyID(code),
      series: String(UUID().uuidString.prefix(8)))
  }
  func write(_ state: BackupState) throws -> Self {
    var stale = false
    let folder = try URL(
      resolvingBookmarkData: bookmark, options: .withoutUI, relativeTo: nil,
      bookmarkDataIsStale: &stale)
    guard !stale, folder.startAccessingSecurityScopedResource() else { throw BackupError.folder }
    defer { folder.stopAccessingSecurityScopedResource() }
    guard let code = try BackupKeys.code(keyID) else { throw BackupError.key }
    var next = self
    next.slot = 1 - slot
    let file = folder.appendingPathComponent(next.filename)
    var error: NSError?
    var result: Result<Void, Error>?
    NSFileCoordinator().coordinate(writingItemAt: file, options: .forReplacing, error: &error) {
      url in
      result = Result { try BackupFile.write(state, code: code, to: url) }
    }
    if let error { throw error }
    guard let result else { throw BackupError.folder }
    try result.get()
    next.last = state.created
    return next
  }

  static func read(_ file: URL) throws -> Data {
    guard file.startAccessingSecurityScopedResource() else { throw BackupError.folder }
    defer { file.stopAccessingSecurityScopedResource() }
    var error: NSError?
    var result: Result<Data, Error>?
    NSFileCoordinator().coordinate(readingItemAt: file, options: [], error: &error) { url in
      result = Result { try BackupFile.read(url) }
    }
    if let error { throw error }
    guard let result else { throw BackupError.folder }
    return try result.get()
  }
}

@MainActor final class BackupManager: ObservableObject {
  private static let config = URL.applicationSupportDirectory.appendingPathComponent(
    "BackupLocation")
  @Published private(set) var target = try? JSONDecoder().decode(
    BackupTarget.self, from: Data(contentsOf: BackupManager.config))
  @Published var working = false
  @Published var message = ""
  @Published var failed = false
  private var lastAttempt: Date?
  private var queued: Task<Void, Never>?
  private var dirty = false
  private var background = UIBackgroundTaskIdentifier.invalid
  func persist(_ destination: BackupTarget) throws {
    var url = Self.config
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try JSONEncoder().encode(destination).write(
      to: url, options: [.atomic, .completeFileProtection])
    var flags = URLResourceValues()
    flags.isExcludedFromBackup = true
    try url.setResourceValues(flags)
    target = destination
  }
  func disable() throws {
    guard !working else { throw DriveError("Bitte warte auf die aktuelle Sicherung.") }
    queued?.cancel()
    if FileManager.default.fileExists(atPath: Self.config.path) {
      try FileManager.default.removeItem(at: Self.config)
    }
    dirty = false
    target = nil
    message = "Automatik aus. Bereits gespeicherte Dateien bleiben erhalten."
    failed = false
  }
  static func authenticate() async throws {
    let context = LAContext()
    guard
      try await context.evaluatePolicy(
        .deviceOwnerAuthentication,
        localizedReason: "SwipeClean-Sicherung mit Zugangsdaten verwalten.")
    else { throw BackupError.access }
  }
  func schedule(library: Library, drive: OneDrive, foreground: Bool = false) {
    guard target != nil else { return }
    if working {
      dirty = true
      return
    }
    if foreground && !dirty && !failed
      && Date().timeIntervalSince(target?.last ?? .distantPast) < 86400
    {
      return
    }
    dirty = true
    queued?.cancel()
    queued = Task {
      do { try await Task.sleep(for: .seconds(12)) } catch { return }
      guard !Task.isCancelled else { return }
      if library.busy || library.loading || library.analysis != nil {
        schedule(library: library, drive: drive)
        return
      }
      guard dirty else { return }
      await save(library, drive: drive)
    }
  }
  func leaving(_ library: Library, drive: OneDrive) {
    guard target != nil, !working, !library.busy, !library.loading else { return }
    guard dirty || Date().timeIntervalSince(lastAttempt ?? target?.last ?? .distantPast) > 60 else {
      return
    }
    queued?.cancel()
    guard background == .invalid else { return }
    background = UIApplication.shared.beginBackgroundTask(withName: "SwipeClean Backup") {
      [weak self] in self?.finishBackground()
    }
    Task {
      await save(library, drive: drive)
      finishBackground()
    }
  }
  private func finishBackground() {
    if background != .invalid {
      UIApplication.shared.endBackgroundTask(background)
      background = .invalid
    }
  }
  func save(_ library: Library, drive: OneDrive) async {
    guard let target, !working else { return }
    queued = nil
    dirty = false
    working = true
    lastAttempt = Date()
    defer {
      working = false
      if dirty { schedule(library: library, drive: drive) }
    }
    do {
      guard !library.loading && !library.busy else {
        throw DriveError("Bitte warte, bis SwipeClean fertig ist.")
      }
      let state = try await BackupState.capture(library, drive: drive)
      try state.validate()
      let next = try await Task.detached(priority: .utility) { try target.write(state) }.value
      try persist(next)
      message = "Verschlüsselt geschrieben und zurückgelesen. Prüfe den Upload in Dateien."
      failed = false
    } catch { report(error) }
  }
  func report(_ error: Error) {
    message = error.localizedDescription
    failed = true
  }
}

extension Notification.Name {
  static let backupChanged = Notification.Name("SwipeCleanBackupChanged")
}
