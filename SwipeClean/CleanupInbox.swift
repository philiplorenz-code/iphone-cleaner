import CryptoKit
import Photos
import SwiftUI
import UserNotifications

struct CleanupInbox: View {
  @EnvironmentObject var lib: Library
  @AppStorage("recordingDays") var days = 30
  @State private var review = false
  @State private var scanning = false
  @State private var progress = 0
  @State private var complete = false
  var body: some View {
    let used = Set(lib.marks.map(\.id))
    let open = lib.assets.filter { !$0.isFavorite && !used.contains($0.localIdentifier) }
    let old = open.filter {
      $0.mediaSubtypes.contains(.videoScreenRecording)
        && CleanupRules.oldRecording($0.creationDate, days: days)
    }
    let chats = open.filter { lib.messengerIDs.contains($0.localIdentifier) }
    let groups = Set(
      lib.model.counts.keys.filter { group in
        guard let tip = lib.model.suggestion(group) else { return false }
        return tip.choice != Choice.keep.rawValue
      })
    let learned =
      !lib.learningEnabled || groups.isEmpty
      ? [] : open.filter { groups.contains(lib.category($0)) }
    List {
      Section {
        DeckButton(title: "Bildschirmvideos", symbol: "record.circle", items: old)
        Stepper("Älter als \(days) Tage", value: $days, in: 1...3650)
      } footer: {
        Text(
          "Nur Bildschirmvideos. Screenshots bleiben im eigenen Stapel. Favoriten und bereits sortierte Aufnahmen sind ausgenommen."
        )
      }
      Section("WhatsApp & Messenger") {
        DeckButton(title: "Mögliche Chat-Medien", symbol: "message.fill", items: chats)
        Button(scanning ? "Anhalten · \(progress) geprüft" : "Dateinamen lokal prüfen") {
          scanning.toggle()
        }
        Text(
          "Hinweise aus WhatsApp-Alben und typischen Dateinamen. Die Herkunft ist nicht immer eindeutig. Kein Zugriff auf Chats."
        ).font(.caption)
        if complete { Text("\(progress) Aufnahmen geprüft").font(.caption) }
      }
      if lib.learningEnabled {
        Section {
          DeckButton(title: "Persönliche Vorschläge", symbol: "lightbulb.fill", items: learned)
        } footer: {
          Text(
            "Nach mindestens 10 Entscheidungen pro Kategorie und 70 % Übereinstimmung erscheinen hier Vorschläge für Löschen oder Archivieren. Du entscheidest bei jedem Wisch."
          )
        }
      }
      Section {
        Button("Inbox-Auswahl prüfen (\(lib.inboxMarks.count))") { review = true }.disabled(
          lib.inboxMarks.isEmpty)
        NavigationLink {
          CleanupSettings()
        } label: {
          Label("Regeln & Lernen", systemImage: "slider.horizontal.3")
        }
      } footer: {
        Text(
          "Stapel können sich überschneiden. Deine Entscheidung gilt für alle Stapel. Erst in der Auswahl bestätigst du das Löschen."
        )
      }
    }.navigationTitle("Vorschlags-Inbox")
      .sheet(isPresented: $review) { Review(inboxOnly: true) }
      .task(id: scanning) {
        guard scanning else { return }
        complete = false
        progress = 0
        let revision = lib.revision
        defer { lib.cache?.flush() }
        var hits = lib.messengerIDs
        var n = 0
        for item in open {
          guard !Task.isCancelled, revision == lib.revision else { return }
          let id = item.localIdentifier
          if let match = lib.cache?.rows[id]?.messenger {
            if match { hits.insert(id) }
          } else {
            let match = await Task.detached(priority: .utility) {
              PHAssetResource.assetResources(for: item).contains {
                CleanupRules.messenger($0.originalFilename)
              }
            }.value
            guard !Task.isCancelled, revision == lib.revision else { return }
            lib.remember(item) { $0.messenger = match }
            if match { hits.insert(id) }
          }
          n += 1
          if n % 200 == 0 {
            progress = n
            await Task.yield()
          }
        }
        progress = n
        lib.messengerIDs = hits
        complete = true
        scanning = false
      }.onChange(of: lib.revision) {
        scanning = false
        complete = false
      }
      .onDisappear { scanning = false }
  }
}

struct DeckButton: View {
  @EnvironmentObject var lib: Library
  let title: String
  let symbol: String
  let items: [PHAsset]
  @State private var open = false
  var body: some View {
    Button {
      lib.trip = nil
      lib.focus = SuggestionDeck(title: title, ids: items.map(\.localIdentifier))
      open = true
    } label: {
      HStack {
        Label(title, systemImage: symbol)
        Spacer()
        Text("\(items.count)").monospacedDigit()
        Image(systemName: "chevron.right").font(.caption)
      }
    }.disabled(items.isEmpty)
      .fullScreenCover(isPresented: $open, onDismiss: { lib.focus = nil }) { Home() }
  }
}

