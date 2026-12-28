import Photos
import UIKit

extension Library {
  func scan() async {
    guard analysis == nil else { return }
    let items = assets.filter { $0.mediaType == .image }
    var shots = [Shot]()
    defer { analysis = nil }
    var seen = [UInt64: String]()
    var matches = Set<String>()
    var soft = Set<String>()
    for (i, item) in items.enumerated() {
      if Task.isCancelled { return }
      if i % 10 == 0 { analysis = "Analyse \(i) / \(items.count)" }
      guard let cg = await preview(item, width: 180, network: false)?.cgImage else { continue }
      var pixels = [UInt8](repeating: 0, count: 64 * 64)
      pixels.withUnsafeMutableBytes { ptr in
        let ctx = CGContext(
          data: ptr.baseAddress, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 64,
          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)
        ctx?.draw(cg, in: CGRect(x: 0, y: 0, width: 64, height: 64))
      }
      var score = 0
      var signature: UInt64 = 0
      for y in 1...62 {
        for x in 1...62 {
          let p = y * 64 + x
          let a = 4 * Int(pixels[p]) - Int(pixels[p - 1]) - Int(pixels[p + 1])
          score += abs(a - Int(pixels[p - 64]) - Int(pixels[p + 64]))
        }
      }
      for y in 0..<8 {
        for x in 0..<8 {
          let p = (y * 8 + 4) * 64 + x * 7 + 3
          signature = (signature << 1) | (pixels[p] > pixels[p + 7] ? 1 : 0)
        }
      }
      if let date = item.creationDate {
        shots.append(
          Shot(
            id: item.localIdentifier, date: date, signature: signature,
            sharpness: score, pixels: item.pixelWidth * item.pixelHeight))
      }
      if score < 25000 { soft.insert(item.localIdentifier) }
      if let other = seen[signature] {
        matches.insert(other)
        matches.insert(item.localIdentifier)
      }
      seen[signature] = item.localIdentifier
    }
    groups = Shot.groups(shots)
    similar = matches.union(groups.joined())
    blurry = soft
    scanned = true
    rebuild()
  }
}
