import SwiftUI
import UniformTypeIdentifiers

struct Inbox: View {
  @EnvironmentObject var link: Bridge
  let mail: Bool
  @State var search = ""
  @State var filter = "Alle"
  @State var pending: Record?
  @AppStorage("keptNotes") var kept = Data()
  var saved: Set<String> { (try? JSONDecoder().decode(Set<String>.self, from: kept)) ?? [] }
  func tags(_ r: Record, _ dup: Set<String>) -> [String] {
    let t = r.body.trimmingCharacters(in: .whitespacesAndNewlines)
    var a = r.flags
    if Date().timeIntervalSince(r.date) > 365 * 86400 { a.append("Über 1 Jahr") }
    if t.count < 40 { a.append("Kurz") }
    if t.hasPrefix("http") && !t.contains(" ") { a.append("Link") }
    if dup.contains(t) { a.append("Doppelt") }
    if t.range(of: "meeting|besprechung|protokoll", options: .caseInsensitive) != nil {
      a.append("Meeting")
    }
    if t.contains("☑") && !t.contains("☐") { a.append("Erledigt") }
    return a
  }
  var body: some View {
    let rows = mail ? link.mail : link.notes
    let ids = saved
    let dup = Set(
      Dictionary(grouping: rows, by: { $0.body.trimmingCharacters(in: .whitespacesAndNewlines) })
        .filter { !$0.key.isEmpty && $0.value.count > 1 }.keys)
    List {
      Section {
        Text(link.status)
        if !link.code.isEmpty { Text(link.code).font(.title.monospacedDigit().bold()) }
        if link.connected {
          Button(mail ? "Posteingänge prüfen" : "Notizen laden", systemImage: "arrow.clockwise") {
            link.working = true
            link.send(Packet(command: mail ? "mail" : "notes"))
          }.disabled(link.working)
          if link.working { ProgressView() }
          Button("Trennen") { link.stop() }
        } else {
          Button("Mit Mac verbinden") { link.start() }
          Text("Öffne SwipeCleanMac im selben Netzwerk und vergleiche den Code auf beiden Geräten.")
            .font(.footnote)
        }
      } footer: {
        Text(
          mail
            ? "Bis zu 500 Nachrichten im kombinierten Apple-Mail-Posteingang. Erkennung anhand von Kopfzeilen, Absender und Betreff."
            : "Private, ungesperrte Notizen. Wische rechts zum Behalten. Löschen erfordert zusätzlich die Bestätigung am Mac."
        )
      }
      if !mail {
        Picker("Filtern", selection: $filter) {
          ForEach(
            ["Alle", "Über 1 Jahr", "Kurz", "Link", "Doppelt", "Meeting", "Erledigt", "Behalten"],
            id: \.self
          ) { Text($0) }
        }
      }
      ForEach(
        rows.filter { r in
          let hit =
            search.isEmpty || (r.title + " " + r.body).localizedCaseInsensitiveContains(search)
          return hit
            && (mail
              || (filter == "Behalten"
                ? ids.contains(r.id)
                : !ids.contains(r.id) && (filter == "Alle" || tags(r, dup).contains(filter))))
        }
      ) { row in
        NavigationLink {
          RecordDetail(row: row, mail: mail)
        } label: {
          VStack(alignment: .leading, spacing: 4) {
            Text(row.title.isEmpty ? "Ohne Titel" : row.title).lineLimit(1).font(.headline)
            if mail { Text(row.body).lineLimit(2) }
            Text(
              mail
                ? "\(row.count) Nachrichten · "
                  + (row.links.isEmpty ? "Kein Abmeldelink" : "Abmeldung möglich")
                : ([row.date.formatted(date: .numeric, time: .omitted)] + tags(row, dup)).joined(
                  separator: " · ")
            ).font(.caption).foregroundStyle(.secondary)
          }
        }.swipeActions(edge: .trailing, allowsFullSwipe: false) {
          if !mail && row.flags.isEmpty {
            Button("Löschen", role: .destructive) { pending = row }.disabled(link.working)
          }
        }.swipeActions(edge: .leading) {
          if !mail {
            Button(ids.contains(row.id) ? "Zurück" : "Behalten") {
              var next = ids
              if !next.insert(row.id).inserted { next.remove(row.id) }
              kept = (try? JSONEncoder().encode(next)) ?? kept
            }.tint(.mint)
          }
        }
      }
    }.alert(
      "Löschen am Mac anfragen?",
      isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
      presenting: pending
    ) { row in
      Button("Abbrechen", role: .cancel) {}
      Button("Anfragen", role: .destructive) {
        link.working = true
        link.status = "Am Mac bestätigen"
        link.send(Packet(command: "delete", message: row.id))
      }
    } message: { row in
      Text(row.title)
    }
    .searchable(text: $search).navigationTitle(mail ? "Newsletter" : "Notizen")
  }
}

