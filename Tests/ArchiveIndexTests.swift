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
        json = #"{"value":[{"id":"y","name":"2026","folder":{}},{"id":"movie","name":"IMG.MOV","file":{"mimeType":"video/quicktime"}}]}"#
      case "/v1.0/me/drive/items/y/children":
        json = #"{"value":[{"id":"dec","name":"12","folder":{}},{"id":"jan","name":"01","folder":{}}]}"#
      case "/v1.0/me/drive/items/dec/children":
        json = #"{"value":[{"id":"a","name":"A.HEIC"}],"@odata.nextLink":"https://graph.microsoft.com/v1.0/next"}"#
      case "/v1.0/next":
        json = #"{"value":[{"id":"a","name":"A.HEIC"},{"id":"b","name":"B","file":{"mimeType":"image/jpeg"}},{"id":"app","name":"SwipeClean","folder":{}}]}"#
      case "/v1.0/me/drive/items/jan/children":
        json = #"{"value":[{"id":"c","name":"C.png"}]}"#
      default: fatalError("Unexpected URL: \(url)")
      }
      return Data(json.utf8)
    }
    var albums = [[ArchivePhoto]]()
    try await index.load { albums.append($0) }
    precondition(albums.map { $0.map(\.id) } == [["a","b"],["c"]])
    precondition(albums.map { $0[0].album } == ["2026 / 12","2026 / 01"])
    for url in ["https://example.org/v1.0/next","http://graph.microsoft.com/v1.0/next"] {
      do { try ArchiveIndex.validate(URL(string:url)!); fatalError("Invalid next link accepted") }
      catch URLError.badURL {}
    }
    print("Archive index tests passed")
  }
}
