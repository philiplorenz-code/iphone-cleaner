import Foundation

struct Shot {
  let id: String
  let date: Date
  let signature: UInt64
  let sharpness: Int
  let pixels: Int
  var quality: Double { Double(sharpness) * sqrt(Double(min(pixels, 48_000_000))) }

  // Input is newest first. Bound both the time window and comparison cost.
  static func groups(_ shots: [Shot]) -> [[String]] {
    var clusters = [[Shot]]()
    for shot in shots {
      let match = clusters.indices.reversed().prefix(24).first { index in
        let first = clusters[index][0]
        return abs(first.date.timeIntervalSince(shot.date)) <= 90
          && (first.signature ^ shot.signature).nonzeroBitCount <= 7
          && clusters[index].count < 12
      }
      if let match { clusters[match].append(shot) } else { clusters.append([shot]) }
    }
    return clusters.filter { $0.count > 1 }.map { $0.sorted { $0.quality > $1.quality }.map(\.id) }
  }
}

enum Trip {
  static func key(_ date: Date, calendar: Calendar = .current) -> Int {
    calendar.component(.month, from: date) * 100 + calendar.component(.day, from: date)
  }
  static func includes(_ date: Date?, on day: Date, calendar: Calendar = .current) -> Bool {
    guard let date else { return false }
    return calendar.component(.year, from: date) < calendar.component(.year, from: day)
      && key(date, calendar: calendar) == key(day, calendar: calendar)
  }
}
enum ExpressPlan {
  static func bytes(_ text: String) -> Int64? {
    guard let n = Double(text.replacingOccurrences(of: ",", with: ".")), n >= 0.001, n <= 10000
    else { return nil }
    return Int64(n * 1_000_000_000)
  }
  static func pick(_ sizes: [String: Int64], target: Int64) -> [String] {
    var left = target
    var ids = [String]()
    for (id, size) in sizes.sorted(by: {
      $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value
    }) {
      if left <= 0 { break }
      if size > 0 {
        ids.append(id)
        left -= size
      }
    }
    return ids
  }
}
