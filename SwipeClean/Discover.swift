import NaturalLanguage
import Photos
import SwiftUI
import Vision

extension PHAsset {
  var documentKey: String {
    localIdentifier + ":" + String(modificationDate?.timeIntervalSince1970 ?? 0)
  }
}

struct SwipeTabs: View {
  var body: some View {
    TabView {
      NavigationStack { Today() }.tabItem { Label("Heute", systemImage: "sun.max.fill") }
      NavigationStack { MediaAccess { PhotoSearch() } }.tabItem {
        Label("Suche", systemImage: "magnifyingglass")
      }
      Dashboard().tabItem { Label("Mehr", systemImage: "square.grid.2x2.fill") }
    }
  }
}

struct Today: View {
  @EnvironmentObject var lib: Library
  @AppStorage(Insights.key) var saved = Data()
  @AppStorage("personalHints") var enabled = true
  @State var photos = false
  @State var showCleaner = false
  @State var groups = [String: [PHAsset]]()
  @State var documents = 0
  @State var videos = 0
  var body: some View {
    List {
      Section {
        if lib.loading && lib.assets.isEmpty {
          ProgressView("Mediathek laden …")
        } else {
          Button {
            showCleaner = true
          } label: {
            VStack(spacing: 12) {
              Label("Persönlicher KI-Cleaner", systemImage: "sparkles").font(.headline)
              let top = groups.keys.sorted().max { groups[$0]!.count < groups[$1]!.count }
              let count = top.flatMap { groups[$0]?.count } ?? 0
              Group {
                if count > 0 {
                  Text("\(count)").minimumScaleFactor(0.5)
                } else {
                  Image(systemName: "sparkles")
                }
              }.font(.largeTitle.bold()).padding(10)
                .frame(width: 100, height: 100).background(Circle().stroke(.mint, lineWidth: 7))
              Text(top ?? (enabled ? "Noch keine Vorschläge" : "Lernfunktion aus")).bold()
                .multilineTextAlignment(.center)
              Text(count > 0 ? "Vorschläge prüfen →" : "KI-Cleaner öffnen →").font(
                .subheadline.bold()
              ).padding(10).background(.white, in: Capsule()).foregroundStyle(.indigo)
            }.frame(maxWidth: .infinity).padding(18).foregroundStyle(.white).background(
              LinearGradient(
                colors: [.indigo, .blue], startPoint: .topLeading, endPoint: .bottomTrailing),
              in: RoundedRectangle(cornerRadius: 22))
          }.buttonStyle(.plain).listRowBackground(Color.clear).listRowInsets(EdgeInsets())
        }
        Button("Fotos sortieren", systemImage: "photo.stack.fill") { photos = true }
      }
      Section("Als Nächstes") {
        NavigationLink {
          MediaAccess { Documents() }
        } label: {
          Label("Dokumenten-Inbox", systemImage: "doc.text.viewfinder")
        }.badge(documents)
        NavigationLink {
          MediaAccess { VideoList() }
        } label: {
          Label("Videos verkleinern", systemImage: "video.fill")
        }.badge(videos)
        NavigationLink {
          Wrapped()
        } label: {
          Label("Cleanup Wrapped", systemImage: "trophy.fill").tint(.orange)
        }
        NavigationLink {
          SafetyOverview()
        } label: {
          Label("Backup-Dashboard", systemImage: "checkmark.shield.fill").tint(.teal)
        }
      }
      if !lib.inboxMarks.isEmpty {
        NavigationLink {
          CleanupInbox()
        } label: {
          Text("Vormerkungen prüfen")
        }.badge(lib.inboxMarks.count)
      }
    }.navigationTitle("Heute").navigationDestination(isPresented: $showCleaner) {
      MediaAccess { Cleaner() }
    }.toolbar {
      NavigationLink {
        CleanupSettings()
      } label: {
        Image(systemName: "gearshape").accessibilityLabel("Regeln & Lernen")
      }
    }.fullScreenCover(isPresented: $photos) {
      Home().onAppear {
        lib.trip = nil
        lib.month = "Alle Monate"
        lib.filter = .all
      }
    }
    .onAppear { reload() }.onChange(of: lib.revision) { reload() }.onChange(of: saved) { reload() }
    .onChange(of: enabled) { reload() }
  }
  func reload() {
    let inbox = Insights.decode(saved).inbox
    documents =
      lib.assets.filter {
        lib.cache?.rows[$0.localIdentifier]?.hint?.document == true
          && (inbox[$0.documentKey] ?? "Offen") == "Offen"
      }.count
    videos = lib.assets.filter { $0.mediaType == .video }.count
    groups = lib.recommendations()
  }
}

