import Foundation

enum CleanupRules {
  static func oldRecording(
    _ date: Date?, days: Int, now: Date = Date(), calendar: Calendar = .current
  ) -> Bool {
    guard let date, let cutoff = calendar.date(byAdding: .day, value: -max(days, 1), to: now) else {
      return false
    }
    return date < cutoff
  }
  static func messenger(_ name: String) -> Bool {
    let n = name.lowercased()
    return n.contains("whatsapp")
      || n.range(of: #"^(img|vid)-[0-9]{8}-wa[0-9]+\."#, options: .regularExpression) != nil
  }
  static func times(duration: Double) -> [Double] {
    guard duration.isFinite, duration > 0 else { return [] }
    let count = duration > 60 ? 10 : 6
    return (0..<count).map { (Double($0) + 0.5) * duration / Double(count) }
  }
  static func permitted(wifiOnly: Bool, powerOnly: Bool, wifi: Bool, powered: Bool) -> Bool {
    (!wifiOnly || wifi) && (!powerOnly || powered)
  }
}

struct PreferencesModel: Codable {
  var counts = [String: [String: Int]]()
  mutating func record(_ group: String, _ value: String) {
    counts[group, default: [:]][value, default: 0] += 1
  }
  func suggestion(_ group: String) -> (choice: String, percent: Int, total: Int)? {
    guard let data = counts[group], let best = data.max(by: { $0.value < $1.value }) else {
      return nil
    }
    let total = data.values.reduce(0, +)
    guard total >= 10, best.value * 100 >= 70 * total else { return nil }
    return (best.key, best.value * 100 / total, total)
  }
}
