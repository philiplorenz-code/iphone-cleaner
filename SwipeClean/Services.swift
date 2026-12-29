import Security
import SwiftUI

enum Vault {
  static func query(_ name: String) -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "SwipeClean.Services", kSecAttrAccount as String: name,
    ]
  }
  static func get(_ name: String) -> String {
    var q = query(name)
    q[kSecReturnData as String] = true
    var value: CFTypeRef?
    guard SecItemCopyMatching(q as CFDictionary, &value) == errSecSuccess, let data = value as? Data
    else { return "" }
    return String(decoding: data, as: UTF8.self)
  }
  static func set(_ name: String, _ text: String) throws {
    let q = query(name)
    let values =
      [
        kSecValueData as String: Data(text.utf8),
        kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
      ] as [String: Any]
    var result = SecItemUpdate(q as CFDictionary, values as CFDictionary)
    if result == errSecItemNotFound {
      result = SecItemAdd(q.merging(values) { $1 } as CFDictionary, nil)
    }
    guard result == errSecSuccess else { throw DriveError("Schlüsselbund nicht verfügbar.") }
  }
}
struct SecretRow: View {
  let name: String
  @State var text = ""
  @State private var message = ""
  var body: some View {
    SecureField(name + " · Schlüssel", text: $text).autocorrectionDisabled()
      .textInputAutocapitalization(.never)
    HStack {
      Button("Speichern") {
        do {
          try Vault.set(name, text.trimmingCharacters(in: .whitespacesAndNewlines))
          text = ""
          NotificationCenter.default.post(name: .backupChanged, object: nil)
          message = "Gespeichert"
        } catch { message = error.localizedDescription }
      }.disabled(text.isEmpty)
      Spacer()
      Button("Entfernen", role: .destructive) {
        SecItemDelete(Vault.query(name) as CFDictionary)
        NotificationCenter.default.post(name: .backupChanged, object: nil)
        message = "Entfernt"
      }
    }.buttonStyle(.borderless)
    Text(
      message.isEmpty
        ? (Vault.get(name).isEmpty ? "Kein Schlüssel" : "Im Schlüsselbund gespeichert") : message
    ).font(.caption)
  }
}
enum Services {
  static var paperHost: String {
    UserDefaults.standard.string(forKey: "paperHost") ?? Bundle.main.object(
      forInfoDictionaryKey: "PaperlessDefault") as? String ?? ""
  }
  static func host(_ raw: String) throws -> String {
    let value = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard !value.isEmpty, value.range(of: "^[a-z0-9.-]+$", options: .regularExpression) != nil,
      URL(string: "https://" + value)?.host == value
    else { throw DriveError("Bitte nur den HTTPS-Hostnamen eintragen.") }
    return value
  }
  static func post(
    _ url: URL, key: String, header: String, body: Data, mime: String = "application/json"
  ) async throws -> Data {
    guard !key.isEmpty else { throw DriveError("Schlüssel unter Einstellungen hinterlegen.") }
    var req = URLRequest(url: url)
    req.httpMethod = "POST"
    req.setValue(key, forHTTPHeaderField: header)
    req.setValue(mime, forHTTPHeaderField: "Content-Type")
    req.httpBody = body
    let session = URLSession(configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)
    defer { session.finishTasksAndInvalidate() }
    let (data, response) = try await session.data(for: req)
    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
    guard (200...299).contains(status) else {
      throw DriveError("Anfrage fehlgeschlagen (HTTP \(status)). Bitte Zugang und Ziel prüfen.")
    }
    return data
  }
  static func decision(_ text: String, question: String, provider: String) async throws -> Double {
    let microsoft = provider == "Microsoft"
    let key = Vault.get(provider)
    guard !key.isEmpty else {
      throw DriveError("Bitte zuerst den Schlüssel in den Einstellungen speichern.")
    }
    let url: URL
    let input: [String: Any]
    if microsoft {
      let host = try host(UserDefaults.standard.string(forKey: "foundry") ?? "")
      guard
        [".services.ai.azure.com", ".cognitiveservices.azure.com", ".openai.azure.com"].contains(
          where: { host.hasSuffix($0) })
      else { throw DriveError("Bitte deinen Microsoft-Foundry-Host prüfen.") }
      url = URL(string: "https://" + host + "/providers/microsoft/v1/systemone")!
      input = [
        "model": UserDefaults.standard.string(forKey: "deployment") ?? "microsoft-decision-1.1",
        "state": text, "questions": ["check": ["type": "noul", "instructions": question]],
      ]
    } else {
      url = URL(string: "https://api.openai.com/v1/decisions")!
      input = [
        "model": "gpt-6-luna",
        "input": [["role": "user", "content": [["type": "input_text", "text": text]]]],
        "questions": [["name": "check", "type": "predicate", "instructions": question]],
      ]
    }
    let data = try await post(
      url, key: microsoft ? key : "Bearer " + key, header: microsoft ? "api-key" : "Authorization",
      body: JSONSerialization.data(withJSONObject: input))
    let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any]
    let value =
      microsoft
      ? (obj?["answers"] as? [String: [String: Any]])?["check"]?["noul"]
      : (obj?["answers"] as? [[String: Any]])?.first?["probability"]
    guard let p = value as? Double, (0...1).contains(p) else {
      throw DriveError("Keine auswertbare Antwort.")
    }
    return p
  }
}
final class NoRedirect: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping (URLRequest?) -> Void
  ) { completionHandler(nil) }
}
struct ServiceSettings: View {
  @AppStorage("provider") var provider = "Aus"
  @AppStorage("foundry") var foundry = ""
  @AppStorage("deployment") var deployment = "microsoft-decision-1.1"
  @AppStorage("paperHost") var paperHost =
    Bundle.main.object(forInfoDictionaryKey: "PaperlessDefault") as? String ?? ""
  var body: some View {
    Form {
      NavigationLink {
        BackupView()
      } label: {
        Label("App-Backup & Wiederherstellung", systemImage: "lock.icloud")
      }
      NavigationLink("Aufräumregeln & Lernen") { CleanupSettings() }
      Section("KI für einzelne Prüfungen") {
        Picker("Anbieter", selection: $provider) {
          Text("Aus").tag("Aus")
          Text("Microsoft Decision 1.1").tag("Microsoft")
          Text("OpenAI · GPT-6 Luna").tag("OpenAI")
        }
        Text(
          "Nur bestätigte Textauszüge werden übertragen. API-Aufrufe können Kosten verursachen. Vorschläge lösen keine Aktionen aus."
        ).font(.footnote)
      }
      Section("OpenAI") { SecretRow(name: "OpenAI") }
      Section("Microsoft Foundry") {
        TextField("Host ohne https://", text: $foundry)
        TextField("Deployment", text: $deployment)
        SecretRow(name: "Microsoft")
      }
      Section("Paperless-ngx") {
        TextField("Host ohne https://", text: $paperHost)
        SecretRow(name: "Paperless")
      }
    }.textInputAutocapitalization(.never).autocorrectionDisabled().navigationTitle("Dienste")
  }
}
struct Insight: View {
  let text: String
  let question: String
  @AppStorage("provider") var provider = "Aus"
  @State var show = false
  @State var result = ""
  var excerpt: String { String(text.prefix(1800)) }
  var body: some View {
    if provider != "Aus" && !text.isEmpty {
      Button("KI-Einschätzung", systemImage: "sparkles") { show = true }
        .alert("Text an \(provider) senden?", isPresented: $show) {
          Button("Abbrechen", role: .cancel) {}
          Button("Senden") {
            Task {
              result = "Prüfe …"
              do {
                let p = try await Services.decision(excerpt, question: question, provider: provider)
                result = question + " · " + p.formatted(.percent.precision(.fractionLength(0)))
              } catch { result = error.localizedDescription }
            }
          }
        } message: {
          Text(question + "\n\n" + excerpt)
        }
      if !result.isEmpty { Text(result).font(.footnote) }
    }
  }
}
