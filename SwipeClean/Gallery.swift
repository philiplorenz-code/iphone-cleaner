import ImageIO
import Photos
import SwiftUI

struct GalleryClient {
  let drive: OneDrive
  let session: URLSession

  func request(_ url: URL) async throws -> URLRequest {
    try ArchiveIndex.validate(url)
    var request = URLRequest(url: url)
    request.allowsCellularAccess = false
    request.cachePolicy = .reloadIgnoringLocalCacheData
    request.setValue("Bearer " + (try await drive.authorize()), forHTTPHeaderField: "Authorization")
    return request
  }

  func data(_ url: URL) async throws -> Data {
    let (data, response) = try await session.data(for: request(url))
    try check(response)
    return data
  }

  func check(_ response: URLResponse) throws {
    let status = (response as? HTTPURLResponse)?.statusCode
    switch status {
    case 200: return
    case 401, 403:
      throw DriveError(
        "Bitte melde dich erneut bei Microsoft an und erlaube den Zugriff auf den App-Ordner.")
    case 429: throw DriveError("OneDrive ist gerade ausgelastet. Bitte versuche es später erneut.")
    default: throw DriveError("OneDrive konnte die Daten nicht laden (\(status ?? 0)).")
    }
  }

  func image(_ photo: ArchivePhoto, full: Bool) async throws -> UIImage {
    let gate = full && !photo.video ? await TransferGate() : nil
    defer { if let gate { Task { @MainActor in gate.close() } } }
    var original = false
    if let gate {
      do {
        try await gate.start()
        original = true
      } catch { try Task.checkCancellation() }
    }
    let path = original ? "content" : "thumbnails/0/large/content"
    let url = ArchiveIndex.root.appendingPathComponent("items").appendingPathComponent(photo.id)
      .appendingPathComponent(path)
    let transport: URLSession
    if original, let gate { transport = gate.session } else { transport = session }
    let imageRequest = try await request(url)
    if original { try await gate?.check() }
    let (file, response) = try await transport.download(for: imageRequest)
    defer { try? FileManager.default.removeItem(at: file) }
    try check(response)
    try Task.checkCancellation()
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: full ? 3200 : 420,
      kCGImageSourceShouldCacheImmediately: true,
    ]
    guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
      let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    else { throw DriveError("Bildformat nicht unterstützt.") }
    return UIImage(cgImage: image)
  }
}

struct Gallery: View {
  @EnvironmentObject private var drive: OneDrive
  @State private var albums = [[ArchivePhoto]]()
  @State private var loading = true
  @State private var error: String?
  @State private var selection: ArchivePhoto?
  @State private var revision = 0
  @State private var session = URLSession(configuration: .ephemeral)
  private var client: GalleryClient { GalleryClient(drive: drive, session: session) }

