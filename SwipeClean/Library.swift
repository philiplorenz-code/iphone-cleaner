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
}
extension PHAsset {
  var live: Bool { mediaSubtypes.contains(.photoLive) }
  var month: String {
    creationDate?.formatted(.dateTime.year().month(.wide).locale(Locale(identifier: "de_DE")))
      ?? "Ohne Datum"
  }
}

@MainActor final class Library: ObservableObject {
  @Published var sizes = [String: Int64]()
  @Published var assets = [PHAsset]()
  @Published var deck = [PHAsset]()
  @Published var filter = Filter.all { didSet { rebuild() } }
  @Published var month = "Alle Monate" { didSet { rebuild() } }
  @Published var months = [String]()
  @Published var access = PHPhotoLibrary.authorizationStatus(for: .readWrite)
  @Published var marks =
    (try? JSONDecoder().decode(
      [Mark].self, from: UserDefaults.standard.data(forKey: "marks") ?? Data())) ?? []
  {
    didSet { UserDefaults.standard.set(try? JSONEncoder().encode(marks), forKey: "marks") }
  }
  @Published var error: String?
  @Published var busy = false
  @Published var analysis: String?
  @Published var similar = Set<String>()
  @Published var groups = [[String]]()
  @Published var trip: Date? { didSet { rebuild() } }
  @Published var blurry = Set<String>()
  @Published var total = 0
  @Published var scanned = false
  var byID = [String: PHAsset]()
  var allowed: Bool { access == .authorized || access == .limited }
  var pending: [Mark] { marks.filter { $0.choice != .keep && byID[$0.id] != nil } }
  var ordinary: [Mark] { pending.filter { $0.express != true } }
  var deletable: [Mark] { pending.filter { $0.choice == .trash || $0.verified } }
  func load() {
    access = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    guard allowed else {
      assets = []
      deck = []
      byID = [:]
      return
    }
    let options = PHFetchOptions()
    options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
    options.predicate = NSPredicate(format: "mediaType == 1 OR mediaType == 2")
    let result = PHAsset.fetchAssets(with: options)
    var list = [PHAsset]()
    var seen = Set<String>()
    var names = [String]()
    result.enumerateObjects { item, _, _ in
      list.append(item)
      if seen.insert(item.month).inserted { names.append(item.month) }
    }
    assets = list
    months = names
    byID = Dictionary(uniqueKeysWithValues: list.map { ($0.localIdentifier, $0) })
    if !seen.contains(month) { month = "Alle Monate" }
    rebuild()
  }
  func rebuild() {
    let done = Set(marks.map(\.id))
    let items = assets.filter { item in
      if let trip { return Trip.includes(item.creationDate, on: trip) }
      if month != "Alle Monate" && month != item.month { return false }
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
    total = items.count
    deck = items.reversed().filter { !done.contains($0.localIdentifier) }
  }
  func choose(_ choice: Choice, _ asset: PHAsset) {
    guard deck.last?.localIdentifier == asset.localIdentifier, !busy else { return }
    marks.append(Mark(id: asset.localIdentifier, choice: choice, edited: asset.modificationDate))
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
      guard let mark = valid[item.localIdentifier], mark.edited == item.modificationDate,
        mark.express != true || (!item.isFavorite && item.restorableOriginal),
        item.canPerform(.delete)
      else {
        error =
          "Ein Objekt wurde bearbeitet oder lässt sich nicht löschen. Nimm die Auswahl dafür zurück und prüfe es erneut."
        return
      }
    }
    guard fetch.count == selection.count else {
      load()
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
      marks.removeAll { ids.contains($0.id) }
      load()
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
