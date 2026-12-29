import AVFoundation
import Photos
import SwiftUI
import Vision

struct Dashboard: View {
  @EnvironmentObject var lib: Library
  @State var photos = false
  @State var route = Filter.all
  var body: some View {
    NavigationStack {
      List {
        Section {
          Button {
            route = .all
            photos = true
          } label: {
            VStack(alignment: .leading, spacing: 12) {
              Label("Mediathek", systemImage: "photo.stack.fill").font(.headline)
              Text(
                lib.loading && lib.assets.isEmpty
                  ? "Lade Mediathek …"
                  : lib.allowed ? "\(lib.assets.count) Aufnahmen" : "Fotos sortieren"
              ).font(
                .largeTitle.bold())
              HStack {
                Text("\(lib.ordinary.count) vorgemerkt")
                Spacer()
                Image(systemName: "arrow.right.circle.fill").font(.title)
              }
            }.padding(20).foregroundStyle(.white).background(
              LinearGradient(
                colors: [.indigo, .blue], startPoint: .topLeading, endPoint: .bottomTrailing),
              in: RoundedRectangle(cornerRadius: 22))
          }.listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
        }
        Section("Aufräumen") {
          NavigationLink {
            MediaAccess { CleanupInbox() }
          } label: {
            Label("Vorschlags-Inbox", systemImage: "tray.full.fill")
          }.badge(lib.inboxMarks.count)
          NavigationLink {
            MediaAccess { Weekly() }
          } label: {
            Label("Digitaler Frühjahrsputz", systemImage: "calendar.badge.checkmark")
          }
          NavigationLink {
            MediaAccess { TimeTrip() }
          } label: {
            Label("Zeitreise · an diesem Tag", systemImage: "calendar.badge.clock").tint(.indigo)
          }
          NavigationLink {
            MediaAccess { BestShots() }
          } label: {
            Label("Best Shot", systemImage: "trophy.fill").tint(.orange)
          }
          NavigationLink {
            MediaAccess { Express() }
          } label: {
            Label("Speicher-Express", systemImage: "bolt.fill").tint(.teal)
          }
        }
        Section("Fotos & Dateien") {
          Button {
            route = .screenshots
            photos = true
          } label: {
            Label("Screenshots", systemImage: "viewfinder")
          }
          NavigationLink {
            MediaAccess { Documents() }
          } label: {
            Label("Dokumenten-Inbox", systemImage: "doc.text.viewfinder")
          }
          NavigationLink {
            MediaAccess { Storage() }
          } label: {
            Label("Große Videos & Speicher", systemImage: "chart.bar.fill")
          }
          NavigationLink {
            ArchiveHealth()
          } label: {
            Label("Archiv & Sicherheit", systemImage: "checkmark.shield.fill")
          }
          NavigationLink {
            Gallery()
          } label: {
            Label("OneDrive-Archiv", systemImage: "cloud.fill")
          }
        }
        Section("Organisieren") {
          NavigationLink {
            People()
          } label: {
            Label("Kontakte", systemImage: "person.2.fill")
          }
          NavigationLink {
            Inbox(mail: false)
          } label: {
            Label("Notizen", systemImage: "note.text")
          }
          NavigationLink {
            Inbox(mail: true)
          } label: {
            Label("Newsletter", systemImage: "envelope.badge")
          }
        }
        NavigationLink {
          ServiceSettings()
        } label: {
          Label("Einstellungen & Dienste", systemImage: "slider.horizontal.3")
        }
      }.navigationTitle("SwipeClean")
        .toolbar {
          NavigationLink {
            CleanupSettings()
          } label: {
            Image(systemName: "gearshape").accessibilityLabel("Regeln & Lernen")
          }
        }
        .fullScreenCover(isPresented: $photos) {
          Home().onAppear {
            lib.trip = nil
            lib.month = "Alle Monate"
            lib.filter = route
          }
        }

    }
  }
}

struct MediaAccess<Content: View>: View {
  @EnvironmentObject var lib: Library
  @ViewBuilder let content: () -> Content
  var body: some View {
    if lib.loading && lib.assets.isEmpty {
      ProgressView("Mediathek laden …")
    } else if lib.allowed {
      content()
    } else {
      ContentUnavailableView {
        Label("Zugriff auf Fotos", systemImage: "photo")
      } description: {
        Text("Gib die Aufnahmen frei, die du prüfen möchtest.")
      } actions: {
        Button("Zugriff erlauben") {
          if lib.access == .notDetermined {
            Task {
              _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
              lib.load()
            }
          } else {
            UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!)
          }
        }
      }
    }
  }
}

