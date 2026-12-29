import AVKit
import Photos
import SwiftUI

struct VideoList: View {
  @EnvironmentObject var lib: Library
  var body: some View {
    let videos = lib.assets.filter { $0.mediaType == .video }.sorted {
      (lib.sizes[$0.localIdentifier] ?? 0) > (lib.sizes[$1.localIdentifier] ?? 0)
    }
    List {
      if videos.isEmpty { ContentUnavailableView("Keine Videos", systemImage: "video") }
      ForEach(videos, id: \.localIdentifier) { item in
        NavigationLink {
          Compression(item: item)
        } label: {
          HStack {
            Thumb(asset: item)
            VStack(alignment: .leading) {
              Text(item.month)
              Text("\(item.pixelWidth) × \(item.pixelHeight) · \(Int(item.duration)) s")
              if let bytes = lib.sizes[item.localIdentifier] {
                Text(space(bytes)).foregroundStyle(.secondary)
              }
            }
          }
        }
      }
    }.navigationTitle("Videos verkleinern")
  }
}

enum Transcode {
  static func run(_ asset: AVAsset, to url: URL, hd: Bool) async throws -> Int64 {
    let preset = hd ? AVAssetExportPresetHEVC1920x1080 : AVAssetExportPreset1280x720
    guard let session = AVAssetExportSession(asset: asset, presetName: preset),
      session.supportedFileTypes.contains(.mov)
    else { throw DriveError("Dieses Video unterstützt das gewählte Format nicht.") }
    session.outputURL = url
    session.outputFileType = .mov
    try Task.checkCancellation()
    await withTaskCancellationHandler(
      operation: {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
          session.exportAsynchronously { continuation.resume() }
        }
      }, onCancel: { session.cancelExport() })
    try Task.checkCancellation()
    guard session.status == .completed else {
      throw session.error ?? DriveError("Export fehlgeschlagen.")
    }
    let output = AVURLAsset(url: url)
    let sourceDuration = try await asset.load(.duration).seconds
    let duration = try await output.load(.duration).seconds
    guard duration > 0, abs(sourceDuration - duration) < 0.5,
      try await !output.loadTracks(withMediaType: .video).isEmpty,
      let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > 0
    else { throw DriveError("Die Ausgabe ist unvollständig.") }
    if try await !asset.loadTracks(withMediaType: .audio).isEmpty,
      try await output.loadTracks(withMediaType: .audio).isEmpty
    {
      throw DriveError("Tonspur fehlt.")
    }
    return Int64(size)
  }
}

struct Compression: View {
  let item: PHAsset
  @State var hd = true
  @State var working = false
  @State var saving = false
  @State var file: URL?
  @State var player: AVPlayer?
  @State var before: Int64 = 0
  @State var after: Int64 = 0
  @State var message = ""
  var body: some View {
    List {
      if let player {
        VideoPlayer(player: player).frame(height: 260)
      } else {
        NavigationLink("Original ansehen") { Highlights(asset: item) }
      }
      Picker("Ausgabe", selection: $hd) {
        Text("1080p HEVC").tag(true)
        Text("720p").tag(false)
      }.disabled(working || file != nil)
      Text(
        "Erstellt eine zusätzliche Kopie. Qualität und Metadaten können sich ändern. Das Original bleibt in Fotos. Nur lokal verfügbare Videos."
      ).font(.footnote)
      if before > 0 { LabeledContent("Quelle", value: space(before)) }
      if after > 0 { LabeledContent("Export", value: space(after)) }
      if !message.isEmpty { Text(message) }
      if working {
        ProgressView("Video wird verkleinert …")
        Button("Abbrechen") { working = false }
      } else if let file {
        LabeledContent("Kleiner um", value: space(before - after))
        Button("Kopie in Fotos speichern") {
          saving = true
          Task { await save(file) }
        }.disabled(saving)
        Button("Vorschau verwerfen", role: .destructive) { clear() }.disabled(saving)
      } else {
        Button("Vorschau erstellen") { working = true }
      }
    }.navigationTitle("Komprimieren").task(id: working) { if working { await convert() } }
      .onDisappear {
        working = false
        if !saving { clear() }
      }
  }
  func clear() {
    player?.pause()
    player = nil
    if let file { try? FileManager.default.removeItem(at: file) }
    file = nil
    after = 0
  }
  func convert() async {
    message = ""
    before = 0
    after = 0
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(
      UUID().uuidString + ".mov")
    defer {
      if file != url { try? FileManager.default.removeItem(at: url) }
      working = false
    }
    do {
      let asset: AVAsset? = await withCheckedContinuation { c in
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = false
        PHImageManager.default().requestAVAsset(forVideo: item, options: options) { asset, _, _ in
          c.resume(returning: asset)
        }
      }
      guard let asset = asset as? AVURLAsset,
        let size = try asset.url.resourceValues(forKeys: [.fileSizeKey]).fileSize
      else {
        throw DriveError(
          "Lokale Videodatei fehlt. Lade das Original in Fotos oder wähle ein unbearbeitetes Video."
        )
      }
      before = Int64(size)
      let bytes = try await Transcode.run(asset, to: url, hd: hd)
      try Task.checkCancellation()
      after = bytes
      guard bytes < before else {
        message = "Diese Einstellung spart keinen Platz. Die Ausgabe wurde verworfen."
        return
      }
      file = url
      player = AVPlayer(url: url)
    } catch {
      if !Task.isCancelled {
        message = error.localizedDescription
        Insights.log { $0.failures += 1 }
      }
    }
  }
  func save(_ url: URL) async {
    defer {
      saving = false
      clear()
    }
    do {
      try await PHPhotoLibrary.shared().performChanges {
        let request = PHAssetCreationRequest.forAsset()
        request.creationDate = item.creationDate
        request.addResource(with: .video, fileURL: url, options: nil)
      }
      Insights.log {
        $0.compressed += 1
        $0.bytes += before - after
      }
      message = "Kopie gespeichert. Das Original bleibt erhalten."
    } catch {
      message = error.localizedDescription
      Insights.log { $0.failures += 1 }
    }
  }
}
