import CryptoKit
import Foundation

enum BackupError: LocalizedError {
  case invalid, key, folder, vault, large, mismatch, access
  var errorDescription: String? {
    switch self {
    case .invalid: "Ungültige, beschädigte oder nicht unterstützte Sicherung."
    case .key: "Zum Öffnen brauchst du den passenden Wiederherstellungscode."
    case .folder: "Der Ordner ist nicht erreichbar. Bitte in Dateien erneut auswählen."
    case .vault: "Schlüsselbund nicht verfügbar. Entsperre dein iPhone und versuche es erneut."
    case .large: "Diese Sicherung überschreitet das Größenlimit von 256 MB."
    case .mismatch: "Die gespeicherte Sicherung konnte nicht bestätigt werden."
    case .access: "Zum Einrichten und Wiederherstellen ist der Gerätecode oder Face ID nötig."
    }
  }
}

enum BackupFile {
  private static let header = Data("SwipeClean.v1\n".utf8)
  static let limit = 256 * 1024 * 1024
  static func newCode() -> String {
    SymmetricKey(size: .bits256).withUnsafeBytes { Data($0).base64EncodedString() }
  }
  static func keyID(_ code: String) throws -> String {
    guard let bytes = Data(base64Encoded: code), bytes.count == 32 else { throw BackupError.key }
    return SHA256.hash(data: bytes).prefix(16).map { String(format: "%02x", $0) }.joined()
  }
  static func identifier(_ file: Data) throws -> String {
    guard file.count <= limit else { throw BackupError.large }
    guard file.starts(with: header), file.count >= header.count + 32 + 28,
      let id = String(data: file.dropFirst(header.count).prefix(32), encoding: .ascii),
      id.allSatisfy({ $0.isHexDigit })
    else { throw BackupError.invalid }
    return id
  }
  static func encrypt<T: Encodable>(_ value: T, code: String) throws -> Data {
    let prefix = header + Data(try keyID(code).utf8)
    let encoder = PropertyListEncoder()
    encoder.outputFormat = .binary
    let data = try encoder.encode(value)
    guard data.count + prefix.count + 28 <= limit else { throw BackupError.large }
    guard let bytes = Data(base64Encoded: code),
      let sealed = try AES.GCM.seal(data, using: SymmetricKey(data: bytes), authenticating: prefix)
        .combined
    else { throw BackupError.invalid }
    return prefix + sealed
  }
  static func decrypt<T: Decodable>(_ type: T.Type, from file: Data, code: String) throws -> T {
    guard try identifier(file) == keyID(code), let bytes = Data(base64Encoded: code) else {
      throw BackupError.key
    }
    let size = header.count + 32
    do {
      let box = try AES.GCM.SealedBox(combined: file.dropFirst(size))
      let data = try AES.GCM.open(
        box, using: SymmetricKey(data: bytes), authenticating: file.prefix(size))
      return try PropertyListDecoder().decode(type, from: data)
    } catch { throw BackupError.invalid }
  }

  static func read(_ url: URL) throws -> Data {
    let handle = try FileHandle(forReadingFrom: url)
    defer { try? handle.close() }
    guard try handle.seekToEnd() <= limit else { throw BackupError.large }
    try handle.seek(toOffset: 0)
    return try handle.readToEnd() ?? Data()
  }

  // Alternate slots. The last confirmed file is never the target of the next write.
  static func write<T: Codable>(_ value: T, code: String, to url: URL) throws {
    let data = try encrypt(value, code: code)
    try data.write(to: url, options: .atomic)
    let stored = try read(url)
    guard stored == data else { throw BackupError.mismatch }
    _ = try decrypt(T.self, from: stored, code: code)
  }
}
