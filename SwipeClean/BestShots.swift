import Photos
import SwiftUI

struct BestShots: View {
  @EnvironmentObject var lib: Library
  @State private var review = false
  var body: some View {
    let used = Set(lib.marks.map(\.id))
    let batches = lib.groups.map {
      $0.filter { !used.contains($0) && lib.byID[$0]?.isFavorite == false }
    }.filter { $0.count > 1 }
    List {
      Section {
        Button(lib.analysis ?? "Lokale Fotos vergleichen", systemImage: "sparkles") {
          Task { await lib.scan() }
        }.disabled(lib.analysis != nil)
        Button("Auswahl prüfen (\(lib.ordinary.count))") { review = true }
      } footer: {
        Text(
          "Ähnliche Vorschauen innerhalb von 90 Sekunden. Die Empfehlung berücksichtigt Schärfe und Auflösung. Favoriten bleiben geschützt. Reine iCloud-Aufnahmen können fehlen."
        )
      }
      if lib.scanned && batches.isEmpty {
        Text("Keine weiteren Gruppen unter den unsortierten Fotos gefunden.")
      }
      ForEach(batches, id: \.self) { batch in
        NavigationLink {
          CompareShots(items: batch.compactMap { lib.byID[$0] })
        } label: {
          HStack {
            ForEach(batch.prefix(3), id: \.self) { id in
              if let item = lib.byID[id] { Thumb(asset: item) }
            }
            Spacer()
            Text("\(batch.count)").font(.headline)
          }
        }
      }
    }.navigationTitle("Best Shot").sheet(isPresented: $review) { Review() }
  }
}
struct CompareShots: View {
  let items: [PHAsset]
  @EnvironmentObject var lib: Library
  @Environment(\.dismiss) var dismiss
  @State private var winner = 0
  @State private var zoom = 1.0
  @State private var focus = UnitPoint.center
  @State private var confirm = false
  @State private var ready = Set<String>()
  var body: some View {
    let losers = items.indices.filter { $0 != winner && !items[$0].isFavorite }
    VStack {
      ScrollView {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
          ForEach(items.indices, id: \.self) { i in
            VStack {
              ShotPreview(asset: items[i], zoom: zoom, focus: $focus, ready: $ready)
              Button {
                winner = i
              } label: {
                Label(
                  i == winner ? "Gewinner" : "Wählen",
                  systemImage: i == winner ? "checkmark.circle.fill" : "circle")
              }.buttonStyle(.bordered)
              if i == 0 { Label("Empfehlung", systemImage: "sparkles").font(.caption) }
              if items[i].isFavorite {
                Label("Geschützt", systemImage: "heart.fill").font(.caption).foregroundStyle(.pink)
              }
            }
          }
        }
      }
      Text("Tippe auf ein Bild, um den Zoompunkt für alle zu setzen.").font(.caption)
        .foregroundStyle(.secondary)
      Slider(value: $zoom, in: 1...4, step: 0.25).accessibilityLabel("Gemeinsamer Zoom")
      Button("Auswahl übernehmen") { confirm = true }.buttonStyle(.borderedProminent).disabled(
        ready.count != items.count)
      if ready.count < items.count {
        Text("Bitte alle Bilder ansehen (\(ready.count)/\(items.count)).").font(.caption)
      }
    }.padding().navigationTitle("Vergleichen").navigationBarTitleDisplayMode(.inline)
      .confirmationDialog(
        "\(items.count-losers.count) behalten, \(losers.count) zum Löschen vormerken?",
        isPresented: $confirm, titleVisibility: .visible
      ) {
        Button("Übernehmen") {
          guard !lib.busy,
            items.allSatisfy({ item in
              lib.byID[item.localIdentifier]?.modificationDate == item.modificationDate
                && !lib.marks.contains { $0.id == item.localIdentifier }
            })
          else {
            dismiss()
            return
          }
          lib.marks += items.indices.map { i in
            Mark(
              id: items[i].localIdentifier, choice: losers.contains(i) ? .trash : .keep,
              edited: items[i].modificationDate)
          }
          lib.rebuild()
          dismiss()
        }
      }
  }
}
private struct ShotPreview: View {
  let asset: PHAsset
  let zoom: Double
  @Binding var focus: UnitPoint
  @Binding var ready: Set<String>
  @State private var image: UIImage?
  @State private var failed = false
  @State private var retry = 0
  var body: some View {
    GeometryReader { geo in
      ZStack {
        Color.black
        if let image {
          Image(uiImage: image).resizable().scaledToFit().scaleEffect(zoom, anchor: focus)
        } else if failed {
          Button("Erneut laden") { retry += 1 }.tint(.white)
        } else {
          ProgressView().tint(.white)
        }
      }.frame(width: geo.size.width, height: geo.size.height).clipped()
        .onTapGesture { p in focus = UnitPoint(x: p.x / geo.size.width, y: p.y / geo.size.height) }
    }.aspectRatio(0.85, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 14))
      .task(id: retry) {
        failed = false
        image = await preview(asset, width: 1400)
        if image != nil { ready.insert(asset.localIdentifier) } else { failed = true }
      }
  }
}
