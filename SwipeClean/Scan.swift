import Photos
import UIKit

extension Library {
  func scan() async {
    guard analysis == nil else { return }
    let generation = revision
    let items = assets.filter {
      $0.mediaType == .image && cache?.rows[$0.localIdentifier]?.features == nil
    }
    defer {
      cache?.flush()
      analysis = nil
      restoreGroups()
      if filter == .similar || filter == .blurry { rebuild() }
    }
    for (i, item) in items.enumerated() {
      guard !Task.isCancelled, generation == revision else { return }
      if i % 10 == 0 { analysis = "Neue Bilder \(i) / \(items.count)" }
      guard let cg = await preview(item, width: 180, network: false)?.cgImage else { continue }
      let features = await Task.detached { Self.analyze(cg) }.value
      guard generation == revision else { return }
      remember(item) { $0.features = features }
    }
  }

  func classify(_ item: PHAsset, image: UIImage? = nil) async -> DocumentHint? {
    if let saved = cache?.rows[item.localIdentifier]?.hint { return saved }
    let generation = revision
    let input: UIImage?
    if let image { input = image } else { input = await preview(item, width: 1100, network: false) }
    guard let input, !Task.isCancelled, let found = try? await Recognition.extract(input),
      !Task.isCancelled, generation == revision
    else { return nil }
    let hint = DocumentHint(tag: found.tag, document: found.document)
    remember(item) { $0.hint = hint }
    return hint
  }

  func restoreGroups() {
    var shots = [Shot]()
    var seen = [UInt64: String]()
    var matches = Set<String>()
    var soft = Set<String>()
    var processed = 0
    for item in assets {
      guard let features = cache?.rows[item.localIdentifier]?.features else { continue }
      processed += 1
      let score = features.sharpness
      let signature = features.signature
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
    scanned = processed > 0
  }
  nonisolated static func analyze(_ cg: CGImage) -> VisualFeatures {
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
    return VisualFeatures(signature: signature, sharpness: score)
  }
}