extension Library {
  func recommendations() -> [String: [PHAsset]] {
    guard learningEnabled, model.counts.values.contains(where: { $0.values.reduce(0, +) >= 8 })
    else { return [:] }
    var groups = [String: [PHAsset]]()
    var memo = [[String]: String]()
    let done = Set(marks.map(\.id))
    for item in assets where !item.isFavorite && !done.contains(item.localIdentifier) {
      let features = [category(item)] + signals(item)
      if memo[features] == nil {
        if let prediction = Prediction.predict(features, counts: model.counts),
          let choice = Choice(rawValue: prediction.choice), choice != .keep
        {
          memo[features] = "\(choice.title) · \(prediction.evidence) · \(prediction.percent) %"
        } else {
          memo[features] = ""
        }
      }
      if let title = memo[features], !title.isEmpty { groups[title, default: []].append(item) }
    }
    return groups
  }
}

struct Cleaner: View {
  @EnvironmentObject var lib: Library
  @AppStorage("personalHints") var enabled = true
  @State private var groups = [String: [PHAsset]]()
  var body: some View {
    List {
      Toggle("Lokal aus Entscheidungen lernen", isOn: $enabled)
      if enabled {
        Section {
          if groups.isEmpty {
            Text(
              "Noch keine passenden Vorschläge. Sortiere Fotos oder indexiere Motive in der Suche.")
          }
          ForEach(
            groups.keys.sorted { (groups[$0]?.count ?? 0) > (groups[$1]?.count ?? 0) }, id: \.self
          ) { name in
            DeckButton(title: name, symbol: "sparkles", items: groups[name] ?? [])
          }
        } footer: {
          Text(
            "Ab 8 Entscheidungen je Merkmal und 65 % Modellwert. Der Wert kombiniert Motiv, Dokumenttyp und Medienart. Er ist eine Schätzung. Favoriten und bereits sortierte Aufnahmen bleiben außen vor."
          )
        }
        NavigationLink {
          PhotoSearch()
        } label: {
          Label("Motive erkennen", systemImage: "viewfinder")
        }
        Section("Bisherige Entscheidungen") {
          ForEach(lib.model.counts.keys.sorted(), id: \.self) { key in
            let row = lib.model.counts[key] ?? [:]
            VStack(alignment: .leading) {
              Text(key)
              Text(
                "Behalten \(row["keep"] ?? 0) · Löschen \(row["trash"] ?? 0) · Archiv \(row["archive"] ?? 0)"
              ).font(.caption).foregroundStyle(.secondary)
            }
          }
        }
      }
      NavigationLink("Vormerkungen prüfen") { CleanupInbox() }
    }.navigationTitle("KI-Cleaner")
      .onAppear { groups = lib.recommendations() }
      .onChange(of: lib.revision) { groups = lib.recommendations() }
      .onChange(of: enabled) { groups = lib.recommendations() }
      .onChange(of: lib.focus?.title) { if lib.focus == nil { groups = lib.recommendations() } }
  }
}

enum SceneSearch {
  static func labels(_ cg: CGImage) throws -> [String] {
    let request = VNClassifyImageRequest()
    try VNImageRequestHandler(cgImage: cg).perform([request])
    return (request.results ?? []).filter { $0.confidence >= 0.18 }.prefix(8).map(\.identifier)
  }
  static func find(_ text: String, rows: [(String, [String])]) -> [String] {
    var terms = Subjects.query(text)
    if terms.contains(where: { $0.count == 1 }),
      let embedding = NLEmbedding.wordEmbedding(for: .german)
    {
      for i in terms.indices where terms[i].count == 1 {
        guard let word = terms[i].first else { continue }
        for (neighbor, distance) in embedding.neighbors(for: word, maximumCount: 5)
        where distance < 0.35 {
          for group in Subjects.groups where group.contains(neighbor.lowercased()) {
            terms[i].formUnion(group)
          }
        }
      }
    }
    return rows.compactMap { Subjects.matches(terms, labels: $0.1) ? $0.0 : nil }
  }
}

