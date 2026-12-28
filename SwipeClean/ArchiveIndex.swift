import Foundation

struct ArchivePart: Hashable {
  let group: String
  let date: Date?
  let kind: String
  let hash: String
  let filename: String

  static func name(group: String, date: Date?, kind: String, hash: String, filename: String)
    -> String
  {
    let ms = date.map { String(Int64($0.timeIntervalSince1970 * 1000)) } ?? "none"
    let hex = Data(base64Encoded: hash)!.map { String(format: "%02x", $0) }.joined()
    return "sc1_\(group)_\(ms)_\(kind)_\(hex)_\(filename)"
  }

  init?(_ name: String) {
    let p = name.split(separator: "_", maxSplits: 5, omittingEmptySubsequences: false).map(
      String.init)
    guard p.count == 6, p[0] == "sc1", UUID(uuidString: p[1]) != nil,
      p[2] == "none" || Int64(p[2]) != nil, ["photo", "video", "live", "motion"].contains(p[3]),
      p[4].utf8.count == 64, p[4].allSatisfy({ $0.isHexDigit && $0.isASCII }), !p[5].isEmpty
    else { return nil }
    group = p[1]
    date = Int64(p[2]).map { Date(timeIntervalSince1970: Double($0) / 1000) }
    kind = p[3]
    let digits = Array(p[4].utf8)
    hash = Data(
      stride(from: 0, to: 64, by: 2).map {
        UInt8(String(decoding: digits[$0..<$0 + 2], as: UTF8.self), radix: 16)!
      }
    ).base64EncodedString()
    filename = p[5]
  }
}

struct ArchivePhoto: Identifiable, Hashable {
  let id: String
  let name: String
  let album: String
  var video = false
  var part: ArchivePart?
  var motionID: String?
  var motion: ArchivePart?
}

struct ArchiveIndex {
  struct Entry: Decodable {
    struct Folder: Decodable {}
    struct File: Decodable { let mimeType: String? }
    let id: String
    let name: String
    let eTag: String?
    let folder: Folder?
    let file: File?
    var isVideo: Bool {
      file?.mimeType?.lowercased().hasPrefix("video/") == true
        || ["mov", "mp4", "m4v"].contains((name as NSString).pathExtension.lowercased())
    }
    var isPhoto: Bool {
      if file?.mimeType?.lowercased().hasPrefix("image/") == true { return true }
      return ["heic", "heif", "jpg", "jpeg", "png", "gif", "webp", "tiff", "tif", "avif", "dng"]
        .contains((name as NSString).pathExtension.lowercased())
    }
    var pathID: String { id.addingPercentEncoding(withAllowedCharacters: .alphanumerics)! }
  }
  struct Page: Decodable {
    let value: [Entry]
    let next: URL?
    enum CodingKeys: String, CodingKey {
      case value
      case next = "@odata.nextLink"
    }
  }
  static let root = URL(string: "https://graph.microsoft.com/v1.0/me/drive/")!
  static func validate(_ url: URL) throws {
    guard url.scheme == "https", url.host == "graph.microsoft.com", url.user == nil,
      url.password == nil, url.port == nil || url.port == 443, url.path.hasPrefix("/v1.0/")
    else { throw URLError(.badURL) }
  }
  let read: (URL) async throws -> Data
  func load(inspect: ((Entry, String) -> Void)? = nil, onAlbum: ([ArchivePhoto]) async -> Void)
    async throws
  {
    let decoder = JSONDecoder()
    let base = try decoder.decode(
      Entry.self, from: await read(Self.root.appendingPathComponent("special/approot")))
    inspect?(base, "")
    var pending = [(base, "")]
    var seen = Set([base.id])
    while let (folder, path) = pending.popLast() {
      var pageURL = URL(
        string: "items/\(folder.pathID)/children?$select=id,name,folder,file,eTag",
        relativeTo: Self.root
      )?.absoluteURL
      var urls = Set<URL>()
      var children = [Entry]()
      var photos = [ArchivePhoto]()
      var motions = [String: [(String, ArchivePart)]]()
      while let url = pageURL {
        try Task.checkCancellation()
        try Self.validate(url)
        guard urls.insert(url).inserted else { throw URLError(.cannotParseResponse) }
        let page = try decoder.decode(Page.self, from: await read(url))
        for entry in page.value where seen.insert(entry.id).inserted {
          if entry.folder != nil {
            children.append(entry)
          } else {
            inspect?(entry, folder.pathID)
            let part = ArchivePart(entry.name)
            if let part, part.kind == "motion" {
              motions[part.group, default: []].append((entry.id, part))
            } else if entry.isPhoto || entry.isVideo || part != nil {
              photos.append(
                ArchivePhoto(
                  id: entry.id, name: part?.filename ?? entry.name,
                  album: path.isEmpty ? "SwipeClean" : path,
                  video: part.map { $0.kind == "video" } ?? entry.isVideo, part: part))
            }
          }
        }
        pageURL = page.next
      }
      for i in photos.indices {
        if let part = photos[i].part, part.kind == "live",
          let pair = motions[part.group], pair.count == 1, pair[0].1.date == part.date
        {
          photos[i].motionID = pair[0].0
          photos[i].motion = pair[0].1
        }
      }
      if !photos.isEmpty {
        await onAlbum(
          photos.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending })
      }
      for child in children.sorted(by: { $0.name < $1.name }) {
        pending.append((child, path.isEmpty ? child.name : path + " / " + child.name))
      }
    }
  }
}

struct ArchiveReceipt: Codable {
  let tag: String?
  let name: String
  let hash: String?
  let localID: String?
}

struct Inventory {
  var root = ""
  var files = [String: ArchiveIndex.Entry]()
  var pairs = [String: [String]]()
  mutating func add(_ entry: ArchiveIndex.Entry, folder: String) {
    if folder.isEmpty {
      root = entry.pathID
      return
    }
    files[entry.pathID] = entry
    guard let part = ArchivePart(entry.name), ["motion", "live"].contains(part.kind) else { return }
    let key = folder + "/" + part.group + "/" + String(part.date?.timeIntervalSince1970 ?? 0)
    pairs[key, default: []].append(part.kind)
  }
  func issues(_ known: [String: ArchiveReceipt]) -> [String] {
    var warnings = [String]()
    for (id, receipt) in known {
      guard let current = files[id] else {
        warnings.append("Fehlt · " + receipt.name)
        continue
      }
      if let tag = receipt.tag, current.eTag != tag {
        warnings.append("Version geändert · " + receipt.name)
      }
    }
    for (key, parts) in pairs where parts.sorted() != ["live", "motion"] {
      warnings.append(
        "Live Photo unvollständig oder mehrdeutig · "
          + String(key.split(separator: "/")[1].prefix(8)))
    }
    return warnings.sorted()
  }
}
