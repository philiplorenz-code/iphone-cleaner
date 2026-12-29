import CryptoKit
import Photos
import SwiftUI
import UniformTypeIdentifiers

struct Review: View {
  @EnvironmentObject var drive: OneDrive
  @EnvironmentObject var lib: Library
  @Environment(\.dismiss) var dismiss
  var expressOnly = false
  var inboxOnly = false
  private var pending: [Mark] {
    if inboxOnly { return lib.inboxMarks }
    return expressOnly ? lib.pending.filter { $0.express == true } : lib.ordinary
  }
  private var deletable: [Mark] {
    pending.filter { lib.byID[$0.id]?.isFavorite == false && ($0.choice == .trash || $0.verified) }
  }
  @State private var export: Export?
  @State private var verifying: Mark?
  @State private var confirm = false
  @State private var selection = [Mark]()
  @State private var importing = false
  var body: some View {
    NavigationStack {
      List {
        Section {
          Text(
            "Behalten: \(lib.marks.filter{$0.choice == .keep}.count) · Vorgemerkt: \(pending.count)"
          )
        }
        Section("Privates OneDrive") {
          if drive.connected {
            NavigationLink {
              Gallery()
            } label: {
              Label("OneDrive-Archiv ansehen", systemImage: "cloud.fill")
            }
            Button("Alle vorgemerkten Dateien hochladen") {
              Task { await uploadAll() }
            }.disabled(!pending.contains { $0.choice == .archive && !$0.verified })
            Button("Verbindung trennen") { drive.disconnect() }
          } else {
            Button("Mit Microsoft anmelden") { Task { await drive.login() } }
          }
          Text(
            "Deine Regeln für WLAN und Strom gelten. SwipeClean lädt die Dateien in den App-Ordner nach Jahr und Monat und liest sie zur Kontrolle zurück. Lass die App dabei geöffnet."
          ).font(.footnote).foregroundStyle(.secondary)
          if let notice = drive.notice { Text(notice).font(.footnote).foregroundStyle(.orange) }
        }
        if !expressOnly {
          Section {
            Text(
              "Alternativ über Dateien exportieren und alle Teile erneut auswählen. Beim manuellen Export musst du den Cloud-Speicherort selbst prüfen."
            ).font(.footnote).foregroundStyle(.secondary)
          }
        }
        ForEach(pending, id: \.id) { mark in
          if let asset = lib.byID[mark.id] {
            HStack {
              Thumb(asset: asset)
              VStack(alignment: .leading, spacing: 6) {
                Text(
                  mark.choice == .trash ? "Löschen" : mark.verified ? "Kopie geprüft" : "OneDrive"
                ).bold()
                Text(asset.month).font(.caption)
                if asset.isFavorite {
                  Label("Favorit geschützt · Zurück wählen", systemImage: "heart.fill").font(
                    .caption)
                }
                if !asset.isFavorite && mark.choice == .archive && !mark.verified
                  && mark.express != true
                {
                  Button("Exportieren") { prepare(mark, asset) }
                  if mark.hashes != nil {
                    Button("Kopie prüfen") {
                      verifying = mark
                      importing = true
                    }
                  }
                }
              }
              Spacer()
              Button("Zurück") { lib.undo(mark.id) }.font(.caption)
            }.buttonStyle(.borderless)
          }
        }
        Section {
          Button("Jetzt \(deletable.count) löschen", role: .destructive) {
            selection = deletable
            confirm = true
          }.disabled(deletable.isEmpty)
        } footer: {
          Text(
            "Bei iCloud-Fotos betrifft das alle synchronisierten Geräte. Ungeprüfte Archivdateien bleiben erhalten."
          )
        }
      }.disabled(lib.busy).overlay {
        if lib.busy {
          ProgressView(drive.progress.isEmpty ? "Dateien verarbeiten …" : drive.progress).padding()
            .background(
              .regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        }
      }
      .navigationTitle(expressOnly ? "Express-Auswahl" : inboxOnly ? "Inbox-Auswahl" : "Auswahl")
      .toolbar { Button("Fertig") { dismiss() }.disabled(lib.busy) }
      .interactiveDismissDisabled(lib.busy)
      .confirmationDialog(
        "\(selection.count) Objekte aus Fotos und iCloud löschen?", isPresented: $confirm,
        titleVisibility: .visible
      ) {
        Button("Aus Fotos löschen", role: .destructive) { Task { await removeChecked() } }
      }
      .alert(
        "Hinweis", isPresented: Binding(get: { lib.error != nil }, set: { _ in lib.error = nil })
      ) {
        Button("OK") {}
      } message: {
        Text(lib.error ?? "")
      }
      .sheet(item: $export) { data in
        ExportPicker(files: data.files).onDisappear {
          try? FileManager.default.removeItem(at: data.folder)
        }
      }
      .fileImporter(
        isPresented: $importing, allowedContentTypes: [.item], allowsMultipleSelection: true
      ) { result in
        guard let mark = verifying else { return }
        verifying = nil
        lib.busy = true
        Task {
          defer { lib.busy = false }
          do {
            let files = try result.get()
            let hashes = try await Task.detached {
              try files.map { url in
                let granted = url.startAccessingSecurityScopedResource()
                defer { if granted { url.stopAccessingSecurityScopedResource() } }
                return try digest(url)
              }.sorted()
            }.value
            guard !hashes.isEmpty, hashes == mark.hashes else {
              lib.error = "Die Dateien stimmen nicht vollständig überein."
              return
            }
            if let i = lib.marks.firstIndex(where: { $0.id == mark.id }) {
              lib.marks[i].verified = true
            }
          } catch { lib.error = error.localizedDescription }
        }
      } onCancellation: {
        verifying = nil
      }
    }
  }
  @MainActor func removeChecked() async {
    guard !lib.busy else { return }
    if selection.contains(where: { $0.copies != nil || $0.express == true }) {
      lib.busy = true
      drive.progress = "OneDrive-Kopien prüfen …"
      do {
        let archive = DriveArchive(token: try await drive.authorize())
        for mark in selection where mark.copies != nil || mark.express == true {
          guard let copies = mark.copies, !copies.isEmpty, copies.count == mark.hashes?.count else {
            throw DriveError("OneDrive-Nachweis fehlt.")
          }
          for copy in copies { try await archive.check(copy) }
        }
      } catch {
        lib.error = error.localizedDescription
        lib.busy = false
        drive.progress = ""
        return
      }
      drive.progress = ""
      lib.busy = false
    }
    await lib.delete(selection)
  }
  func originals(_ asset: PHAsset, folder: URL, resources: [PHAssetResource]) async throws -> (
    [URL], [String]
  ) {
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    guard !resources.isEmpty,
      !asset.live || resources.contains(where: { $0.type == .pairedVideo })
    else { throw CocoaError(.fileReadCorruptFile) }
    var files = [URL]()
    for (n, r) in resources.enumerated() {
      let file = folder.appendingPathComponent(
        "\(folder.lastPathComponent.prefix(8))_\(n)_"
          + (r.originalFilename as NSString).lastPathComponent)
      let options = PHAssetResourceRequestOptions()
      options.isNetworkAccessAllowed = true
      try await PHAssetResourceManager.default().writeData(
        for: r, toFile: file, options: options)
      files.append(file)
    }
    let copies = files
    let hashes = try await Task.detached { try copies.map(digest) }.value

    return (files, hashes)
  }
  func prepare(_ mark: Mark, _ asset: PHAsset) {
    lib.busy = true
    Task {
      defer { lib.busy = false }
      let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      do {
        let (files, hashes) = try await originals(
          asset, folder: folder, resources: PHAssetResource.assetResources(for: asset))
        if let i = lib.marks.firstIndex(where: { $0.id == mark.id }) {
          lib.marks[i].hashes = hashes.sorted()
          export = Export(folder: folder, files: files)
        }
      } catch {
        try? FileManager.default.removeItem(at: folder)
        lib.error = error.localizedDescription
      }
    }
  }
  @MainActor func uploadAll() async {
    guard !lib.busy else { return }
    lib.busy = true
    defer {
      lib.busy = false
      drive.progress = ""
    }
    let queue = pending.filter { $0.choice == .archive && !$0.verified }
    let gate = TransferGate()
    defer { gate.close() }
    do {
      try await gate.start()
      for (index, mark) in queue.enumerated() {
        try gate.check()
        guard let asset = lib.byID[mark.id], !asset.isFavorite,
          asset.modificationDate == mark.edited
        else {
          throw DriveError("Auswahl wurde geändert. Bitte neu auswählen.")
        }
        guard mark.express != true || (!asset.isFavorite && asset.restorableOriginal) else {
          throw DriveError("Dieses Original ist nicht mehr für Express geeignet.")
        }
        drive.progress = "OneDrive · \(index+1) von \(queue.count)"
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
          UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let resources = PHAssetResource.assetResources(for: asset)
        let (files, hashes) = try await originals(asset, folder: folder, resources: resources)
        try gate.check()
        let archive = DriveArchive(
          transport: gate.session, gate: gate, token: try await drive.authorize())
        let root = try await archive.rootID()
        let parent = try await archive.folder(date: asset.creationDate, base: root)
        let simple = asset.restorableOriginal
        var copies = [CloudCopy]()
        for (n, hash) in hashes.enumerated() {
          var file = files[n]
          if simple {
            let r = resources[n]
            let kind =
              asset.live
              ? (r.type == .pairedVideo ? "motion" : "live")
              : (asset.mediaType == .video ? "video" : "photo")
            let name = ArchivePart.name(
              group: folder.lastPathComponent, date: asset.creationDate,
              kind: kind, hash: hash, filename: (r.originalFilename as NSString).lastPathComponent)
            let renamed = folder.appendingPathComponent(name)
            try FileManager.default.moveItem(at: file, to: renamed)
            file = renamed
          }
          let fileSize = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize
          try gate.check()
          let copy = try await archive.uploadTemporaryExport(file, parent: parent, expected: hash)
          copies.append(copy)
          if let bytes = fileSize {
            UserDefaults.standard.set(
              UserDefaults.standard.integer(forKey: "uploadedSize") + bytes, forKey: "uploadedSize")
          }
        }
        try gate.check()
        try ArchiveLedger.record(
          root: root, assetID: mark.id, copies: copies, hashes: hashes,
          names: resources.map(\.originalFilename))
        Insights.log { $0.uploaded += 1 }
        if let i = lib.marks.firstIndex(where: { $0.id == mark.id }) {
          lib.marks[i].copies = copies
          lib.marks[i].hashes = hashes.sorted()
          lib.marks[i].verified = true
        }
      }
    } catch { lib.error = gate.stopped ? TransferGate.notice : error.localizedDescription }
  }
}
func digest(_ url: URL) throws -> String {
  let file = try FileHandle(forReadingFrom: url)
  defer { try? file.close() }
  var hash = SHA256()
  while let data = try file.read(upToCount: 1_048_576), !data.isEmpty { hash.update(data: data) }
  return Data(hash.finalize()).base64EncodedString()
}
struct Export: Identifiable {
  let id = UUID()
  let folder: URL
  let files: [URL]
}
struct ExportPicker: UIViewControllerRepresentable {
  let files: [URL]
  func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
    UIDocumentPickerViewController(forExporting: files, asCopy: true)
  }
  func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}
}
struct Thumb: View {
  let asset: PHAsset
  @State private var image: UIImage?
  var body: some View {
    Group {
      if let image {
        Image(uiImage: image).resizable().scaledToFill()
      } else {
        Color.secondary.opacity(0.1)
      }
    }
    .frame(width: 68, height: 80).clipShape(RoundedRectangle(cornerRadius: 10)).task {
      image = await preview(asset, width: 200)
    }
  }
}
