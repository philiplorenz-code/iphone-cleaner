import Photos
import SwiftUI
import UserNotifications

struct TimeTrip: View {
  @EnvironmentObject var lib: Library
  @State private var date = Date()
  @State private var open = false
  @State private var reminder = false
  @State private var denied = false
  @State private var days = [Date]()
  @State private var failure: String?
  private let center = UNUserNotificationCenter.current()
  private let key = "dailyTrip"
  private let cal = Calendar.current
  var body: some View {
    let photos = lib.assets.filter { Trip.includes($0.creationDate, on: date) }
    let done = Set(lib.marks.map(\.id))
    let years = Dictionary(grouping: photos) { cal.component(.year, from: $0.creationDate!) }
    let count = photos.filter { done.contains($0.localIdentifier) }.count
    List {
      Section {
        DatePicker("Kalendertag", selection: $date, in: ...Date(), displayedComponents: .date)
        Button("Heute") { date = Date() }
        Text(date, format: .dateTime.day().month(.wide)).font(.title.bold())
        ProgressView(value: Double(count), total: Double(max(1, photos.count))).tint(.indigo)
        Text("\(count) von \(photos.count) aus früheren Jahren sortiert").foregroundStyle(
          .secondary)
        ForEach(years.keys.sorted(by: >), id: \.self) { year in
          LabeledContent(String(year), value: "\(years[year]?.count ?? 0) Aufnahmen")
        }
        Button("Zeitreise starten", systemImage: "play.fill") {
          lib.filter = .all
          lib.month = "Alle Monate"
          lib.trip = date
          open = true
        }.disabled(count == photos.count)
      }
      Section("Abgeschlossene Runden · " + String(cal.component(.year, from: date))) {
        let year = days.filter { cal.isDate($0, equalTo: date, toGranularity: .year) }
        Text("\(year.count) Tage in diesem Jahr").font(.headline)
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7)) {
          let start = cal.dateInterval(of: .month, for: date)!.start
          ForEach(0..<(cal.component(.weekday, from: start) - cal.firstWeekday + 7) % 7, id: \.self)
          { _ in
            Color.clear.frame(height: 1)
          }
          ForEach(1...cal.range(of: .day, in: .month, for: date)!.count, id: \.self) { n in
            let d = cal.date(byAdding: .day, value: n - 1, to: start)!
            let complete = year.contains { cal.isDate($0, inSameDayAs: d) }
            Button {
              date = d
            } label: {
              Text("\(n)").frame(width: 34, height: 34)
                .background(complete ? Color.mint.opacity(0.35) : Color.clear, in: Circle())
                .overlay { if cal.isDate(d, inSameDayAs: date) { Circle().stroke(.indigo) } }
            }.buttonStyle(.plain).disabled(d > Date()).accessibilityValue(
              complete ? "Abgeschlossen" : "")
          }
        }
        Text("Grün markiert die Tage, deren Stapel du abgeschlossen hast.").font(.caption)
      }
      Section {
        Toggle(
          "Täglich um 09:00 erinnern",
          isOn: Binding(
            get: { reminder },
            set: { value in
              Task { await schedule(value) }
            }))
        if denied {
          Button("Mitteilungen in Einstellungen erlauben") {
            UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!)
          }
        }
        if let failure { Text(failure) }
      }
    }.navigationTitle("Zeitreise")
      .fullScreenCover(
        isPresented: $open,
        onDismiss: {
          lib.trip = nil
          refresh()
        }
      ) { Home() }
      .task {
        refresh()
        denied = await center.notificationSettings().authorizationStatus == .denied
        reminder =
          await center.pendingNotificationRequests().contains { $0.identifier == key }
          && !denied
      }
  }
  func refresh() { days = UserDefaults.standard.array(forKey: "trips") as? [Date] ?? [] }
  func schedule(_ value: Bool) async {
    failure = nil
    if !value {
      center.removePendingNotificationRequests(withIdentifiers: [key])
      reminder = false
      return
    }
    do {
      guard try await center.requestAuthorization(options: [.alert, .sound]) else {
        denied = true
        return
      }
      denied = false
      let content = UNMutableNotificationContent()
      content.title = "Deine Zeitreise"
      content.body = "Welche Erinnerungen von diesem Tag möchtest du behalten?"
      let trigger = UNCalendarNotificationTrigger(
        dateMatching: DateComponents(hour: 9, minute: 0), repeats: true)
      try await center.add(
        UNNotificationRequest(identifier: key, content: content, trigger: trigger))
      reminder = true
    } catch { failure = error.localizedDescription }
  }
}