  var body: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 16) {
        Text("Fotos und Videos im SwipeClean-Ordner · nur über WLAN")
          .font(.subheadline).foregroundStyle(.secondary).padding(.horizontal)
        if !drive.connected {
          ContentUnavailableView {
            Label("Dein OneDrive-Archiv", systemImage: "cloud")
          } description: {
            Text(drive.notice ?? "Melde dich an, um archivierte Aufnahmen anzusehen.")
          } actions: {
            Button("Mit Microsoft anmelden") { Task { await drive.login() } }.buttonStyle(
              .borderedProminent)
          }
        } else {
          ForEach(albums, id: \.first?.id) { group in
            HStack {
              Text(group.first?.album ?? "").font(.headline)
              Spacer()
              Text("\(group.count)").foregroundStyle(.secondary)
            }.padding(.horizontal)
            LazyVGrid(
              columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: 3), spacing: 3
            ) {
              ForEach(group) { photo in
                Button {
                  selection = photo
                } label: {
                  Color.secondary.opacity(0.1).aspectRatio(1, contentMode: .fit)
                    .overlay { RemotePhoto(photo: photo, client: client, full: false) }
                    .clipped().contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(photo.name)
              }
            }.padding(.horizontal, 4)
          }
          if loading {
            ProgressView("Archiv laden …").frame(maxWidth: .infinity).padding()
          } else if let error {
            ContentUnavailableView {
              Label("Archiv nicht vollständig geladen", systemImage: "wifi.exclamationmark")
            } description: {
              Text(error)
            } actions: {
              Button("Erneut versuchen") { revision += 1 }
              Button("Neu anmelden") {
                Task {
                  await drive.login()
                  revision += 1
                }
              }
            }
          } else if albums.isEmpty {
            ContentUnavailableView(
              "Noch keine Aufnahmen", systemImage: "photo.on.rectangle.angled",
              description: Text("Nach dem Hochladen erscheinen deine Aufnahmen hier."))
          }
        }
      }.padding(.vertical)
    }
    .navigationTitle("OneDrive").navigationBarTitleDisplayMode(.large)
    .toolbar {
      Button("Aktualisieren", systemImage: "arrow.clockwise") { revision += 1 }.disabled(
        loading || !drive.connected)
    }
    .task(id: "\(revision)-\(drive.connected)") {
      guard drive.connected else { return }
      loading = true
      error = nil
      albums = []
      do {
        try await ArchiveIndex(read: client.data).load { group in
          if !Task.isCancelled { await MainActor.run { albums.append(group) } }
        }
      } catch {
        if !Task.isCancelled { self.error = error.localizedDescription }
      }
      if !Task.isCancelled { loading = false }
    }
    .fullScreenCover(item: $selection) { start in
      Viewer(photos: albums.flatMap { $0 }, client: client, current: start)
    }
  }
}

private struct RemotePhoto: View {
  let photo: ArchivePhoto
  let client: GalleryClient
  let full: Bool
  @State private var image: UIImage?
  @State private var failed = false
  @State private var retry = 0
  var body: some View {
    GeometryReader { geo in
      ZStack {
        if let image {
          Image(uiImage: image).resizable().aspectRatio(contentMode: full ? .fit : .fill)
        } else if failed {
          if full {
            Button("Bild erneut laden", systemImage: "arrow.clockwise") { retry += 1 }.tint(.white)
          } else {
            Image(systemName: "photo.badge.exclamationmark").foregroundStyle(.secondary)
          }
        } else {
          ProgressView()
        }
      }.overlay(alignment: .bottomLeading) {
        if photo.video || photo.part?.kind == "live" {
          Label(
            photo.video ? "Video" : "Live", systemImage: photo.video ? "video.fill" : "livephoto"
          )
          .font(.caption.bold()).padding(6).background(.black.opacity(0.65), in: Capsule())
          .foregroundStyle(.white).padding(5)
        }
      }.frame(width: geo.size.width, height: geo.size.height)
    }.task(id: "\(photo.id)-\(retry)") {
      guard image == nil else { return }
      failed = false
      do {
        let result = try await client.image(photo, full: full)
        try Task.checkCancellation()
        image = result
      } catch { if !Task.isCancelled { failed = true } }
    }
  }
}