enum MailHistory {
  static func observed(_ rows: [Record]) {
    guard !rows.isEmpty else { return }
    let prefs = UserDefaults.standard
    var first = prefs.dictionary(forKey: "senderFirstSeen") as? [String: Date] ?? [:]
    let baseline = first.isEmpty
    for sender in rows {
      let key = Data(SHA256.hash(data: Data(sender.id.utf8))).base64EncodedString()
      if first[key] == nil { first[key] = baseline ? .distantPast : Date() }
    }
    prefs.set(first, forKey: "senderFirstSeen")
    prefs.set(Date(), forKey: "mailSnapshot")
  }
}

struct Weekly: View {
  @EnvironmentObject var lib: Library
  @State private var measuring = false
  @State private var recent = [PHAsset]()
  @State private var remind = false
  @State private var error = ""
  @State private var review = false
  var mailDate: Date? { UserDefaults.standard.object(forKey: "mailSnapshot") as? Date }
  private let key = "weeklyClean"
  private let center = UNUserNotificationCenter.current()
  var body: some View {
    let now = Date()
    let since = Calendar.current.date(byAdding: .day, value: -7, to: now)!
    let used = Set(lib.marks.map(\.id))
    let open = recent.filter { !$0.isFavorite && !used.contains($0.localIdentifier) }
    let sizes = open.compactMap { lib.sizes[$0.localIdentifier] }
    let senders =
      UserDefaults.standard.dictionary(forKey: "senderFirstSeen") as? [String: Date] ?? [:]
    List {
      Section("Letzte sieben Tage") {
        LabeledContent(
          "Fotos inkl. Screenshots", value: String(recent.filter { $0.mediaType == .image }.count))
        LabeledContent(
          "Davon Screenshots",
          value: String(recent.filter { $0.mediaSubtypes.contains(.photoScreenshot) }.count))
        LabeledContent("Videos", value: String(recent.filter { $0.mediaType == .video }.count))
        if let mailDate {
          LabeledContent(
            "Neue Newsletter-Absender", value: String(senders.values.filter { $0 >= since }.count))
          Text("Seit dem ersten Abgleich · Stand " + mailDate.formatted()).font(.caption)
        } else {
          Text("Für neue Newsletter-Absender zuerst Newsletter mit dem Mac abgleichen.").font(
            .caption)
        }
      }
      Section {
        LabeledContent(
          "Gemessene Originale",
          value: sizes.isEmpty ? "Noch keine Messung" : space(sizes.reduce(0, +)))
        Text(
          "\(sizes.count) von \(open.count) offenen Aufnahmen gemessen. Keine Garantie für freien Speicher."
        ).font(.caption)
        if !open.isEmpty {
          Button(measuring ? "Messung stoppen" : "Lokale Größen prüfen") { measuring.toggle() }
          Text("Rund \(max(1,(open.count * 3 + 59)/60)) Min. bei 3 Sekunden pro Aufnahme").font(
            .caption)
        }
        DeckButton(title: "Wochenrunde", symbol: "calendar", items: open)
        Button("Inbox-Auswahl prüfen (\(lib.inboxMarks.count))") { review = true }.disabled(
          lib.inboxMarks.isEmpty)
        NavigationLink {
          CleanupInbox()
        } label: {
          Label("Vorschlags-Inbox", systemImage: "tray.full")
        }
      }
      Section {
        Toggle(
          "Sonntags um 10 Uhr erinnern",
          isOn: Binding(get: { remind }, set: { value in Task { await schedule(value) } }))
        if !error.isEmpty { Text(error).font(.caption) }
      }
    }.navigationTitle("Frühjahrsputz").sheet(isPresented: $review) { Review(inboxOnly: true) }
      .task(id: lib.revision) {
        recent = lib.assets.filter { item in
          let date: Date?
          if #available(iOS 26, *) {
            date = item.addedDate ?? item.creationDate
          } else {
            date = item.creationDate
          }
          return date.map { $0 >= since && $0 <= now } ?? false
        }
      }
      .task(id: measuring) {
        guard measuring else { return }
        defer { lib.cache?.flush() }
        for item in open {
          guard !Task.isCancelled else { return }
          if item.restorableOriginal { _ = await lib.measure(item) }
        }
        measuring = false
      }.onDisappear { measuring = false }
      .task {
        remind = await center.pendingNotificationRequests().contains { $0.identifier == key }
      }
  }
  func schedule(_ value: Bool) async {
    error = ""
    if !value {
      center.removePendingNotificationRequests(withIdentifiers: [key])
      remind = false
      return
    }
    do {
      guard try await center.requestAuthorization(options: [.alert, .sound]) else {
        error = "Mitteilungen in den iOS-Einstellungen erlauben."
        return
      }
      let content = UNMutableNotificationContent()
      content.title = "Dein digitaler Frühjahrsputz"
      content.body = "Sieh dir die letzten sieben Tage an und sortiere deine Aufnahmen."
      let trigger = UNCalendarNotificationTrigger(
        dateMatching: DateComponents(hour: 10, minute: 0, weekday: 1), repeats: true)
      try await center.add(
        UNNotificationRequest(identifier: key, content: content, trigger: trigger))
      remind = true
    } catch { self.error = error.localizedDescription }
  }
}
