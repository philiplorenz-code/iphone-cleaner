import AuthenticationServices
import CryptoKit
import Security
import SwiftUI

struct DriveError: LocalizedError {
  let errorDescription: String?
  init(_ text: String) { errorDescription = text }
}

@MainActor
final class OneDrive: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {
  private let client = Bundle.main.object(forInfoDictionaryKey: "OneDriveClientID") as? String ?? ""
  private let scheme = "msauth." + (Bundle.main.bundleIdentifier ?? "")
  private let base = "https://login.microsoftonline.com/consumers/oauth2/v2.0/"
  private var redirect: String { scheme + "://auth" }
  private let scope = "offline_access https://graph.microsoft.com/Files.ReadWrite.AppFolder"
  private var auth: ASWebAuthenticationSession?
  private var token = ""
  private var until = Date.distantPast
  @Published var connected = false
  @Published var progress = ""
  @Published var notice: String?
  private var key: [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "SwipeClean.OneDrive", kSecAttrAccount as String: client,
    ]
  }
  var backupClient: String { client }
  func backupToken() throws -> String? {
    let value = try BackupKeys.read(key)
    if connected && value == nil { throw BackupError.vault }
    return value
  }
  func restoreToken(_ value: String) throws {
    guard refreshing == nil, auth == nil, !value.isEmpty else {
      throw DriveError("OneDrive-Anmeldung läuft oder ist ungültig.")
    }
    try saveToken(value)
    token = ""
    until = .distantPast
    notice = nil
    connected = true
  }
  private func saved() -> String? {
    var query = key
    query[kSecReturnData as String] = true
    var item: CFTypeRef?
    guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
      let bytes = item as? Data
    else { return nil }
    return String(data: bytes, encoding: .utf8)
  }
  override init() {
    super.init()
    connected = saved() != nil
  }
  func disconnect() {
    let status = SecItemDelete(key as CFDictionary)
    guard status == errSecSuccess || status == errSecItemNotFound else {
      notice = "Abmeldung fehlgeschlagen."
      return
    }
    connected = false
    NotificationCenter.default.post(name: .backupChanged, object: nil)
    token = ""
    until = .distantPast
  }
  func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
    UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first!
  }
  private func encode(_ params: [String: String]) -> String {
    params.map {
      $0.key + "=" + $0.value.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!
    }.joined(separator: "&")
  }
  func login() async {
    guard auth == nil else { return }
    notice = nil
    guard UUID(uuidString: client) != nil else {
      notice = "Die Microsoft-App-ID fehlt."
      return
    }
    let state = UUID().uuidString
    let verifier = UUID().uuidString + UUID().uuidString
    let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64EncodedString()
      .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
      .replacingOccurrences(of: "=", with: "")
    let params = [
      "client_id": client, "response_type": "code", "scope": scope, "redirect_uri": redirect,
      "state": state, "code_challenge": challenge, "code_challenge_method": "S256",
      "prompt": "select_account",
    ]
    let url = URL(string: base + "authorize?" + encode(params))!
    defer { auth = nil }
    do {
      let callback: URL = try await withCheckedThrowingContinuation { continuation in
        let session = ASWebAuthenticationSession(url: url, callbackURLScheme: scheme) {
          url, error in
          if let url {
            continuation.resume(returning: url)
          } else {
            continuation.resume(throwing: error ?? DriveError("Anmeldung abgebrochen."))
          }
        }
        auth = session
        session.presentationContextProvider = self
        if !session.start() {
          continuation.resume(throwing: DriveError("Anmeldung nicht verfügbar."))
        }
      }
      guard callback.host == "auth", callback.scheme == scheme,
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems,
        items.first(where: { $0.name == "state" })?.value == state,
        let code = items.first(where: { $0.name == "code" })?.value
      else { throw DriveError("Microsoft-Anmeldung wurde nicht bestätigt.") }
      try await exchange([
        "grant_type": "authorization_code", "code": code, "code_verifier": verifier,
        "redirect_uri": redirect,
      ])
    } catch { notice = error.localizedDescription }
  }
  private func exchange(_ params: [String: String]) async throws {
    var req = URLRequest(url: URL(string: base + "token")!)
    req.httpMethod = "POST"
    req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
    req.httpBody = Data(encode(params.merging(["client_id": client, "scope": scope]) { $1 }).utf8)
    let (data, response) = try await URLSession.shared.data(for: req)
    guard (response as? HTTPURLResponse)?.statusCode == 200,
      let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
      let access = json["access_token"] as? String,
      let refresh = json["refresh_token"] as? String ?? params["refresh_token"]
    else {
      throw DriveError("Microsoft konnte die Anmeldung nicht bestätigen. Bitte erneut verbinden.")
    }
    try saveToken(refresh)
    NotificationCenter.default.post(name: .backupChanged, object: nil)
    token = access
    until = Date().addingTimeInterval((json["expires_in"] as? Double ?? 3600) - 120)
    connected = true
  }
  private func saveToken(_ refresh: String) throws {
    var values: [String: Any] = [
      kSecValueData as String: Data(refresh.utf8),
      kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
    ]
    let result = SecItemUpdate(key as CFDictionary, values as CFDictionary)
    values.merge(key) { $1 }
    guard
      result == errSecSuccess
        || (result == errSecItemNotFound
          && SecItemAdd(values as CFDictionary, nil) == errSecSuccess)
    else { throw DriveError("Schlüsselbund nicht verfügbar.") }
  }
  private var refreshing: Task<Void, Error>?
  func authorize() async throws -> String {
    if let refreshing {
      try await refreshing.value
      return token
    }
    if until < Date() {
      guard let refresh = saved() else { throw DriveError("Bitte OneDrive verbinden.") }
      let task = Task {
        try await self.exchange(["grant_type": "refresh_token", "refresh_token": refresh])
      }
      refreshing = task
      defer { refreshing = nil }
      try await task.value
    }
    return token
  }
}

