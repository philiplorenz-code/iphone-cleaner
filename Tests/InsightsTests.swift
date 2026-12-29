import Foundation

@main struct InsightsTests {
  static func main() throws {
    let terms = Subjects.query("Zeig mir alle Fotos von meinem Auto am Strand")
    precondition(Subjects.matches(terms, labels: ["car", "beach"]))
    precondition(!Subjects.matches(terms, labels: ["car"]))
    precondition(!Subjects.matches(Subjects.query("alle Fotos"), labels: ["cat"]))
    let votes = ["cat": ["keep": 18, "trash": 1], "Fotos": ["trash": 18]]
    precondition(Prediction.predict(["cat"], counts: votes)?.choice == "keep")
    precondition(Prediction.predict(["cat", "Fotos"], counts: votes) == nil)
    precondition(Prediction.predict(["cat"], counts: ["cat": ["keep": 7]]) == nil)
    var state = Insights()
    state.months["2025-12"] = Activity(removed: 7)
    state.months["2026-01"] = Activity(removed: 2, uploaded: 1, bytes: 100)
    state.months["2026-02"] = Activity(removed: 1)
    state.inbox["x"] = "Gesendet"
    let copy = try JSONDecoder().decode(Insights.self, from: JSONEncoder().encode(state))
    precondition(copy.inbox["x"] == "Gesendet")
    precondition(
      Activity.total(copy.months, prefix: "2026") == Activity(removed: 3, uploaded: 1, bytes: 100))
    precondition(copy.valid)
    state.months["2025-12"]?.bytes = -1
    precondition(!state.valid)
    print("Search, conflicting predictions, cold start, inbox persistence and yearly totals passed")
  }
}
