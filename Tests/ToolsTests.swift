import Foundation

@main struct ToolsTests {
  static func main() {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(secondsFromGMT: 0)!
    func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
      cal.date(from: DateComponents(year: year, month: month, day: day))!
    }
    let leap = date(2024, 2, 29)
    precondition(Trip.includes(date(2020, 2, 29), on: leap, calendar: cal))
    precondition(!Trip.includes(leap, on: leap, calendar: cal))
    precondition(!Trip.includes(date(2020, 3, 1), on: leap, calendar: cal))
    precondition(!Trip.includes(nil, on: leap))
    precondition(ExpressPlan.bytes("1,5") == 1_500_000_000)
    for s in ["NaN", "inf", "0", "-1", "1e125", ""] { precondition(ExpressPlan.bytes(s) == nil) }
    precondition(ExpressPlan.pick(["a": 500, "b": 400, "c": 600], target: 900) == ["c", "a"])
    precondition(ExpressPlan.pick(["a": 1, "b": 0], target: 99) == ["a"])
    func shot(_ id: String, _ seconds: Double, _ sig: UInt64, _ score: Int) -> Shot {
      Shot(
        id: id, date: leap.addingTimeInterval(-seconds), signature: sig, sharpness: score,
        pixels: 100)
    }
    let samples = [
      shot("a", 0, 1, 1), shot("b", 5, 3, 5), shot("c", 10, 65535, 3), shot("d", 100, 1, 2),
    ]
    precondition(Shot.groups(samples) == [["b", "a"]])
    print("Trip, Best Shot and Express tests passed")
  }
}
