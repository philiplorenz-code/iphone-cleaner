import Contacts
import ContactsUI
import SwiftUI

struct People: View {
  @State var list = [CNContact]()
  @State var duplicate = Set<String>()
  @State var mode = "Alle"
  @State var query = ""
  @State var status = ""
  @State var pairs = [ContactPair]()
  @State var notice = ""
  @State var requestID = UUID()
  let store = CNContactStore()
  static func title(_ c: CNContact) -> String {
    CNContactFormatter.string(from: c, style: .fullName) ?? c.emailAddresses.first.map {
      $0.value as String
    } ?? c.phoneNumbers.first?.value.stringValue ?? "Ohne Namen"
  }
  func issues(_ c: CNContact) -> [String] {
    var a = [String]()
    if duplicate.contains(c.identifier) { a.append("Gleiche Nummer oder E-Mail") }
    if c.givenName.isEmpty && c.familyName.isEmpty { a.append("Name fehlt") }
    if c.phoneNumbers.isEmpty { a.append("Kein Telefon") }
    if c.emailAddresses.isEmpty { a.append("Keine E-Mail") }
    if c.emailAddresses.contains(where: { !$0.value.contains("@") }) { a.append("E-Mail prüfen") }
    return a
  }
  func load() async {
    let current = UUID()
    requestID = current
    do {
      guard try await store.requestAccess(for: .contacts) else {
        list = []
        pairs = []
        duplicate = []
        status = "Kontaktzugriff in den Einstellungen erlauben."
        return
      }
      let (rows, found) = try await Task.detached {
        let req = CNContactFetchRequest(keysToFetch: ContactPair.fields)
        req.sortOrder = .userDefault
        var rows = [CNContact]()
        try CNContactStore().enumerateContacts(with: req) { c, _ in rows.append(c) }
        return (rows, ContactPair.pairs(rows))
      }.value
      guard requestID == current else { return }
      pairs = found
      duplicate = Set(found.flatMap(\.id))
      list = rows
      status = ""
    } catch { status = error.localizedDescription }
  }
  func matches(_ c: CNContact) -> Bool {
    let fields =
      [Self.title(c), c.organizationName] + c.emailAddresses.map { $0.value as String }
      + c.phoneNumbers.map { $0.value.stringValue }
    return query.isEmpty || fields.joined(separator: " ").localizedCaseInsensitiveContains(query)
  }
  func saved(_ message: String) {
    notice = message
    Task { await load() }
  }
  var body: some View {
    List {
      Picker("Ansicht", selection: $mode) {
        ForEach(["Alle", "Dubletten", "Lücken"], id: \.self) { Text($0) }
      }.pickerStyle(.segmented)
      Text("\(list.count) Kontakte · \(duplicate.count) mit Überschneidungen").font(.footnote)
      if !status.isEmpty { Text(status) }
      if list.isEmpty { Button("Kontakte prüfen") { Task { await load() } } }
      if !notice.isEmpty { Label(notice, systemImage: "checkmark.circle").font(.footnote) }
      if mode == "Dubletten" {
        Text("Tippe auf ein Paar und wähle, wer bleibt. Ohne Bestätigung wird nichts gelöscht.")
          .font(.subheadline)
        if pairs.isEmpty && !list.isEmpty { Text("Keine möglichen Dubletten gefunden.") }
        ForEach(pairs.filter { matches($0.a) || matches($0.b) }) { pair in
          NavigationLink {
            CompareContacts(pair: pair, store: store, onSaved: saved)
          } label: {
            VStack(alignment: .leading, spacing: 4) {
              Text("A · " + Self.title(pair.a)).bold()
              Text("B · " + Self.title(pair.b)).bold()
              Text(pair.shared.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
            }
          }
        }
      } else {
        ForEach(
          list.filter { matches($0) && (mode == "Alle" || !issues($0).isEmpty) }, id: \.identifier
        ) { c in
          NavigationLink {
            Person(
              contact: c, store: store, pairs: pairs.filter { $0.id.contains(c.identifier) },
              onSaved: saved)
          } label: {
            VStack(alignment: .leading) {
              Text(Self.title(c))
              Text(issues(c).joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
            }
          }
        }
      }
    }.navigationTitle("Kontakte").searchable(text: $query).task { await load() }.refreshable {
      await load()
    }
  }
}
struct Person: View {
  let contact: CNContact
  let store: CNContactStore
  let pairs: [ContactPair]
  let onSaved: (String) -> Void
  @State private var compare: ContactPair?
  @State private var changed = false
  @State var edit: CNMutableContact?
  @Environment(\.dismiss) var dismiss
  @State var signature = ""
  var domain: String? {
    guard let mail = contact.emailAddresses.first?.value as String?,
      let d = mail.split(separator: "@").last?.lowercased(), d.contains("."),
      ![
        "gmail.com", "icloud.com", "outlook.com", "gmx.de", "web.de", "hotmail.com", "yahoo.com",
        "me.com",
      ].contains(d)
    else { return nil }
    return try? Services.host(d)
  }
  var body: some View {
    Form {
      Section("Gespeichert") {
        ForEach(contact.phoneNumbers, id: \.identifier) { Text($0.value.stringValue) }
        ForEach(contact.emailAddresses, id: \.identifier) { Text($0.value as String) }
        Text(contact.organizationName)
      }
      if !pairs.isEmpty {
        Section("Mögliche Dubletten") {
          ForEach(pairs) { pair in
            let other = pair.a.identifier == contact.identifier ? pair.b : pair.a
            Button("Mit " + People.title(other) + " vergleichen") { compare = pair }
          }
        }
      }
      Section("Vorschläge prüfen") {
        TextField(
          "Signatur für weitere Nummern und Links einfügen", text: $signature, axis: .vertical)
        if let domain, contact.urlAddresses.isEmpty { Text("Mögliche Website · https://" + domain) }
        Text(
          "Deutsche Ortsvorwahl 0 wird im Vorschlag durch +49 ersetzt. Nur nach Prüfung sichern."
        ).font(.footnote)
        Button("Bearbeiten mit Vorschlägen") {
          let c = contact.mutableCopy() as! CNMutableContact
          if let domain, c.urlAddresses.isEmpty {
            c.urlAddresses = [
              CNLabeledValue(
                label: CNLabelURLAddressHomePage, value: ("https://" + domain) as NSString)
            ]
          }
          c.phoneNumbers = c.phoneNumbers.map { item in
            let raw = item.value.stringValue
            return raw.hasPrefix("0") && !raw.hasPrefix("00") && raw.filter(\.isNumber).count >= 7
              ? item.settingValue(CNPhoneNumber(stringValue: "+" + ContactPair.digits(raw))) : item
          }
          let detector = try? NSDataDetector(
            types: NSTextCheckingResult.CheckingType.phoneNumber.rawValue
              | NSTextCheckingResult.CheckingType.link.rawValue)
          for match in detector?.matches(
            in: signature, range: NSRange(signature.startIndex..., in: signature)) ?? []
          {
            if let phone = match.phoneNumber,
              !c.phoneNumbers.contains(where: {
                ContactPair.digits($0.value.stringValue) == ContactPair.digits(phone)
              })
            {
              c.phoneNumbers.append(
                CNLabeledValue(label: CNLabelWork, value: CNPhoneNumber(stringValue: phone)))
            }
            if let url = match.url {
              if url.scheme == "mailto" {
                let email = url.path
                if !c.emailAddresses.contains(where: {
                  ($0.value as String).lowercased() == email.lowercased()
                }) {
                  c.emailAddresses.append(
                    CNLabeledValue(label: CNLabelWork, value: email as NSString))
                }
              } else if ["http", "https"].contains(url.scheme ?? "") {
                c.urlAddresses.append(
                  CNLabeledValue(label: CNLabelWork, value: url.absoluteString as NSString))
              }
            }
          }
          edit = c
        }
      }
    }.navigationTitle(People.title(contact))
      .sheet(item: $compare, onDismiss: { if changed { dismiss() } }) { pair in
        NavigationStack {
          CompareContacts(pair: pair, store: store) { message in
            changed = true
            onSaved(message)
          }
        }
      }
      .sheet(isPresented: Binding(get: { edit != nil }, set: { if !$0 { edit = nil } })) {
        if let edit {
          ContactReview(
            onSave: {
              onSaved("Änderungen gespeichert.")
              dismiss()
            }, contact: edit, store: store)
        }
      }
  }
}
struct ContactReview: View {
  let onSave: () -> Void
  var contact: CNMutableContact
  let store: CNContactStore
  @Environment(\.dismiss) var dismiss
  @State var error = ""
  var body: some View {
    NavigationStack {
      Form {
        Text("Prüfe alle Vorschläge. Mit Sichern übernimmst du alle angezeigten Werte.")
        ForEach(contact.phoneNumbers, id: \.identifier) { Text($0.value.stringValue) }
        ForEach(contact.emailAddresses, id: \.identifier) { Text($0.value as String) }
        ForEach(contact.urlAddresses, id: \.identifier) { Text($0.value as String) }
        TextField("Vorname", text: $draftGiven)
        TextField("Nachname", text: $draftFamily)
        TextField("Firma", text: $company)
        TextField("Position", text: $role)
        if !error.isEmpty { Text(error) }
      }.navigationTitle("Änderungen prüfen").toolbar {
        ToolbarItem(placement: .cancellationAction) { Button("Abbrechen") { dismiss() } }
        ToolbarItem(placement: .confirmationAction) {
          Button("Sichern") {
            contact.givenName = draftGiven
            contact.familyName = draftFamily
            contact.organizationName = company
            contact.jobTitle = role
            let request = CNSaveRequest()
            request.update(contact)
            do {
              try store.execute(request)
              dismiss()
              onSave()
            } catch { self.error = error.localizedDescription }
          }
        }
      }
    }.onAppear {
      draftGiven = contact.givenName
      draftFamily = contact.familyName
      company = contact.organizationName
      role = contact.jobTitle
    }
  }
  @State var draftGiven = ""
  @State var draftFamily = ""
  @State var company = ""
  @State var role = ""
}
