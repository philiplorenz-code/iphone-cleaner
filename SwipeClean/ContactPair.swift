import Contacts
import Foundation

struct ContactPair: Identifiable {
  let a: CNContact
  let b: CNContact
  var id: [String] { [a.identifier, b.identifier] }
  static func digits(_ number: String) -> String {
    let value = number.filter(\.isNumber)
    if value.hasPrefix("00") { return String(value.dropFirst(2)) }
    if value.hasPrefix("0") { return "49" + value.dropFirst() }
    return value
  }
  static func email(_ address: NSString) -> String {
    (address as String).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
  }
  static func keys(_ c: CNContact) -> [String: String] {
    var values = [String: String]()
    for phone in c.phoneNumbers {
      let number = digits(phone.value.stringValue)
      if number.count >= 7 { values["tel:" + number] = phone.value.stringValue }
    }
    for mail in c.emailAddresses {
      let address = email(mail.value)
      if !address.isEmpty { values["mail:" + address] = address }
    }
    return values
  }
  var shared: [String] {
    let first = Self.keys(a)
    return Self.keys(b).keys.compactMap { first[$0] }.sorted()
  }
  static func pairs(_ rows: [CNContact]) -> [ContactPair] {
    var index = [String: [Int]]()
    var result = [ContactPair]()
    for (i, c) in rows.enumerated() {
      var others = Set<Int>()
      for key in keys(c).keys {
        others.formUnion(index[key] ?? [])
        index[key, default: []].append(i)
      }
      for j in others.sorted() where rows[j].identifier != c.identifier {
        result.append(Self(a: rows[j], b: c))
      }
    }
    return result
  }

  func ordered(keeping id: String) throws -> (keep: CNContact, remove: CNContact) {
    guard a.identifier != b.identifier, !shared.isEmpty else { throw PairFailure.changed }
    if id == a.identifier { return (a, b) }
    if id == b.identifier { return (b, a) }
    throw PairFailure.changed
  }

  static func supplement(_ keep: CNContact, from other: CNContact) -> (
    card: CNMutableContact, changes: [String]
  ) {
    let out = keep.mutableCopy() as! CNMutableContact
    var changes = [String]()
    let donor = other.mutableCopy() as! CNMutableContact
    for (label, path) in [
      ("Vorname", \CNMutableContact.givenName), ("Nachname", \.familyName),
      ("Firma", \.organizationName), ("Position", \.jobTitle),
    ] {
      let value = donor[keyPath: path]
      if out[keyPath: path].isEmpty && !value.isEmpty {
        out[keyPath: path] = value
        changes.append(label + " · " + value)
      }
    }
    for phone in other.phoneNumbers {
      let raw = phone.value.stringValue
      if !out.phoneNumbers.contains(where: { digits($0.value.stringValue) == digits(raw) }) {
        out.phoneNumbers.append(CNLabeledValue(label: phone.label, value: phone.value))
        changes.append("Telefon · " + raw)
      }
    }
    for mail in other.emailAddresses
    where !out.emailAddresses.contains(where: { email($0.value) == email(mail.value) }) {
      out.emailAddresses.append(CNLabeledValue(label: mail.label, value: mail.value))
      changes.append("E-Mail · " + (mail.value as String))
    }
    for url in other.urlAddresses where !out.urlAddresses.contains(where: { $0.value == url.value })
    {
      out.urlAddresses.append(CNLabeledValue(label: url.label, value: url.value))
      changes.append("Website · " + (url.value as String))
    }
    return (out, changes)
  }

  static var fields: [CNKeyDescriptor] {
    [
      CNContactGivenNameKey as NSString, CNContactFamilyNameKey as NSString,
      CNContactJobTitleKey as NSString,
      CNContactFormatter.descriptorForRequiredKeys(for: .fullName),
      CNContactPhoneNumbersKey as NSString, CNContactEmailAddressesKey as NSString,
      CNContactOrganizationNameKey as NSString, CNContactUrlAddressesKey as NSString,
    ]
  }

  // Write only to explicit, individual records. A unified card can represent several accounts.
  func validated(in store: CNContactStore) throws -> ContactPair {
    let unified = try store.unifiedContacts(
      matching: CNContact.predicateForContacts(withIdentifiers: id), keysToFetch: Self.fields)
    guard unified.count == 2, Set(unified.map(\.identifier)) == Set(id) else {
      throw PairFailure.changed
    }
    let raw = CNContactFetchRequest(keysToFetch: [CNContactIdentifierKey as NSString])
    raw.unifyResults = false
    var linked = false
    try store.enumerateContacts(with: raw) { row, stop in
      if unified.contains(where: {
        $0.identifier != row.identifier && $0.isUnifiedWithContact(withIdentifier: row.identifier)
      }) {
        linked = true
        stop.pointee = true
      }
    }
    guard !linked else { throw PairFailure.linked }
    let req = CNContactFetchRequest(keysToFetch: Self.fields)
    req.unifyResults = false
    req.predicate = CNContact.predicateForContacts(withIdentifiers: id)
    var cards = [String: CNContact]()
    try store.enumerateContacts(with: req) { c, _ in cards[c.identifier] = c }
    guard let first = cards[a.identifier], let second = cards[b.identifier],
      Self.same(first, a), Self.same(second, b)
    else { throw PairFailure.changed }
    return Self(a: first, b: second)
  }

  static func same(_ x: CNContact, _ y: CNContact) -> Bool {
    x.identifier == y.identifier && x.givenName == y.givenName && x.familyName == y.familyName
      && x.jobTitle == y.jobTitle && x.organizationName == y.organizationName
      && CNContactFormatter.string(from: x, style: .fullName)
        == CNContactFormatter.string(from: y, style: .fullName)
      && x.phoneNumbers == y.phoneNumbers && x.emailAddresses == y.emailAddresses
      && x.urlAddresses == y.urlAddresses
  }

  func save(in store: CNContactStore, keeping id: String, copy: Bool, delete: Bool) throws {
    let current = try validated(in: store)
    let pair = try current.ordered(keeping: id)
    let request = CNSaveRequest()
    if copy {
      let result = Self.supplement(pair.keep, from: pair.remove)
      if !result.changes.isEmpty {
        request.update(result.card)
      } else if !delete {
        throw PairFailure.changed
      }
    }
    if delete { request.delete(pair.remove.mutableCopy() as! CNMutableContact) }
    guard copy || delete else { return }
    try store.execute(request)
  }
}

enum PairFailure: LocalizedError {
  case changed, linked
  var errorDescription: String? {
    switch self {
    case .changed: "Der Vergleich ist nicht mehr aktuell. Schließe ihn und lade die Kontakte neu."
    case .linked:
      "Mindestens eine Karte ist mit weiteren Konten verknüpft. Prüfe sie direkt in Apple Kontakte. Es wurde nichts geändert."
    }
  }
}
