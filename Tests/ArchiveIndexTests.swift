import Foundation

@main
struct ArchiveIndexTests {
  static func main() async throws {
    let index = ArchiveIndex { url in
      let json: String
      switch url.path {
      case "/v1.0/me/drive/special/approot":
        json = #"{"id":"app","name":"SwipeClean","folder":{}}"#
      case "/v1.0/me/drive/items/app/children":
        json =
          #"{"value":[{"id":"y","name":"2026","folder":{}},{"id":"movie","name":"IMG.MOV","file":{"mimeType":"video/quicktime"}}]}"#
      case "/v1.0/me/drive/items/y/children":
        json =
          #"{"value":[{"id":"dec","name":"12","folder":{}},{"id":"jan","name":"01","folder":{}}]}"#
      case "/v1.0/me/drive/items/dec/children":
        json =
          #"{"value":[{"id":"a","name":"A.HEIC"}],"@odata.nextLink":"https://graph.microsoft.com/v1.0/next"}"#
      case "/v1.0/next":
        json =
          #"{"value":[{"id":"a","name":"A.HEIC"},{"id":"b","name":"B","file":{"mimeType":"image/jpeg"}},{"id":"app","name":"SwipeClean","folder":{}}]}"#
      case "/v1.0/me/drive/items/jan/children":
        json = #"{"value":[{"id":"c","name":"C.png"}]}"#
      default: fatalError("Unexpected URL: \(url)")
      }
      return Data(json.utf8)
    }
    var albums = [[ArchivePhoto]]()
    try await index.load { albums.append($0) }
    precondition(albums.map { $0.map(\.id) } == [["movie"], ["a", "b"], ["c"]])
    precondition(albums.map { $0[0].album } == ["SwipeClean", "2026 / 12", "2026 / 01"])
    precondition(albums[0][0].video)
    let group = UUID().uuidString
    let hash = Data(repeating: 255, count: 32).base64EncodedString()
    let date = Date(timeIntervalSince1970: 1_700_000_000)
    func name(_ kind: String) -> String {
      ArchivePart.name(
        group: group, date: date, kind: kind, hash: hash, filename: "IMG_01_foo.HEIC")
    }
    precondition(ArchivePart(name("live"))?.hash == hash)
    precondition(ArchivePart(name("live"))?.filename == "IMG_01_foo.HEIC")
    precondition(ArchivePart(name("live"))?.date == date)
    precondition(ArchivePart(name("unknown")) == nil)
    for count in 0...2 {
      let live = ArchiveIndex { url in
        if url.path.hasSuffix("approot") {
          return Data(#"{"id":"root","name":"Root","folder":{}}"#.utf8)
        }
        let entries =
          [["name": name("live"), "id": "photo"]]
          + (0..<count).map { ["name": name("motion"), "id": "m" + String($0)] }
        return try JSONSerialization.data(withJSONObject: ["value": entries])
      }
      var list = [ArchivePhoto]()
      try await live.load { list += $0 }
      precondition(list.count == 1 && list[0].motionID == (count == 1 ? "m0" : nil))
    }
    for url in ["https://example.org/v1.0/next", "http://graph.microsoft.com/v1.0/next"] {
      do {
        try ArchiveIndex.validate(URL(string: url)!)
        fatalError("Invalid next link accepted")
      } catch URLError.badURL {}
    }
    var inventory = Inventory()
    let known = ["a": ArchiveReceipt(tag: "1", name: "example", hash: hash, localID: nil)]
    precondition(inventory.issues(known).count == 1)
    func entry(_ id: String, _ name: String, _ tag: String) throws -> ArchiveIndex.Entry {
      try JSONDecoder().decode(
        ArchiveIndex.Entry.self,
        from: JSONSerialization.data(withJSONObject: ["id": id, "name": name, "eTag": tag]))
    }
    inventory.add(try entry("a", name("live"), "2"), folder: "parent")
    precondition(inventory.issues(known).count == 2)
    inventory.add(try entry("m", name("motion"), "1"), folder: "parent")
    precondition(inventory.issues(known).count == 1)
    precondition(inventory.issues([:]).isEmpty)
    print("Archive index, missing files, version changes and Live Photo tests passed")
  }
}
