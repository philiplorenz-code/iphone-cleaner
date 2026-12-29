import Foundation
import SQLite3

struct MediaVersion: Codable, Equatable {
  let modified: Date?
  let width: Int
  let height: Int
  let duration: Double
  let type: Int
}

struct VisualFeatures: Codable {
  let signature: UInt64
  let sharpness: Int
}

struct DocumentHint: Codable {
  let tag: String
  let document: Bool
}

struct AnalysisRecord: Codable {
  let version: MediaVersion
  var bytes: Int64?
  var features: VisualFeatures?
  var hint: DocumentHint?
  var messenger: Bool?
  var subjects: [String]?
}

// Single writer, owned by Library on the main actor. Only changed rows go to disk.
final class AnalysisCache {
  var onWrite: (() -> Void)?
  private var db: OpaquePointer?
  private var changes = Set<String>()
  private(set) var rows = [String: AnalysisRecord]()
  private(set) var failed = false

  init(directory: URL = URL.applicationSupportDirectory.appendingPathComponent("Analysis")) {
    do {
      var folder = directory
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      try folder.setResourceValues(values)
      let path = folder.appendingPathComponent("analysis-v1.sqlite").path
      guard sqlite3_open(path, &db) == SQLITE_OK,
        execute("CREATE TABLE IF NOT EXISTS media (id TEXT PRIMARY KEY, result BLOB NOT NULL)")
      else {
        failed = true
        return
      }
      var stmt: OpaquePointer?
      guard sqlite3_prepare_v2(db, "SELECT id,result FROM media", -1, &stmt, nil) == SQLITE_OK
      else {
        failed = true
        return
      }
      defer { sqlite3_finalize(stmt) }
      let decoder = JSONDecoder()
      while sqlite3_step(stmt) == SQLITE_ROW {
        guard let key = sqlite3_column_text(stmt, 0), let bytes = sqlite3_column_blob(stmt, 1)
        else { continue }
        let id = String(cString: key)
        let data = Data(bytes: bytes, count: Int(sqlite3_column_bytes(stmt, 1)))
        if let row = try? decoder.decode(AnalysisRecord.self, from: data) {
          rows[id] = row
        } else {
          changes.insert(id)
        }
      }
    } catch { failed = true }
  }

  deinit { sqlite3_close(db) }

  private func execute(_ sql: String) -> Bool {
    sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK
  }

  func reconcile(_ versions: [String: MediaVersion]) {
    for id in Array(rows.keys) {
      if rows[id]?.version != versions[id] || versions[id]?.modified == nil {
        rows.removeValue(forKey: id)
        changes.insert(id)
      }
    }
    flush()
  }

  func update(_ id: String, version: MediaVersion, edit: (inout AnalysisRecord) -> Void) {
    var row = rows[id] ?? AnalysisRecord(version: version)
    if row.version != version { row = AnalysisRecord(version: version) }
    edit(&row)
    rows[id] = row
    changes.insert(id)
    if changes.count >= 64 { flush() }
  }

  func flush() {
    guard !changes.isEmpty, db != nil else { return }
    guard execute("BEGIN IMMEDIATE") else {
      failed = true
      return
    }
    var write: OpaquePointer?
    var remove: OpaquePointer?
    var committed = false
    defer {
      sqlite3_finalize(write)
      sqlite3_finalize(remove)
      if !committed { _ = execute("ROLLBACK") }
      failed = !committed
    }
    guard
      sqlite3_prepare_v2(db, "INSERT OR REPLACE INTO media VALUES(?,?)", -1, &write, nil)
        == SQLITE_OK,
      sqlite3_prepare_v2(db, "DELETE FROM media WHERE id=?", -1, &remove, nil) == SQLITE_OK
    else { return }
    let copy = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    let encoder = JSONEncoder()
    for id in changes {
      let stmt = rows[id] == nil ? remove : write
      sqlite3_reset(stmt)
      guard sqlite3_bind_text(stmt, 1, id, -1, copy) == SQLITE_OK else { return }
      if let row = rows[id] {
        guard let data = try? encoder.encode(row),
          data.withUnsafeBytes({ sqlite3_bind_blob(stmt, 2, $0.baseAddress, Int32($0.count), copy) }
          ) == SQLITE_OK
        else { return }
      }
      guard sqlite3_step(stmt) == SQLITE_DONE else { return }
    }
    committed = execute("COMMIT")
    if committed {
      changes.removeAll()
      onWrite?()
    }
  }
}
