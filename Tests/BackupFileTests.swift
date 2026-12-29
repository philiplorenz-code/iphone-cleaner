import Foundation

struct Example: Codable, Equatable {
  let key: String
  let data: [String: UInt64]
  let date: Date
}
@main struct BackupFileTests {
  static func main() throws {
    let code = BackupFile.newCode()
    let example = Example(
      key: "test-token-never-plaintext", data: ["signature": .max], date: Date())
    let a = try BackupFile.encrypt(example, code: code)
    let b = try BackupFile.encrypt(example, code: code)
    precondition(a != b && a.range(of: Data(example.key.utf8)) == nil)
    let result = try BackupFile.decrypt(Example.self, from: a, code: code)
    precondition(result == example)
    var damaged = a
    damaged[damaged.count - 1] ^= 1
    for (file, key) in [
      (a, BackupFile.newCode()), (damaged, code), (Data(a.prefix(40)), code), (Data(), code),
    ] {
      do {
        _ = try BackupFile.decrypt(Example.self, from: file, code: key)
        fatalError("accepted wrong key or broken file")
      } catch is BackupError {}
    }
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: url) }
    try BackupFile.write(example, code: code, to: url)
    let reopened = try BackupFile.decrypt(Example.self, from: BackupFile.read(url), code: code)
    precondition(reopened == example)
    print("Encrypted backup roundtrip, wrong code, tampering and truncated files passed")
  }
}