func space(_ size: Int64) -> String {
  ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
}
func videoSize(_ item: PHAsset) async -> Int64? {
  await withCheckedContinuation { cont in
    let opts = PHVideoRequestOptions()
    opts.isNetworkAccessAllowed = false
    opts.version = .original
    PHImageManager.default().requestAVAsset(forVideo: item, options: opts) { asset, _, _ in
      guard let url = (asset as? AVURLAsset)?.url,
        let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize
      else {
        cont.resume(returning: nil)
        return
      }
      cont.resume(returning: Int64(size))
    }
  }
}
struct Storage: View {
  @EnvironmentObject var lib: Library
  @State var rows = [PHAsset]()
  @State var count = 0
  @State var review = false
  @State private var reset = false
  @State private var completedRevision = -1
  @State private var videoTotal: Int64 = 0
  @State private var free: Int64?
  @AppStorage("removedVideoBytes") var removed = 0
  var body: some View {
    List {
      Section("Mediathek") {
        LabeledContent("Fotos", value: String(lib.imageCount))
        LabeledContent(
          "Screenshots",
          value: String(lib.screenshotCount))
        LabeledContent(
          "Bestätigt entfernt", value: String(UserDefaults.standard.integer(forKey: "removedTotal"))
        )
        LabeledContent(
          "Geprüfte Archivdateien",
          value: space(Int64(UserDefaults.standard.integer(forKey: "uploadedSize"))))
      }
      Section("Lokale Analysen") {
        LabeledContent("Gespeicherte Größen", value: String(lib.sizes.count))
        if lib.cache?.failed == true {
          Text("Speichern fehlgeschlagen. Prüfe den freien Speicher.").foregroundStyle(.orange)
        }
        Button("Analysen zurücksetzen", role: .destructive) { reset = true }
          .confirmationDialog(
            "Größen, Bildmerkmale und Kategorien löschen? Deine Fotos und Entscheidungen bleiben erhalten.",
            isPresented: $reset, titleVisibility: .visible
          ) {
            Button("Zurücksetzen", role: .destructive) { lib.resetAnalysis() }
          }
        Text(
          "Unveränderte Originalgrößen bleiben gespeichert. Die lokale Verfügbarkeit kann sich durch iCloud ändern."
        ).font(.caption)
      }
      Section("Video-Originale") {
        LabeledContent(
          "Gemessene Größe",
          value: space(videoTotal))
        LabeledContent(
          "Zur Löschung bereit",
          value: space(
            lib.deletable.filter { lib.byID[$0.id]?.mediaType == .video }.reduce(0) {
              $0 + (lib.sizes[$1.id] ?? 0)
            }))
        LabeledContent("Gelöschte Videos", value: space(Int64(removed)))
        Text(
          "Nur gemessene Originale. iCloud und „Zuletzt gelöscht“ beeinflussen den tatsächlich freien Speicher."
        ).font(.footnote)
        if let free { LabeledContent("Auf dem Gerät frei", value: space(free)) }
        Button("Auswahl prüfen (\(lib.ordinary.count))") { review = true }
      }
      Section("\(count) von \(rows.count) geprüft") {
        ForEach(rows, id: \.localIdentifier) { item in
          NavigationLink {
            VideoDetail(item: item)
          } label: {
            HStack {
              Thumb(asset: item)
              VStack(alignment: .leading) {
                Text(lib.sizes[item.localIdentifier].map(space) ?? "Größe unbekannt").bold()
                Text(item.month + " · \(Int(item.duration)) s").font(.caption)
                if let m = lib.marks.first(where: { $0.id == item.localIdentifier }) {
                  Text(m.choice.title).font(.caption).foregroundStyle(m.choice.color)
                }
              }
            }
          }
        }
      }
    }.navigationTitle("Speicher")
      .sheet(isPresented: $review) { Review() }
      .task(id: lib.revision) {
        let generation = lib.revision
        free = await Task.detached {
          let info = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [
            .volumeAvailableCapacityKey
          ])
          return info?.volumeAvailableCapacity.map { Int64($0) }
        }.value
        guard !Task.isCancelled, completedRevision != generation else { return }
        let videos = lib.assets.filter { $0.mediaType == .video }
        let missing = videos.filter { lib.sizes[$0.localIdentifier] == nil }
        count = videos.count - missing.count
        videoTotal = videos.reduce(0) { $0 + (lib.sizes[$1.localIdentifier] ?? 0) }
        rows = videos
        defer { lib.cache?.flush() }
        for item in missing {
          guard !Task.isCancelled, generation == lib.revision else { return }
          let size = await lib.measure(item)
          guard !Task.isCancelled, generation == lib.revision else { return }
          videoTotal += size ?? 0
          count += 1
        }
        let sizes = lib.sizes
        let sorted = await Task.detached {
          videos.sorted { (sizes[$0.localIdentifier] ?? 0) > (sizes[$1.localIdentifier] ?? 0) }
        }.value
        guard !Task.isCancelled, generation == lib.revision else { return }
        rows = sorted
        completedRevision = generation
      }
  }
}
struct VideoDetail: View {
  @EnvironmentObject var lib: Library
  @Environment(\.dismiss) var dismiss
  let item: PHAsset
  var body: some View {
    Card(asset: item, standalone: true).padding().navigationTitle(
      lib.sizes[item.localIdentifier].map(space) ?? "Video"
    ).navigationBarTitleDisplayMode(.inline)
  }
}
struct Recognition {
  var text: String
  var tag: String
  var document: Bool
  static func extract(_ image: UIImage) async throws -> Recognition {
    guard let cg = image.cgImage else { throw DriveError("Bild nicht lesbar.") }
    let ocr = VNRecognizeTextRequest()
    ocr.recognitionLanguages = ["de-DE", "en-US"]
    let rectangle = VNDetectDocumentSegmentationRequest()
    try VNImageRequestHandler(cgImage: cg).perform([ocr, rectangle])
    let lines = ocr.results?.compactMap { $0.topCandidates(1).first?.string } ?? []
    let text = lines.joined(separator: "\n")
    let lower = text.lowercased()
    let tags = [
      ("Rechnung", ["rechnung", "invoice", "iban", "mwst", "gesamtbetrag"]),
      ("Ticket", ["boarding pass", "fahrkarte", "ticket", "einlass"]),
      ("Bestellung", ["bestellung", "order number", "versand"]),
      ("Beleg", ["quittung", "kassenbon", "summe eur", "receipt"]),
      ("Nachricht", ["whatsapp", "imessage", "nachricht"]),
    ]
    let tag = tags.first { $0.1.contains(where: lower.contains) }?.0
    let paper =
      rectangle.results?.contains { $0.boundingBox.width * $0.boundingBox.height > 0.2 } ?? false
    return Recognition(
      text: text, tag: tag ?? (paper ? "Dokument" : "Text"),
      document: (paper && lines.count > 2)
        || ["Rechnung", "Ticket", "Bestellung", "Beleg"].contains(tag ?? "") || lines.count >= 14)
  }
}
struct Documents: View {
  @EnvironmentObject var lib: Library
  @AppStorage(Insights.key) var saved = Data()
  @State var category = "Alle"
  @State var bucket = "Offen"
  @State var results = [PHAsset]()
  @State var checked = 0
  @State var active = false
  @State var tags = [String: String]()
  @State var scan: Task<Void, Never>?
  var body: some View {
    List {
      Section {
        Button(active ? "Anhalten" : "Lokale Bilder prüfen") {
          if active {
            scan?.cancel()
            return
          }
          active = true
          let generation = lib.revision
          let items = lib.assets.filter {
            $0.mediaType == .image && lib.cache?.rows[$0.localIdentifier]?.hint == nil
          }
          scan = Task {
            defer {
              lib.cache?.flush()
              active = false
            }
            for item in items {
              guard !Task.isCancelled, generation == lib.revision else { return }
              if let hint = await lib.classify(item), generation == lib.revision {
                checked += 1
                if hint.document {
                  results.append(item)
                  tags[item.localIdentifier] = hint.tag
                }
              }
            }
          }
        }
        Text("\(checked) geprüft · \(results.count) mögliche Dokumente")
        Text(
          "Lokale Texterkennung. Für iCloud-Fotos kannst du auch im Fotostapel einzeln den Scanner öffnen."
        ).font(.footnote)
      }
      Picker("Status", selection: $bucket) {
        ForEach(["Offen", "Gesendet", "Erledigt"], id: \.self) { Text($0) }
      }.pickerStyle(.segmented)
      Picker("Kategorie", selection: $category) {
        ForEach(["Alle"] + Set(tags.values).sorted(), id: \.self) { Text($0) }
      }
      let states = Insights.decode(saved).inbox
      let visible = results.filter {
        (states[$0.documentKey] ?? "Offen") == bucket
          && (category == "Alle" || tags[$0.localIdentifier] == category)
      }
      if visible.isEmpty && !active {
        Text("Keine Dokumente in dieser Auswahl.").foregroundStyle(.secondary)
      }
      ForEach(visible, id: \.localIdentifier) { item in
        NavigationLink {
          Reader(item: item)
        } label: {
          HStack {
            Thumb(asset: item)
            VStack(alignment: .leading) {
              Text(tags[item.localIdentifier] ?? "Dokument")
              Text(item.month).font(.caption).foregroundStyle(.secondary)
            }
          }
        }
      }
    }.navigationTitle("Dokumenten-Inbox").onDisappear { scan?.cancel() }
      .task(id: lib.revision) {
        var labels = [String: String]()
        var n = 0
        results = lib.assets.filter { item in
          guard let hint = lib.cache?.rows[item.localIdentifier]?.hint else { return false }
          n += 1
          if hint.document { labels[item.localIdentifier] = hint.tag }
          return hint.document
        }
        tags = labels
        checked = n
      }
  }
}
struct Reader: View {
  @AppStorage(Insights.key) var saved = Data()
  var stage: String { Insights.decode(saved).inbox[item.documentKey] ?? "Offen" }
  func setStage(_ value: String) {
    var state = Insights.load()
    state.inbox[item.documentKey] = value
    if value == "Gesendet" {
      state.months[Activity.month(Date()), default: Activity()].documents += 1
    }
    state.save()
  }
  let item: PHAsset
  @State var image: UIImage?
  @State var found: Recognition?
  @State var status = "Lade Bild …"
  @State var confirm = false
  @State var sending = false
  var body: some View {
    List {
      if let image { Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 340) }
      if let found {
        Section(found.tag) {
          Text(found.text.isEmpty ? "Kein Text erkannt" : found.text).textSelection(.enabled)
          Insight(
            text: found.text,
            question: "Ist dies ein aufbewahrungswürdiger Beleg oder ein wichtiges Dokument?")
        }
      }
      if !status.isEmpty { Text(status) }
      Button("Als PDF an Paperless senden", systemImage: "paperplane") { confirm = true }.disabled(
        image == nil || sending || stage != "Offen")
      if stage == "Gesendet" {
        Text("Paperless hat den Auftrag angenommen. Der Import kann noch ausstehen.")
      }
      Button(stage == "Offen" ? "Als erledigt markieren" : "Wieder öffnen") {
        setStage(stage == "Offen" ? "Erledigt" : "Offen")
      }.disabled(sending)
    }.navigationTitle("Bild prüfen").task {
      guard let loaded = await preview(item, width: 3200) else {
        status = "Bild nicht verfügbar."
        return
      }
      image = loaded
      status = "Erkenne Text …"
      do {
        found = try await Recognition.extract(loaded)
        status = ""
      } catch { status = error.localizedDescription }
    }.alert("PDF übertragen?", isPresented: $confirm) {
      Button("Abbrechen", role: .cancel) {}
      Button("Senden") { if let image { Task { await submit(image) } } }
    } message: {
      Text(
        "Das sichtbare Bild wird als PDF an " + Services.paperHost
          + " übertragen. Das Original bleibt erhalten.")
    }
  }
  func submit(_ image: UIImage) async {
    sending = true
    defer { sending = false }
    do {
      let host = try Services.host(Services.paperHost)
      let token = Vault.get("Paperless")
      guard !token.isEmpty else {
        throw DriveError("Bitte Paperless-Token unter Dienste & KI hinterlegen.")
      }
      let rect = CGRect(origin: .zero, size: image.size)
      let pdf = UIGraphicsPDFRenderer(bounds: rect).pdfData { ctx in
        ctx.beginPage()
        image.draw(in: rect)
      }
      let b = UUID().uuidString
      var body = Data(
        "--\(b)\r\nContent-Disposition: form-data; name=\"document\"; filename=\"SwipeClean-\(b).pdf\"\r\nContent-Type: application/pdf\r\n\r\n"
          .utf8)
      body.append(pdf)
      body.append(Data("\r\n--\(b)--\r\n".utf8))
      let data = try await Services.post(
        URL(string: "https://" + host + "/api/documents/post_document/")!, key: "Token " + token,
        header: "Authorization", body: body, mime: "multipart/form-data; boundary=" + b)
      guard let id = try? JSONDecoder().decode(String.self, from: data), UUID(uuidString: id) != nil
      else { throw DriveError("Paperless hat keine Auftrags-ID zurückgegeben.") }
      setStage("Gesendet")
      status = "Zur Verarbeitung angenommen · " + id
    } catch {
      Insights.log { $0.failures += 1 }
      status = error.localizedDescription
    }
  }
}
