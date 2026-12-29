import CryptoKit
import Photos
import SwiftUI

enum Choice: String, Codable {
  case keep, trash, archive
  var title: String {
    switch self {
    case .keep: "Behalten"
    case .trash: "Löschen"
    case .archive: "Archivieren"
    }
  }
  var color: Color {
    switch self {
    case .keep: .mint
    case .trash: .pink
    case .archive: .blue
    }
  }
}
enum Filter: String, CaseIterable {
  case all = "Alle"
  case photos = "Fotos"
  case video = "Videos"
  case live = "Live Photos"
  case screenshots = "Screenshots"
  case similar = "Ähnliche"
  case blurry = "Eventuell unscharf"
}
struct Mark: Codable {
  let id: String
  let choice: Choice
  let edited: Date?
  var hashes: [String]?
  var verified = false
  var express: Bool?
  var copies: [CloudCopy]?
  var inbox: Bool?
  var training: String?
  var signals: [String]?
  var decided: Date?
}
extension PHAsset {
  var live: Bool { mediaSubtypes.contains(.photoLive) }
  var month: String {
    creationDate?.formatted(.dateTime.year().month(.wide).locale(Locale(identifier: "de_DE")))
      ?? "Ohne Datum"
  }
}

@MainActor final class Library: NSObject, ObservableObject, PHPhotoLibraryChangeObserver {
  @Published var focus: SuggestionDeck? { didSet { rebuild() } }
  private var albumIDs = Set<String>()
  @Published var messengerIDs = Set<String>()
  var historyModel =
    (try? JSONDecoder().decode(
      PreferencesModel.self, from: UserDefaults.standard.data(forKey: "pastChoices") ?? Data()))
    ?? PreferencesModel()
  @Published var model = PreferencesModel()
  @Published var sizes = [String: Int64]()
  @Published var assets = [PHAsset]()
  @Published var deck = [PHAsset]()
  @Published var filter = Filter.all { didSet { if oldValue != filter { rebuild() } } }
  @Published var month = "Alle Monate" { didSet { if oldValue != month { rebuild() } } }
  @Published var months = [String]()
  @Published var access = PHPhotoLibrary.authorizationStatus(for: .readWrite)
  @Published var marks =
    (try? JSONDecoder().decode(
      [Mark].self, from: UserDefaults.standard.data(forKey: "marks") ?? Data())) ?? []
  {
    didSet {
      UserDefaults.standard.set(try? JSONEncoder().encode(marks), forKey: "marks")
      refreshModel()
    }
  }
  @Published var error: String?
  @Published var busy = false {
    didSet { if !busy && needsReload && !loading { load(force: true) } }
  }
  @Published var analysis: String?
  @Published var similar = Set<String>()
  @Published var groups = [[String]]()
  @Published var trip: Date? { didSet { if oldValue != trip { rebuild() } } }
  @Published var blurry = Set<String>()
  @Published var total = 0
  @Published var scanned = false
  var byID = [String: PHAsset]()
  var allowed: Bool { access == .authorized || access == .limited }
  var pending: [Mark] { marks.filter { $0.choice != .keep && byID[$0.id] != nil } }
  var ordinary: [Mark] { pending.filter { $0.express != true && $0.inbox != true } }
  var deletable: [Mark] { pending.filter { $0.choice == .trash || $0.verified } }
  private(set) var cache: AnalysisCache?
  @Published var revision = 0
  @Published var loading = false
  private var observing = false
  private var fetch: PHFetchResult<PHAsset>?
  private var refresh: Task<Void, Never>?
  private var versions = [String: MediaVersion]()
  private var monthIndex = [String: String]()
  private(set) var imageCount = 0
  private(set) var screenshotCount = 0
  private var needsReload = false
  private var days = [Int: [PHAsset]]()
  func memories(on date: Date) -> [PHAsset] {
    (days[Trip.key(date)] ?? []).filter {
      !$0.isFavorite && Trip.includes($0.creationDate, on: date)
    }
  }

  nonisolated func photoLibraryDidChange(_ change: PHChange) {
    Task { @MainActor in
      guard self.allowed else { return }
      if let fetch = self.fetch, change.changeDetails(for: fetch) == nil { return }
      if self.loading || self.busy { self.needsReload = true } else { self.load(force: true) }
    }
  }

