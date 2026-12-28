import Contacts
import ContactsUI
import SwiftUI

struct People: View {
  @State var list = [CNContact]()
  @State var duplicate = Set<String>()
  @State var mode = "Alle"
  @State var query = ""
  @State var status = ""
  @State var matches = [String: [CNContact]]()
  let store = CNContactStore()
  static func digits(_ number: String) -> String {
    var value = number.filter(\.isNumber)
    if value.hasPrefix("00") {
      value = String(value.dropFirst(2))
    } else if value.hasPrefix("0") {
      value = "49" + value.dropFirst()
    }
    return value
  }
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
    do {
      guard try await store.requestAccess(for: .contacts) else {
        status = "Kontaktzugriff in den Einstellungen erlauben."
        return
      }
      let rows = try await Task.detached {
        let req = CNContactFetchRequest(keysToFetch: [
          CNContactGivenNameKey as NSString, CNContactFamilyNameKey as NSString,
          CNContactJobTitleKey as NSString,
          CNContactFormatter.descriptorForRequiredKeys(for: .fullName),
          CNContactPhoneNumbersKey as NSString, CNContactEmailAddressesKey as NSString,
          CNContactOrganizationNameKey as NSString, CNContactUrlAddressesKey as NSString,
        ])
        req.sortOrder = .userDefault
        var rows = [CNContact]()
        try CNContactStore().enumerateContacts(with: req) { c, _ in rows.append(c) }
        return rows
      }.value
      var index = [String: Set<String>]()
      for c in rows {
        for phone in c.phoneNumbers {
          let value = Self.digits(phone.value.stringValue)
          if value.count >= 7 { index[value, default: []].insert(c.identifier) }
        }
        for email in c.emailAddresses {
          let value = (email.value as String).lowercased()
          if !value.isEmpty { index[value, default: []].insert(c.identifier) }
        }
      }
      let byID = Dictionary(uniqueKeysWithValues: rows.map { ($0.identifier, $0) })
      var mapping = [String: Set<String>]()
      for group in index.values where group.count > 1 {
        for id in group { mapping[id, default: []].formUnion(group.subtracting([id])) }
      }
      matches = mapping.mapValues { $0.compactMap { byID[$0] } }
      duplicate = Set(index.values.filter { $0.count > 1 }.flatMap { $0 })
      list = rows
      status = ""
    } catch { status = error.localizedDescription }
  }
  var body: some View {
    List {
      Picker("Ansicht", selection: $mode) {
        ForEach(["Alle", "Dubletten", "Lücken"], id: \.self) { Text($0) }
      }.pickerStyle(.segmented)
      Text("\(list.count) Kontakte · \(duplicate.count) mit Überschneidungen").font(.footnote)
      if !status.isEmpty { Text(status) }
      if list.isEmpty { Button("Kontakte prüfen") { Task { await load() } } }
      ForEach(
        list.filter { c in
          let hit =
            query.isEmpty
            || (Self.title(c) + " " + c.organizationName + " "
              + c.emailAddresses.map { $0.value as String }.joined(separator: " "))
              .localizedCaseInsensitiveContains(query)
          return hit
            && (mode == "Alle"
              || (mode == "Dubletten" ? duplicate.contains(c.identifier) : !issues(c).isEmpty))
        }, id: \.identifier
      ) { c in
        NavigationLink {
          Person(contact: c, store: store, matches: matches[c.identifier] ?? [])
        } label: {
          VStack(alignment: .leading) {
            Text(Self.title(c))
            Text(issues(c).joined(separator: " · ")).font(.caption).foregroundStyle(.secondary)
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
  let matches: [CNContact]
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
      if !matches.isEmpty {
        Section("Daten aus möglichen Dubletten ergänzen") {
          ForEach(matches, id: \.identifier) { other in
            Button(People.title(other)) {
              let merged = contact.mutableCopy() as! CNMutableContact
              for phone in other.phoneNumbers
              where !merged.phoneNumbers.contains(where: {
                People.digits($0.value.stringValue) == People.digits(phone.value.stringValue)
              }) {
                merged.phoneNumbers.append(CNLabeledValue(label: phone.label, value: phone.value))
              }
              for email in other.emailAddresses
              where !merged.emailAddresses.contains(where: {
                $0.value.lowercased == email.value.lowercased
              }) {
                merged.emailAddresses.append(CNLabeledValue(label: email.label, value: email.value))
              }
              if merged.givenName.isEmpty { merged.givenName = other.givenName }
              if merged.familyName.isEmpty { merged.familyName = other.familyName }
              if merged.organizationName.isEmpty {
                merged.organizationName = other.organizationName
              }
              if merged.jobTitle.isEmpty { merged.jobTitle = other.jobTitle }
              edit = merged
            }
          }
          Text("Der zweite Kontakt bleibt erhalten. Vergleiche die Angaben vor dem Speichern.")
            .font(.footnote)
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
              ? item.settingValue(CNPhoneNumber(stringValue: "+" + People.digits(raw))) : item
          }
          let detector = try? NSDataDetector(
            types: NSTextCheckingResult.CheckingType.phoneNumber.rawValue
              | NSTextCheckingResult.CheckingType.link.rawValue)
          for match in detector?.matches(
            in: signature, range: NSRange(signature.startIndex..., in: signature)) ?? []
          {
            if let phone = match.phoneNumber,
              !c.phoneNumbers.contains(where: {
                People.digits($0.value.stringValue) == People.digits(phone)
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
      .sheet(isPresented: Binding(get: { edit != nil }, set: { if !$0 { edit = nil } })) {
        if let edit { ContactReview(onSave: { dismiss() }, contact: edit, store: store) }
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
