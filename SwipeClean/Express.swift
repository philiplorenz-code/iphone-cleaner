import Photos
import SwiftUI

extension PHAsset {
  var restorableOriginal: Bool {
    let parts = PHAssetResource.assetResources(for: self).map(\.type)
    if live { return parts.count == 2 && parts.contains(.photo) && parts.contains(.pairedVideo) }
    return parts == [mediaType == .video ? .video : .photo]
  }
}

private func localBytes(_ item: PHAsset) async -> Int64? {
  if item.mediaType == .video { return await videoSize(item) }
  var total: Int64 = 0
  for resource in PHAssetResource.assetResources(for: item) {
    let count: Int64? = await withCheckedContinuation { cont in
      let opts = PHAssetResourceRequestOptions()
      opts.isNetworkAccessAllowed = false
      var length: Int64 = 0
      PHAssetResourceManager.default().requestData(for: resource, options: opts) { chunk in
        length += Int64(chunk.count)
      } completionHandler: { error in
        cont.resume(returning: error == nil ? length : nil)
      }
    }
    guard let count, count > 0 else { return nil }
    total += count
  }
  return total
}

extension Library {
  func measure(_ item: PHAsset) async -> Int64? {
    let id = item.localIdentifier
    if let saved = sizes[id] { return saved }
    let generation = revision
    guard let bytes = await localBytes(item), bytes > 0, generation == revision, !Task.isCancelled
    else { return nil }
    remember(item) { $0.bytes = bytes }
    sizes[id] = bytes
    return bytes
  }
}

struct Express: View {
  @EnvironmentObject var lib: Library
  @State private var gb = "5"
  @State private var custom = ""
  @State private var run = 0
  @State private var scanning = false
  @State private var status = ""
  @State private var review = false
  @State private var skipped = Set<String>()
  @State private var measured = [String: Int64]()
  @State private var target: Int64 = 0
  var body: some View {
    let goal = ExpressPlan.bytes(gb == "Eigene" ? custom : gb)
    let pending = lib.pending.filter { $0.express == true }
    let used = Set(lib.marks.map(\.id)).union(skipped)
    let available = measured.filter {
      !used.contains($0.key) && lib.byID[$0.key]?.isFavorite == false
    }
    let ids = ExpressPlan.pick(available, target: target)
    let sum = ids.reduce(Int64(0)) { $0 + (available[$1] ?? 0) }
    List {
      Section {
        Picker("GB", selection: $gb) {
          ForEach(["1", "5", "10", "Eigene"], id: \.self) { Text($0 == "Eigene" ? $0 : $0 + " GB") }
        }.pickerStyle(.segmented)
        if gb == "Eigene" { TextField("Ziel in GB", text: $custom).keyboardType(.decimalPad) }
        Button(
          scanning ? "Messung stoppen" : "Stapel zusammenstellen",
          systemImage: scanning ? "stop.circle" : "bolt.fill"
        ) {
          if scanning {
            scanning = false
          } else if let goal {
            target = goal
            scanning = true
            run += 1
          }
        }.disabled(!scanning && goal == nil)
        if !status.isEmpty { Text(status).font(.caption) }
      } header: {
        Text("Wie viel möchtest du auslagern?")
      } footer: {
        Text(
          "Zuerst Videos, bei Bedarf auch Fotos. Gespeicherte Originalgrößen können auch nach iCloud-Auslagerung sichtbar bleiben. Favoriten, bearbeitete und bereits sortierte Aufnahmen bleiben außen vor. Originalgröße und freier Gerätespeicher können durch iCloud und „Zuletzt gelöscht“ abweichen. Für die Kopie und Prüfung brauchst du temporär freien Platz."
        )
      }
      if !pending.isEmpty {
        Button("Express-Auswahl prüfen (\(pending.count))") { review = true }
      }
      NavigationLink {
        Gallery()
      } label: {
        Label("Aus OneDrive zurückholen", systemImage: "icloud.and.arrow.down")
      }
      if target > 0 && !scanning {
        Section {
          ProgressView(value: Double(min(sum, target)), total: Double(target)).tint(.teal)
          Text("\(space(sum)) von \(space(target)) · \(ids.count) Originale").bold()
          if sum < target {
            Text("Mit dieser Auswahl wird das Ziel noch nicht erreicht.").font(.caption)
          }
          Button("Für OneDrive vormerken") {
            let items = ids.compactMap { lib.byID[$0] }
            guard !lib.busy, items.count == ids.count,
              items.allSatisfy({ !$0.isFavorite && $0.restorableOriginal })
            else { return }
            lib.marks += items.map {
              Mark(
                id: $0.localIdentifier, choice: .archive, edited: $0.modificationDate, express: true
              )
            }
            lib.rebuild()
            target = 0
            review = true
          }.disabled(ids.isEmpty || goal != target)
          if !skipped.isEmpty { Button("Übersprungene wieder anzeigen") { skipped = [] } }
        } footer: {
          Text(
            "Beim Überspringen rückt die nächste gemessene Datei nach. Erst nach Upload und Prüfung kannst du das Entfernen bestätigen."
          )
        }
        ForEach(ids, id: \.self) { id in
          if let item = lib.byID[id] {
            HStack {
              Thumb(asset: item)
              VStack(alignment: .leading) {
                Text(space(measured[id] ?? 0)).bold()
                Text(item.month).font(.caption)
                Text(
                  item.live
                    ? "Live Photo"
                    : item.mediaType == .video ? "Video · \(Int(item.duration)) s" : "Foto"
                ).font(.caption)
              }
              Spacer()
              Button("Überspringen") { skipped.insert(id) }.font(.caption).buttonStyle(.borderless)
            }.swipeActions { Button("Überspringen") { skipped.insert(id) }.tint(.indigo) }
          }
        }
      }
    }.navigationTitle("Speicher-Express")
      .sheet(isPresented: $review) { Review(expressOnly: true) }
      .task(id: run) {
        guard scanning else { return }
        defer { lib.cache?.flush() }
        let generation = run
        let revision = lib.revision
        let marked = Set(lib.marks.map(\.id))
        let items = lib.assets.filter { !$0.isFavorite && !marked.contains($0.localIdentifier) }
        var sizes = [String: Int64]()
        skipped = []
        measured = [:]
        var n = 0
        var bytes: Int64 = 0
        for kind in [PHAssetMediaType.video, .image] {
          if kind == .image && bytes >= target { break }
          for item in items where item.mediaType == kind {
            guard revision == lib.revision, generation == run, !Task.isCancelled else { return }
            guard scanning else { break }
            if n % 15 == 0 {
              status = "\(n) geprüft · \(space(bytes))"
              await Task.yield()
            }
            n += 1
            guard item.canPerform(.delete), item.restorableOriginal,
              let size = await lib.measure(item), size > 0
            else { continue }
            sizes[item.localIdentifier] = size
            bytes += size
          }
        }
        guard revision == lib.revision, generation == run, !Task.isCancelled else { return }
        measured = sizes

        status = "\(n) geprüft · \(sizes.count) messbare Originale"
        scanning = false
      }
      .onChange(of: lib.revision) { _, _ in
        scanning = false
        measured = [:]
        target = 0
        status = "Mediathek aktualisiert. Bitte Auswahl neu zusammenstellen."
      }
      .onDisappear { scanning = false }
  }
}