  func load(force: Bool = false) {
    let permission = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    if !force && access == permission && (loading || fetch != nil) { return }
    access = permission
    refresh?.cancel()
    if !allowed {
      loading = false
      fetch = nil
      assets = []
      deck = []
      byID = [:]
      versions = [:]
      monthIndex = [:]
      days = [:]
      months = []
      albumIDs = []
      if permission == .denied || permission == .restricted {
        if cache == nil { cache = AnalysisCache() }
        resetAnalysis()
      }
      return
    }
    if !observing {
      PHPhotoLibrary.shared().register(self)
      observing = true
    }
    needsReload = false
    loading = true
    let needsCache = cache == nil
    refresh = Task {
      let snapshot = await Task.detached(priority: .userInitiated) {
        LibrarySnapshot(openCache: needsCache)
      }.value
      guard !Task.isCancelled else { return }
      if let opened = snapshot.cache {
        opened.onWrite = { NotificationCenter.default.post(name: .backupChanged, object: nil) }
        cache = opened
      }
      fetch = snapshot.fetch
      versions = snapshot.versions
      cache?.reconcile(versions)
      sizes = cache?.rows.compactMapValues(\.bytes) ?? [:]
      assets = snapshot.list
      byID = snapshot.byID
      months = snapshot.months
      monthIndex = snapshot.monthIndex
      days = snapshot.days
      imageCount = snapshot.imageCount
      screenshotCount = snapshot.screenshotCount
      albumIDs = snapshot.messengerIDs
      messengerIDs = albumIDs.union(
        cache?.rows.compactMap { $0.value.messenger == true ? $0.key : nil } ?? [])
      refreshModel()
      revision += 1
      if !months.contains(month) { month = "Alle Monate" }
      restoreGroups()
      rebuild()
      loading = false
      if needsReload && !busy { load(force: true) }
    }
  }

  func remember(_ item: PHAsset, _ edit: (inout AnalysisRecord) -> Void) {
    let id = item.localIdentifier
    guard let version = versions[id], version == item.versionStamp else { return }
    cache?.update(id, version: version, edit: edit)
  }

  func importAnalysis(_ values: [String: AnalysisRecord]) {
    guard let cache else { return }
    for (id, row) in values where row.version.modified != nil && versions[id] == row.version {
      cache.update(id, version: row.version) { $0 = row }
    }
    cache.flush()
    sizes = cache.rows.compactMapValues(\.bytes)
    messengerIDs = albumIDs.union(
      cache.rows.compactMap { $0.value.messenger == true ? $0.key : nil })
    restoreGroups()
    revision += 1
  }
  func resetAnalysis() {
    messengerIDs = albumIDs
    cache?.reconcile([:])
    revision += 1
    sizes = [:]
    restoreGroups()
    rebuild()
  }
  func rebuild() {
    let done = Set(marks.map(\.id))
    let items =
      focus.map { $0.ids.compactMap { byID[$0] } } ?? trip.map { memories(on: $0) }
      ?? assets.filter { item in
        if month != "Alle Monate" && month != monthIndex[item.localIdentifier] { return false }
        switch filter {
        case .all: return true
        case .photos: return item.mediaType == .image
        case .live: return item.live
        case .video: return item.mediaType == .video
        case .screenshots: return item.mediaSubtypes.contains(.photoScreenshot)
        case .similar: return similar.contains(item.localIdentifier)
        case .blurry: return blurry.contains(item.localIdentifier)
        }
      }
    let eligible = items.filter { !$0.isFavorite }
    total = eligible.count
    deck = eligible.reversed().filter { !done.contains($0.localIdentifier) }
  }
  func choose(_ choice: Choice, _ asset: PHAsset) {
    guard deck.last?.localIdentifier == asset.localIdentifier, !busy else { return }
    guard !asset.isFavorite else { return }
    marks.append(manualMark(asset, choice, inbox: focus != nil))
    deck.removeLast()
    if let trip, deck.isEmpty {
      var dates = UserDefaults.standard.array(forKey: "trips") as? [Date] ?? []
      if !dates.contains(where: { Calendar.current.isDate($0, inSameDayAs: trip) }) {
        dates.append(trip)
        UserDefaults.standard.set(dates, forKey: "trips")
      }
    }
  }
  func undo(_ id: String) {
    marks.removeAll { $0.id == id }
    rebuild()
  }
  func delete(_ selection: [Mark]) async {
    guard !busy, !selection.isEmpty else { return }
    busy = true
    defer { busy = false }
    let fetch = PHAsset.fetchAssets(withLocalIdentifiers: selection.map(\.id), options: nil)
    let valid = Dictionary(uniqueKeysWithValues: deletable.map { ($0.id, $0) })
    for i in 0..<fetch.count {
      let item = fetch.object(at: i)
      guard !item.isFavorite, let mark = valid[item.localIdentifier],
        mark.edited == item.modificationDate,
        mark.express != true || (!item.isFavorite && item.restorableOriginal),
        item.canPerform(.delete)
      else {
        error =
          "Ein Objekt wurde bearbeitet oder lässt sich nicht löschen. Nimm die Auswahl dafür zurück und prüfe es erneut."
        return
      }
    }
    guard fetch.count == selection.count else {
      load(force: true)
      error = "Die Mediathek hat sich geändert. Bitte erneut prüfen."
      return
    }
    do {
      try await PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.deleteAssets(fetch) }
      let ids = Set(selection.map(\.id))
      let removed = ids.filter { byID[$0]?.mediaType == .video }.reduce(Int64(0)) {
        $0 + (sizes[$1] ?? 0)
      }
      let prefs = UserDefaults.standard
      prefs.set(prefs.integer(forKey: "removedTotal") + ids.count, forKey: "removedTotal")
      prefs.set(
        prefs.integer(forKey: "removedVideoBytes") + Int(removed), forKey: "removedVideoBytes")
      Insights.log { $0.removed += ids.count }
      commitLearning(selection)
      marks.removeAll { ids.contains($0.id) }
      load(force: true)
    } catch { self.error = error.localizedDescription }
  }
}

