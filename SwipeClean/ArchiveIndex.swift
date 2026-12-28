import Foundation

struct ArchivePhoto: Identifiable, Hashable {
  let id: String
  let name: String
  let album: String
}

struct ArchiveIndex {
  struct Entry: Decodable {
    struct Folder: Decodable {}
    struct File: Decodable { let mimeType: String? }
    let id: String
    let name: String
    let folder: Folder?
    let file: File?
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
  func load(onAlbum: ([ArchivePhoto]) async -> Void) async throws {
    let decoder = JSONDecoder()
    let base = try decoder.decode(
      Entry.self, from: await read(Self.root.appendingPathComponent("special/approot")))
    var pending = [(base, "")]
    var seen = Set([base.id])
    while let (folder, path) = pending.popLast() {
      var pageURL = URL(
        string: "items/\(folder.pathID)/children?$select=id,name,folder,file", relativeTo: Self.root
      )?.absoluteURL
      var urls = Set<URL>()
      var children = [Entry]()
      var photos = [ArchivePhoto]()
      while let url = pageURL {
        try Task.checkCancellation()
        try Self.validate(url)
        guard urls.insert(url).inserted else { throw URLError(.cannotParseResponse) }
        let page = try decoder.decode(Page.self, from: await read(url))
        for entry in page.value where seen.insert(entry.id).inserted {
          if entry.folder != nil {
            children.append(entry)
          } else if entry.isPhoto {
            photos.append(
              ArchivePhoto(
                id: entry.id, name: entry.name, album: path.isEmpty ? "SwipeClean" : path))
          }
        }
        pageURL = page.next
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