struct CloudCopy: Codable {
  let id: String
  let tag: String
}

struct DriveArchive {
  var transport: URLSession = .shared
  var gate: TransferGate? = nil
  func check(_ copy: CloudCopy) async throws {
    let json = try result(
      await transport.data(for: request("items/" + copy.id + "?$select=id,eTag,deleted")))
    guard json["deleted"] == nil, json["eTag"] as? String == copy.tag else {
      throw DriveError("Eine OneDrive-Datei hat sich geändert. Die Originale bleiben erhalten.")
    }
  }
  let token: String
  private let root = "https://graph.microsoft.com/v1.0/me/drive/"
  private func request(_ path: String) throws -> URLRequest {
    guard let url = URL(string: root + path) else { throw DriveError("OneDrive-Pfad ungültig.") }
    var r = URLRequest(url: url)
    r.allowsCellularAccess = !(UserDefaults.standard.object(forKey: "wifiOnly") as? Bool ?? true)
    r.cachePolicy = .reloadIgnoringLocalCacheData
    r.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
    return r
  }
  private func result(_ pair: (Data, URLResponse)) throws -> [String: Any] {
    let status = (pair.1 as? HTTPURLResponse)?.statusCode ?? 0
    guard (200...299).contains(status),
      let json = try JSONSerialization.jsonObject(with: pair.0) as? [String: Any]
    else {
      throw DriveError("OneDrive meldet Fehler \(status). Das Original bleibt erhalten.")
    }
    return json
  }
  private func id(_ data: [String: Any]) throws -> String {
    guard let value = data["id"] as? String,
      let escaped = value.addingPercentEncoding(withAllowedCharacters: .alphanumerics)
    else { throw DriveError("Datei-ID fehlt.") }
    return escaped
  }
  func rootID() async throws -> String {
    try id(result(await transport.data(for: request("special/approot"))))
  }
  func folder(date: Date?, base: String) async throws -> String {
    var parent = base
    let parts =
      date.map { d in
        let cal = Calendar(identifier: .gregorian)
        return [
          String(cal.component(.year, from: d)),
          String(format: "%02d", cal.component(.month, from: d)),
        ]
      } ?? ["Undatiert"]
    for name in parts {
      let path = "items/" + parent
      let query = try request(path + ":/" + name)
      var pair = try await transport.data(for: query)
      if (pair.1 as? HTTPURLResponse)?.statusCode == 404 {
        var create = try request(path + "/children")
        create.httpMethod = "POST"
        create.setValue("application/json", forHTTPHeaderField: "Content-Type")
        create.httpBody = try JSONSerialization.data(
          withJSONObject: [
            "name": name, "folder": [:], "@microsoft.graph.conflictBehavior": "fail",
          ] as [String: Any])
        pair = try await transport.data(for: create)
        if (pair.1 as? HTTPURLResponse)?.statusCode == 409 {
          pair = try await transport.data(for: query)
        }
      }
      let json = try result(pair)
      guard json["folder"] != nil else { throw DriveError("Der Zielordner ist blockiert.") }
      parent = try id(json)
    }
    return parent
  }
  // Consumes the temporary export before downloading the verification copy.
  func uploadTemporaryExport(_ file: URL, parent: String, expected: String) async throws
    -> CloudCopy
  {
    let invalid = CharacterSet(charactersIn: "/\\:*?\"<>|#%").union(.controlCharacters)
    let clean = file.lastPathComponent.components(separatedBy: invalid).joined(separator: "_")
    guard let name = clean.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else {
      throw DriveError("Ungültiger Dateiname.")
    }
    try await gate?.check()
    var create = try request("items/" + parent + ":/" + name + ":/createUploadSession")
    create.httpMethod = "POST"
    create.setValue("application/json", forHTTPHeaderField: "Content-Type")
    create.httpBody = try JSONSerialization.data(withJSONObject: [
      "item": ["@microsoft.graph.conflictBehavior": "fail"]
    ])
    let session = try result(await transport.data(for: create))
    guard let raw = session["uploadUrl"] as? String, let url = URL(string: raw),
      url.scheme == "https"
    else { throw DriveError("Kein sicheres Uploadziel.") }
    let handle = try FileHandle(forReadingFrom: file)
    defer { try? handle.close() }
    let length = try handle.seekToEnd()
    try handle.seek(toOffset: 0)
    var offset: UInt64 = 0
    var item: String?
    var tag: String?
    while let chunk = try handle.read(upToCount: 10 * 1024 * 1024), !chunk.isEmpty {
      try Task.checkCancellation()
      try await gate?.check()
      var put = URLRequest(url: url)
      put.httpMethod = "PUT"
      put.allowsCellularAccess = transport.configuration.allowsCellularAccess
      let next = offset + UInt64(chunk.count)
      put.setValue("bytes \(offset)-\(next-1)/\(length)", forHTTPHeaderField: "Content-Range")
      let pair = try await transport.upload(for: put, from: chunk)
      let json = try result(pair)
      if next == length {
        item = try id(json)
        tag = json["eTag"] as? String
        guard json["name"] as? String == clean else {
          throw DriveError("Dateiname auf OneDrive weicht ab.")
        }
      }
      offset = next
    }
    guard let item, let tag, offset == length else { throw DriveError("Upload unvollständig.") }
    try handle.close()
    try FileManager.default.removeItem(at: file)
    try await gate?.check()
    let (copy, response) = try await transport.download(
      for: request("items/" + item + "/content"))
    defer { try? FileManager.default.removeItem(at: copy) }
    let actual = try await Task.detached { try digest(copy) }.value
    guard (response as? HTTPURLResponse)?.statusCode == 200, actual == expected else {
      throw DriveError("OneDrive-Kopie stimmt nicht mit dem Original überein.")
    }
    return CloudCopy(id: item, tag: tag)
  }
}