func preview(_ asset: PHAsset, width: CGFloat, network: Bool = true) async -> UIImage? {
  await withCheckedContinuation { continuation in
    let o = PHImageRequestOptions()
    o.isNetworkAccessAllowed = network
    o.deliveryMode = .highQualityFormat
    o.resizeMode = .fast
    PHImageManager.default().requestImage(
      for: asset, targetSize: CGSize(width: width, height: width), contentMode: .aspectFit,
      options: o
    ) { image, info in
      if (info?[PHImageResultIsDegradedKey] as? Bool) != true {
        continuation.resume(returning: image)
      }
    }
  }
}

extension PHAsset {
  var versionStamp: MediaVersion {
    MediaVersion(
      modified: modificationDate, width: pixelWidth, height: pixelHeight, duration: duration,
      type: mediaType.rawValue)
  }
}

private struct LibrarySnapshot {
  let fetch: PHFetchResult<PHAsset>
  let cache: AnalysisCache?
  var messengerIDs = Set<String>()
  var imageCount = 0
  var screenshotCount = 0
  var list = [PHAsset]()
  var byID = [String: PHAsset]()
  var versions = [String: MediaVersion]()
  var months = [String]()
  var monthIndex = [String: String]()
  var days = [Int: [PHAsset]]()

  init(openCache: Bool) {
    cache = openCache ? AnalysisCache() : nil
    let options = PHFetchOptions()
    options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
    options.predicate = NSPredicate(format: "mediaType == 1 OR mediaType == 2")
    fetch = PHAsset.fetchAssets(with: options)
    let albums = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil)
    for i in 0..<albums.count {
      let album = albums.object(at: i)
      if album.localizedTitle?.lowercased().contains("whatsapp") == true {
        let media = PHAsset.fetchAssets(in: album, options: nil)
        for j in 0..<media.count { messengerIDs.insert(media.object(at: j).localIdentifier) }
      }
    }
    let calendar = Calendar.current
    var names = [DateComponents: String]()
    for index in 0..<fetch.count {
      let item = fetch.object(at: index)
      let id = item.localIdentifier
      if item.mediaType == .image { imageCount += 1 }
      if item.mediaSubtypes.contains(.photoScreenshot) { screenshotCount += 1 }
      list.append(item)
      byID[id] = item
      versions[id] = item.versionStamp
      if let date = item.creationDate {
        days[Trip.key(date, calendar: calendar), default: []].append(item)
      }
      let key =
        item.creationDate.map { calendar.dateComponents([.year, .month], from: $0) }
        ?? DateComponents()
      if names[key] == nil {
        let label = item.month
        names[key] = label
        months.append(label)
      }
      monthIndex[id] = names[key]
    }
  }
}
