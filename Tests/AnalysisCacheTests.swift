import Foundation

@main struct CacheTests {
  static func main() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    let v = MediaVersion(modified: Date(), width: 100, height: 10, duration: 1.75, type: 1)
    let edit = MediaVersion(
      modified: Date(timeIntervalSince1970: 0), width: 100, height: 10, duration: 1.75, type: 1)
    do {
      let cache = AnalysisCache(directory: dir)
      for n in 0..<130 {
        cache.update("id\(n)", version: v) { $0.bytes = 6_000_000_000 }
      }
      cache.update("id0", version: v) {
        $0.features = VisualFeatures(signature: .max, sharpness: 1234)
        $0.subjects = ["beach", "dog"]
        $0.hint = DocumentHint(tag: "Text", document: false)
      }
      cache.flush()
      precondition(!cache.failed)
    }
    do {
      let cache = AnalysisCache(directory: dir)
      precondition(cache.rows.count == 130)
      cache.reconcile(["id0": v, "id1": edit])
      precondition(cache.rows.count == 1)
      precondition(cache.rows["id0"]?.bytes == 6_000_000_000)
      precondition(cache.rows["id0"]?.features?.signature == UInt64.max)
      precondition(cache.rows["id0"]?.subjects == ["beach", "dog"])
      precondition(cache.rows["id0"]?.hint?.document == false)
      cache.update("id0", version: edit) { $0.bytes = 1 }
      cache.flush()
    }
    let reopened = AnalysisCache(directory: dir)
    precondition(reopened.rows.count == 1 && reopened.rows["id0"]?.features == nil)
    precondition(reopened.rows["id0"]?.subjects == nil)
    reopened.reconcile([:])
    precondition(AnalysisCache(directory: dir).rows.isEmpty)
    print("Cache persistence, batching, edits, removal and reset passed")
  }
}