private struct Viewer: View {
  let photos: [ArchivePhoto]
  let client: GalleryClient
  @State var current: ArchivePhoto
  @State private var restoring = false
  @State private var confirm = false
  @State private var message = ""
  func download(_ id: String, name: String, hash: String?, to folder: URL, gate: TransferGate)
    async throws -> URL
  {
    let url = ArchiveIndex.root.appendingPathComponent("items").appendingPathComponent(id)
      .appendingPathComponent("content")
    try gate.check()
    var request = try await client.request(url)
    request.allowsCellularAccess = gate.session.configuration.allowsCellularAccess
    try gate.check()
    let (temp, response) = try await gate.session.download(for: request)
    defer { try? FileManager.default.removeItem(at: temp) }
    try client.check(response)
    if let hash {
      let actual = try await Task.detached { try digest(temp) }.value
      guard actual == hash else {
        throw DriveError("Die Datei hat sich verändert. Import abgebrochen.")
      }
    }
    let ext = (name as NSString).pathExtension
    let dest = folder.appendingPathComponent(UUID().uuidString).appendingPathExtension(ext)
    try FileManager.default.moveItem(at: temp, to: dest)
    return dest
  }
  func restore(_ item: ArchivePhoto) async {
    let gate = TransferGate()
    defer { gate.close() }
    restoring = true
    defer { restoring = false }
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    do {
      try await gate.start()
      guard await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .authorized else {
        throw DriveError("Bitte Hinzufügen in Fotos erlauben.")
      }
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      let file = try await download(
        item.id, name: item.name, hash: item.part?.hash, to: folder, gate: gate)
      var motion: URL?
      if item.part?.kind == "live" {
        guard let id = item.motionID, let part = item.motion else {
          throw DriveError("Der Videoteil des Live Photos fehlt oder ist nicht eindeutig.")
        }
        motion = try await download(
          id, name: part.filename, hash: part.hash, to: folder, gate: gate)
      }
      let paired = motion
      try await PHPhotoLibrary.shared().performChanges {
        let request = PHAssetCreationRequest.forAsset()
        if let date = item.part?.date { request.creationDate = date }
        let opt = PHAssetResourceCreationOptions()
        opt.originalFilename = (item.name as NSString).lastPathComponent
        request.addResource(with: item.video ? .video : .photo, fileURL: file, options: opt)
        if let paired, let part = item.motion {
          let options = PHAssetResourceCreationOptions()
          options.originalFilename = (part.filename as NSString).lastPathComponent
          request.addResource(with: .pairedVideo, fileURL: paired, options: options)
        }
      }
      message = "In Fotos gespeichert. Die OneDrive-Kopie bleibt erhalten."
    } catch { message = gate.stopped ? TransferGate.notice : error.localizedDescription }
  }
  @Environment(\.dismiss) private var dismiss
  var body: some View {
    VStack {
      HStack {
        Text(current.album).font(.headline)
        Spacer()
        Button("Schließen", systemImage: "xmark.circle.fill") { dismiss() }.labelStyle(.iconOnly)
          .font(.title)
      }.padding(.horizontal)
      TabView(selection: $current) {
        ForEach(photos) { photo in
          RemotePhoto(photo: photo, client: client, full: true).tag(photo)
        }
      }.tabViewStyle(.page(indexDisplayMode: .never))
      if current.video { Text("Videovorschau · Zum Abspielen in Fotos sichern").font(.caption) }
      if restoring {
        ProgressView()
      } else {
        Button("In Fotos sichern", systemImage: "square.and.arrow.down") { confirm = true }
          .alert("Original in Fotos sichern?", isPresented: $confirm) {
            Button("Abbrechen", role: .cancel) {}
            Button("Sichern") {
              let item = current
              Task { await restore(item) }
            }
          } message: {
            Text(
              current.part == nil
                ? "Ältere Einzeldatei ohne Prüfsumme. Bild und Video werden getrennt importiert. OneDrive behält die Kopie."
                : "Die App prüft die Originaldateien und erstellt eine neue Kopie. Das Archiv bleibt erhalten."
            )
          }
      }
      Text(current.name).lineLimit(1).truncationMode(.middle).font(.caption).padding(.horizontal)
      Text("\((photos.firstIndex(of:current) ?? 0)+1) von \(photos.count)").font(
        .caption.monospacedDigit()
      ).foregroundStyle(.secondary)
    }.alert(
      "OneDrive", isPresented: Binding(get: { !message.isEmpty }, set: { if !$0 { message = "" } })
    ) {
      Button("OK") {}
    } message: {
      Text(message)
    }.padding(.vertical).background(Color.black.ignoresSafeArea()).preferredColorScheme(.dark).tint(
      .white)
  }
}
