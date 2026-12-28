import AVFoundation
import Photos
import SwiftUI
import Vision

struct Dashboard: View {
  @EnvironmentObject var lib: Library
  @State var photos = false
  @Environment(\.scenePhase) var phase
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
              Text(lib.allowed ? "\(lib.assets.count) Aufnahmen" : "Fotos sortieren").font(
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
            Label("Dokumente & Paperless", systemImage: "doc.text.viewfinder")
          }
          NavigationLink {
            MediaAccess { Storage() }
          } label: {
            Label("Große Videos & Speicher", systemImage: "chart.bar.fill")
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
          Label("Dienste & KI", systemImage: "slider.horizontal.3")
        }
      }.navigationTitle("SwipeClean")
        .fullScreenCover(isPresented: $photos) {
          Home().onAppear {
            lib.trip = nil
            lib.month = "Alle Monate"
            lib.filter = route
          }
        }
        .onAppear { lib.load() }
        .onChange(of: phase) { _, state in
          if state == .active && !photos && !lib.busy { lib.load() }
        }
    }
  }
}

struct MediaAccess<Content: View>: View {
  @EnvironmentObject var lib: Library
  @ViewBuilder let content: () -> Content
  var body: some View {
    if lib.allowed {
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
  @AppStorage("removedVideoBytes") var removed = 0
  var body: some View {
    List {
      Section("Mediathek") {
        LabeledContent("Fotos", value: String(lib.assets.filter { $0.mediaType == .image }.count))
        LabeledContent(
          "Screenshots",
          value: String(lib.assets.filter { $0.mediaSubtypes.contains(.photoScreenshot) }.count))
        LabeledContent(
          "Bestätigt entfernt", value: String(UserDefaults.standard.integer(forKey: "removedTotal"))
        )
        LabeledContent(
          "Geprüfte Archivdateien",
          value: space(Int64(UserDefaults.standard.integer(forKey: "uploadedSize"))))
      }
      Section("Lokale Videodateien") {
        LabeledContent(
          "Gemessene Größe",
          value: space(rows.reduce(0) { $0 + (lib.sizes[$1.localIdentifier] ?? 0) }))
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
        if let values = try? URL(fileURLWithPath: NSHomeDirectory()).resourceValues(forKeys: [
          .volumeAvailableCapacityKey
        ]), let available = values.volumeAvailableCapacity {
          LabeledContent("Auf dem Gerät frei", value: space(Int64(available)))
        }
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
      .task(id: lib.assets.count) {
        rows = lib.assets.filter { $0.mediaType == .video }
        count = 0
        for item in rows {
          if Task.isCancelled { return }
          if lib.sizes[item.localIdentifier] == nil {
            lib.sizes[item.localIdentifier] = await videoSize(item)
          }
          count += 1
          if count % 30 == 0 || count == rows.count {
            rows.sort {
              (lib.sizes[$0.localIdentifier] ?? 0) > (lib.sizes[$1.localIdentifier] ?? 0)
            }
          }
        }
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
          let items = lib.assets.filter { $0.mediaType == .image }
          scan = Task {
            defer { active = false }
            for item in items.dropFirst(checked) {
              if Task.isCancelled { return }
              if let image = await preview(item, width: 1100, network: false),
                let found = try? await Recognition.extract(image), found.document
              {
                results.append(item)
                tags[item.localIdentifier] = found.tag
              }
              checked += 1
            }
          }
        }
        Text("\(checked) geprüft · \(results.count) mögliche Dokumente")
        Text(
          "Lokale Texterkennung. Für iCloud-Fotos kannst du auch im Fotostapel einzeln den Scanner öffnen."
        ).font(.footnote)
      }
      ForEach(results, id: \.localIdentifier) { item in
        NavigationLink {
          Reader(item: item)
        } label: {
          HStack {
            Thumb(asset: item)
            Text(tags[item.localIdentifier] ?? item.month)
          }
        }
      }
    }.navigationTitle("Dokumente").onDisappear { scan?.cancel() }
  }
}
struct Reader: View {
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
        image == nil || sending)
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
      status = "Zur Verarbeitung angenommen · " + id
    } catch { status = error.localizedDescription }
  }
}
