import Foundation

@main struct CleanupRulesTests {
  static func main() throws {
    let now = Date()
    let cal = Calendar.current
    let edge = cal.date(byAdding: .day, value: -30, to: now)!
    precondition(!CleanupRules.oldRecording(edge, days: 30, now: now))
    precondition(CleanupRules.oldRecording(edge.addingTimeInterval(-1), days: 30, now: now))
    precondition(!CleanupRules.oldRecording(edge, days: 45, now: now))
    precondition(!CleanupRules.oldRecording(nil, days: 1))
    precondition(CleanupRules.messenger("WhatsApp Image.jpg"))
    precondition(CleanupRules.messenger("VID-20260303-WA1234.mp4"))
    precondition(!CleanupRules.messenger("IMG_0123.jpg"))
    for duration: Double in [0.2, 15, 120] {
      let times = CleanupRules.times(duration: duration)
      precondition(times == times.sorted() && times.allSatisfy { $0 > 0 && $0 < duration })
    }
    precondition(CleanupRules.times(duration: .nan).isEmpty)
    for mask in 0..<16 {
      let wifiOnly = mask & 1 != 0
      let powerOnly = mask & 2 != 0
      let wifi = mask & 4 != 0
      let power = mask & 8 != 0
      let permitted = CleanupRules.permitted(
        wifiOnly: wifiOnly, powerOnly: powerOnly, wifi: wifi, powered: power)
      precondition(permitted == !((wifiOnly && !wifi) || (powerOnly && !power)))
    }
    var model = PreferencesModel()
    for _ in 0..<7 { model.record("a", "archive") }
    for _ in 0..<2 { model.record("a", "trash") }
    precondition(model.suggestion("a") == nil)
    model.record("a", "keep")
    let decoded = try JSONDecoder().decode(PreferencesModel.self, from: JSONEncoder().encode(model))
    precondition(
      decoded.suggestion("a")?.percent == 70 && decoded.suggestion("a")?.choice == "archive")
    model.record("a", "trash")
    precondition(model.suggestion("a") == nil && model.suggestion("b") == nil)
    print("Recording age, messenger patterns, highlights, transfer settings and learning passed")
  }
}