struct RecordDetail: View {
  @EnvironmentObject var link: Bridge
  @Environment(\.openURL) var openURL
  @Environment(\.dismiss) var dismiss
  let row: Record
  let mail: Bool
  @State var confirm = false
  @State var target: URL?
  @State var export = false
  var body: some View {
    List {
      Section {
        Text(row.title).font(.headline)
        Text(row.date, style: .date)
        Text(row.body).textSelection(.enabled)
      }
      Insight(
        text: row.body,
        question: mail
          ? "Ist dies vermutlich ein Werbe-Newsletter?"
          : "Ist diese Notiz vermutlich nur kurzfristig relevant?")
      if mail {
        Section("Abmeldung prüfen") {
          ForEach(Array(Set(row.links)).sorted(), id: \.self) { raw in
            if let url = URL(string: raw), url.user == nil, url.password == nil,
              ["https", "mailto"].contains(url.scheme?.lowercased() ?? "")
            {
              Button(url.host ?? String(raw.split(separator: "?")[0])) { target = url }
            }
          }
          if row.links.isEmpty { Text("Kein Abmeldehinweis im Header gefunden.") }
        }
      } else {
        Button("Markdown sichern", systemImage: "square.and.arrow.up") { export = true }
        Button("Als Aufgabe in Todoist öffnen") {
          var c = URLComponents(string: "todoist://addtask")!
          c.queryItems = [URLQueryItem(name: "content", value: String(row.title.prefix(250)))]
          if let url = c.url { openURL(url) }
        }
        Button("Löschen anfragen", role: .destructive) { confirm = true }.disabled(
          !row.flags.isEmpty || !link.connected || link.working)
        Text(
          row.flags.isEmpty
            ? link.status
            : "Notizen mit Anhängen sind vor dem Löschen geschützt. Der Export enthält nur Text."
        ).font(.footnote)
      }
    }.navigationTitle(mail ? "Absender" : "Notiz")
      .alert("Notiz löschen?", isPresented: $confirm) {
        Button("Abbrechen", role: .cancel) {}
        Button("Am Mac bestätigen", role: .destructive) {
          link.working = true
          link.status = "Am Mac bestätigen"
          link.send(Packet(command: "delete", message: row.id))
        }
      }
      .alert(
        "Abmeldeziel öffnen?",
        isPresented: Binding(get: { target != nil }, set: { if !$0 { target = nil } }),
        presenting: target
      ) { url in
        Button("Abbrechen", role: .cancel) {}
        Button("Öffnen") { openURL(url) }
      } message: { url in
        Text(
          "Nur bei vertrautem Absender öffnen. Schon der Aufruf kann dich abmelden.\n"
            + url.absoluteString)
      }
      .onChange(of: link.notes) { _, notes in
        if !mail && !notes.contains(where: { $0.id == row.id }) { dismiss() }
      }
      .fileExporter(
        isPresented: $export, document: NoteText(text: row.body), contentType: .plainText,
        defaultFilename: "Notiz.md"
      ) { _ in }
  }
}
struct NoteText: FileDocument {
  static var readableContentTypes: [UTType] { [.plainText] }
  var text: String
  init(text: String) { self.text = text }
  init(configuration: ReadConfiguration) throws {
    text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self)
  }
  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
    FileWrapper(regularFileWithContents: Data(text.utf8))
  }
}
