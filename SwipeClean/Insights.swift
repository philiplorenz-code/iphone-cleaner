import Foundation

struct Activity: Codable, Equatable {
  var removed = 0, uploaded = 0, documents = 0, compressed = 0, failures = 0
  var bytes: Int64 = 0
  static func month(_ date: Date) -> String {
    let c = Calendar(identifier: .gregorian)
    return String(
      format: "%04d-%02d", c.component(.year, from: date), c.component(.month, from: date))
  }
  static func total(_ rows: [String: Activity], prefix: String) -> Activity {
    rows.filter { $0.key.hasPrefix(prefix) }.values.reduce(into: Activity()) { a, b in
      a.removed += b.removed
      a.uploaded += b.uploaded
      a.documents += b.documents
      a.compressed += b.compressed
      a.bytes += b.bytes
      a.failures += b.failures
    }
  }
}

struct Insights: Codable {
  var months = [String: Activity]()
  var inbox = [String: String]()
  static let key = "insights.v1"
  static func load() -> Self {
    (try? JSONDecoder().decode(Self.self, from: UserDefaults.standard.data(forKey: key) ?? Data()))
      ?? Self()
  }
  func save() { UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.key) }
  @MainActor static func log(_ edit: (inout Activity) -> Void) {
    var state = load()
    edit(&state.months[Activity.month(Date()), default: Activity()])
    state.save()
  }
}

struct Prediction {
  let choice: String
  let percent: Int
  let evidence: String
  let count: Int
  // Smooth each feature with one observation per action. Average correlated signals
  // instead of treating category, subject and document type as independent.
  static func predict(_ features: [String], counts: [String: [String: Int]]) -> Self? {
    var scores = [String: Double]()
    var weight = 0.0
    var best = [String: (Double, String, Int)]()
    for feature in Set(features).sorted() {
      guard let row = counts[feature] else { continue }
      let total = row.values.reduce(0, +)
      guard total >= 8 else { continue }
      let w = min(1, Double(total) / 24)
      weight += w
      for action in ["keep", "trash", "archive"] {
        let p = Double((row[action] ?? 0) + 1) / Double(total + 3)
        scores[action, default: 0] += w * p
        if p > (best[action]?.0 ?? 0) { best[action] = (p, feature, total) }
      }
    }
    guard weight > 0, let top = scores.max(by: { $0.value < $1.value }),
      top.value / weight >= 0.65, let source = best[top.key]
    else { return nil }
    return Self(
      choice: top.key, percent: Int((100 * top.value / weight).rounded()), evidence: source.1,
      count: source.2)
  }
}

enum Subjects {
  static let groups = [
    "auto autos pkw wagen fahrzeug fahrzeuge car cars automobile vehicle motor_vehicle transportation truck lkw",
    "katze katzen cat cats kitten feline", "hund hunde dog dogs puppy canine",
    "haustier tiere tier animal pet dog cat wildlife",
    "meer strand urlaub beach coast ocean sea seaside shoreline",
    "wasser see fluss water lake river", "schnee winter snow snowy ice",
    "berg berge alpen mountain mountains alpine",
    "essen lebensmittel speisen food meal dish cuisine restaurant pizza dessert",
    "getranke kaffee coffee drink beverage",
    "blumen blume pflanzen flower floral plant blossom",
    "wald baum natur tree forest woods nature landscape",
    "fahrrad rad bicycle bike cycling", "flugzeug flug airplane aircraft aeroplane",
    "haus gebaude architektur house building architecture", "stadt city urban street skyline",
    "menschen mensch person personen people human face portrait selfie",
    "kind kinder baby child kid infant",
    "sonnenuntergang sunset dusk sunrise", "himmel wolken sky cloud",
    "konzert concert stage performance music",
    "dokument dokumente papier document paper text", "rechnung rechnungen invoice",
    "beleg belege quittung receipt",
    "tickets ticket fahrkarte", "screenshot screenshots bildschirmfoto bildschirmfotos",
  ].map { Set($0.split(separator: " ").map(String.init)) }
  static func words(_ input: String) -> Set<String> {
    Set(
      input.folding(
        options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "de_DE")
      )
      .split { !$0.isLetter && !$0.isNumber }.map(String.init))
  }
  static func query(_ text: String) -> [Set<String>] {
    let stop = words(
      "zeig zeige mir alle fotos bilder aufnahmen mit von meinem meiner meinen dem den die das der ein eine einem einer am im auf in und aus vom bitte foto bild"
    )
    return words(text).subtracting(stop).map { word in
      groups.filter { $0.contains(word) }.reduce(Set([word])) { $0.union($1) }
    }
  }
  static func matches(_ terms: [Set<String>], labels: [String]) -> Bool {
    guard !terms.isEmpty else { return false }
    let tokens = words(labels.joined(separator: " "))
    return terms.allSatisfy { !$0.isDisjoint(with: tokens) }
  }
}

extension Insights {
  static func decode(_ data: Data) -> Self {
    (try? JSONDecoder().decode(Self.self, from: data)) ?? Self()
  }
  var valid: Bool {
    months.count <= 1200
      && months.values.allSatisfy {
        (0...Int64.max / 1200).contains($0.bytes)
          && [$0.removed, $0.uploaded, $0.compressed, $0.documents, $0.failures].allSatisfy {
            (0...100_000_000).contains($0)
          }
      } && inbox.values.allSatisfy { ["Offen", "Gesendet", "Erledigt"].contains($0) }
  }
}