struct PhotoSearch: View {
  @EnvironmentObject var lib: Library
  @State var text = ""
  @State var scanning = false
  @State var indexed = 0
  @State var missed = 0
  @State var matches = [String]()
  @State var finding = false
  @State var cycle = 0
  var body: some View {
    List {
      Section {
        Button(
          scanning ? "Anhalten" : "Lokale Fotos indexieren",
          systemImage: scanning ? "pause.fill" : "viewfinder"
        ) { scanning.toggle() }
        if scanning { ProgressView(value: Double(indexed), total: Double(max(1, lib.imageCount))) }
        Text("\(indexed) von \(lib.imageCount) Fotos indexiert · \(missed) übersprungen").font(
          .caption)
        if missed > 0 {
          Text(
            "Einige Vorschauen fehlen lokal oder konnten nicht analysiert werden. Später erneut versuchen."
          ).font(.caption)
        }
      } footer: {
        Text(
          "Apple Vision erkennt Motive auf dem Gerät. Suche nach Begriffen wie „Hund am Strand“, „Auto“ oder „Rechnung“. Dokumenttypen stammen aus der Dokumenten-Inbox."
        )
      }
      if text.isEmpty {
        ForEach(["Auto", "Hund am Strand", "Rechnung", "Berge", "Screenshot"], id: \.self) { word in
          Button(word) { text = word }
        }
      } else if finding {
        ProgressView("Suche …")
      } else if matches.isEmpty {
        Text("Keine Treffer im bisherigen Index.")
      } else {
        Section("\(matches.count) Treffer") {
          ForEach(matches, id: \.self) { id in
            if let item = lib.byID[id] {
              NavigationLink {
                Card(asset: item, standalone: true).padding()
              } label: {
                HStack {
                  Thumb(asset: item)
                  VStack(alignment: .leading) {
                    Text(item.month)
                    Text(lib.cache?.rows[id]?.subjects?.prefix(4).joined(separator: ", ") ?? "")
                      .font(.caption).foregroundStyle(.secondary)
                  }
                }
              }
            }
          }
        }
      }
    }.navigationTitle("Fotosuche").searchable(text: $text, prompt: "Motiv oder Kategorie")
      .task(id: lib.revision) {
        scanning = false
        indexed = lib.cache?.rows.values.filter { $0.subjects != nil }.count ?? 0
        cycle += 1
      }
      .task(id: scanning) {
        guard scanning else { return }
        let revision = lib.revision
        missed = 0
        defer {
          lib.cache?.flush()
          scanning = false
          cycle += 1
        }
        for item in lib.assets
        where item.mediaType == .image && lib.cache?.rows[item.localIdentifier]?.subjects == nil {
          guard !Task.isCancelled, revision == lib.revision else { return }
          guard let cg = await preview(item, width: 450, network: false)?.cgImage,
            let labels = try? await Task.detached(
              priority: .utility, operation: { try SceneSearch.labels(cg) }
            ).value
          else {
            missed += 1
            continue
          }
          guard !Task.isCancelled, revision == lib.revision else { return }
          lib.remember(item) { $0.subjects = labels }
          indexed += 1
          if indexed % 50 == 0 { cycle += 1 }
        }
      }.task(id: "\(cycle)-\(text)") {
        guard !text.isEmpty else {
          matches = []
          finding = false
          return
        }
        finding = true
        do { try await Task.sleep(for: .milliseconds(220)) } catch { return }
        let query = text
        let rows: [(String, [String])] = lib.assets.compactMap { item in
          guard item.mediaType == .image else { return nil }
          let row = lib.cache?.rows[item.localIdentifier]
          var tags = row?.subjects ?? []
          if item.mediaSubtypes.contains(.photoScreenshot) { tags.append("screenshot") }
          if let hint = row?.hint, hint.document { tags += ["document", hint.tag] }
          return tags.isEmpty ? nil : (item.localIdentifier, tags)
        }
        let result = await Task.detached(priority: .userInitiated) {
          SceneSearch.find(query, rows: rows)
        }.value
        if !Task.isCancelled {
          matches = result
          finding = false
        }
      }.onDisappear { scanning = false }
  }
}
