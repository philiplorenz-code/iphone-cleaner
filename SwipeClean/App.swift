import AVKit
import PhotosUI
import SwiftUI

@main struct SwipeCleanApp: App {
  @Environment(\.scenePhase) private var lifecycle
  @StateObject private var backup = BackupManager()
  @StateObject private var link = Bridge()
  @StateObject private var drive = OneDrive()
  @StateObject private var library = Library()
  var body: some Scene {
    WindowGroup {
      SwipeTabs().environmentObject(link).environmentObject(library).environmentObject(drive)
        .environmentObject(backup)
        .task {
          library.load()
          backup.schedule(library: library, drive: drive, foreground: true)
        }
        .onReceive(
          NotificationCenter.default.publisher(
            for: UserDefaults.didChangeNotification, object: UserDefaults.standard
          ).receive(on: DispatchQueue.main)
        ) { _ in
          backup.schedule(library: library, drive: drive)
        }
        .onReceive(
          NotificationCenter.default.publisher(for: .backupChanged).receive(on: DispatchQueue.main)
        ) { _ in backup.schedule(library: library, drive: drive) }
        .onChange(of: link.mail) { _, rows in MailHistory.observed(rows) }
        .onChange(of: lifecycle) { _, state in
          if state == .active {
            library.load()
            backup.schedule(library: library, drive: drive, foreground: true)
          } else {
            library.cache?.flush()
          }
          if state == .background { backup.leaving(library, drive: drive) }
        }
        .environment(
          \.locale, Locale(identifier: "de_DE"))
    }
  }
}

struct Home: View {
  @EnvironmentObject var lib: Library
  @Environment(\.dismiss) var dismiss
  @State private var review = false
  @State private var history = [String]()
  var body: some View {
    NavigationStack {
      Group {
        if lib.allowed {
          VStack(spacing: 16) {
            if let focus = lib.focus {
              Text(focus.title).font(.headline)
            } else if let date = lib.trip {
              Text(date, format: .dateTime.day().month(.wide)).font(.headline)
            } else {
              HStack {
                Menu {
                  Picker("Zeitraum", selection: $lib.month) {
                    ForEach(["Alle Monate"] + lib.months, id: \.self) { Text($0) }
                  }
                } label: {
                  Label(lib.month, systemImage: "calendar")
                }
                Spacer()
                Menu {
                  Picker("Medien", selection: $lib.filter) {
                    ForEach(Filter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                  }
                } label: {
                  Label(lib.filter.rawValue, systemImage: "line.3.horizontal.decrease")
                }
              }.font(.subheadline.weight(.medium)).buttonStyle(.bordered).buttonBorderShape(
                .capsule)
            }
            VStack(spacing: 6) {
              HStack {
                Text("\(lib.total-lib.deck.count) von \(lib.total) sortiert")
                Spacer()
                Text("\(lib.deck.count) übrig")
              }.font(.caption.weight(.medium)).foregroundStyle(.secondary)
              ProgressView(
                value: Double(lib.total - lib.deck.count), total: Double(max(1, lib.total))
              ).tint(.mint)
            }
            if let asset = lib.deck.last {
              Card(asset: asset).id(asset.localIdentifier)
            } else {
              Spacer()
              if lib.focus == nil && [.similar, .blurry].contains(lib.filter) && !lib.scanned {
                Button(lib.analysis ?? "Lokale Fotos analysieren") { Task { await lib.scan() } }
                  .disabled(lib.analysis != nil)
              } else {
                ContentUnavailableView(
                  "Stapel leer", systemImage: "checkmark.circle",
                  description: Text("Wähle einen anderen Zeitraum oder prüfe deine Auswahl."))
              }
              Spacer()
            }
            HStack {
              Button {
                if let id = history.popLast() { lib.undo(id) }
              } label: {
                Image(systemName: "arrow.uturn.backward").frame(width: 44, height: 44)
              }.disabled(history.isEmpty).accessibilityLabel("Zurück")
              Button {
                review = true
              } label: {
                Label(
                  "Auswahl prüfen (\(lib.focus == nil ? lib.ordinary.count : lib.inboxMarks.count))",
                  systemImage: "square.stack.3d.up"
                )
                .frame(maxWidth: .infinity).padding(.vertical, 6)
              }.buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
            }
          }.padding(.horizontal).padding(.bottom, 8)
        } else {
          ContentUnavailableView {
            Label("Deine Mediathek", systemImage: "photo.stack")
          } description: {
            Text(
              "Wische nach rechts zum Behalten, nach links zum Vormerken oder nach oben fürs Archiv. Du bestätigst jede Löschrunde."
            )
          } actions: {
            Button(lib.access == .notDetermined ? "Fotos auswählen" : "Einstellungen öffnen") {
              if lib.access == .notDetermined {
                Task {
                  _ = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
                  lib.load()
                }
              } else {
                UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!)
              }
            }.buttonStyle(.borderedProminent)
          }
        }
      }
      .navigationTitle("SwipeClean").navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .topBarLeading) {
          Button("Fertig") { dismiss() }
          NavigationLink {
            Gallery()
          } label: {
            Image(systemName: "cloud")
          }.accessibilityLabel("OneDrive-Fotos")
        }
        ToolbarItem(placement: .topBarTrailing) {
          Menu {
            Button(lib.analysis ?? "Ähnlichkeit & Schärfe prüfen", systemImage: "sparkles") {
              Task { await lib.scan() }
            }.disabled(!lib.allowed || lib.analysis != nil)
            if lib.access == .limited {
              Button("Fotozugriff ändern") {
                UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!)
              }
            }
            if lib.trip == nil && lib.focus == nil {
              Button("Behaltene erneut zeigen", systemImage: "arrow.counterclockwise") {
                lib.marks.removeAll { $0.choice == .keep }
                lib.rebuild()
              }
            }
          } label: {
            Image(systemName: "ellipsis.circle")
          }
        }
      }
    }
    .onChange(of: lib.marks.map(\.id)) { old, new in
      history.removeAll { !new.contains($0) }
      if new.count == old.count + 1, let id = new.last { history.append(id) }
    }
    .sheet(isPresented: $review) { Review(inboxOnly: lib.focus != nil) }
  }
}

struct Card: View {
  @EnvironmentObject var lib: Library
  let asset: PHAsset
  var standalone = false
  @Environment(\.dismiss) var dismiss
  @State private var category = ""
  @State private var offset = CGSize.zero
  @State private var image: UIImage?
  @State private var failed = false
  @State private var playing = false
  @State private var player: AVPlayer?
  @State private var live: PHLivePhoto?
  @State private var retry = 0
  var direction: Choice? {
    if -offset.height > max(65, abs(offset.width)) { return .archive }
    if abs(offset.width) > max(65, abs(offset.height)) { return offset.width > 0 ? .keep : .trash }
    return nil
  }
  var body: some View {
    VStack(spacing: 14) {
      GeometryReader { geo in
        ZStack {
          Color.black
          if playing, let player {
            VideoPlayer(player: player).onAppear { player.play() }
          } else if playing, let live {
            LiveView(photo: live)
          } else if let image {
            Image(uiImage: image).resizable().scaledToFit()
          } else if failed {
            Button("Erneut laden") { retry += 1 }.tint(.white)
          } else {
            ProgressView().tint(.white)
          }
          if let direction {
            Text(direction.title).font(.title2.bold()).padding().background(
              direction.color, in: Capsule()
            ).foregroundStyle(.white)
          }
        }
        .frame(width: geo.size.width, height: geo.size.height)
        .clipShape(RoundedRectangle(cornerRadius: 26))
        .overlay(alignment: .topTrailing) {
          if asset.mediaType == .video || asset.live {
            Button {
              play()
            } label: {
              Label(
                playing ? "Schließen" : asset.live ? "Live" : "Video",
                systemImage: playing ? "xmark" : "play.fill"
              )
              .font(.caption.bold()).padding(10).background(.ultraThinMaterial, in: Capsule())
            }.padding()
          }
        }
        .rotationEffect(.degrees(offset.width / 22)).offset(offset)
        .simultaneousGesture(
          DragGesture(minimumDistance: 18).onChanged { value in
            if image != nil && !playing { offset = value.translation }
          }.onEnded { _ in
            if let direction { choose(direction) }
            withAnimation(.spring) { offset = .zero }
          })
      }
      HStack {
        if asset.mediaType == .image {
          NavigationLink {
            Reader(item: asset)
          } label: {
            Label(category.isEmpty ? "Scanner" : category, systemImage: "text.viewfinder")
          }
        }
        if asset.mediaType == .video {
          NavigationLink {
            Highlights(asset: asset)
          } label: {
            Label("Highlights", systemImage: "film.stack")
          }
        }
        if asset.isFavorite { Image(systemName: "heart.fill").foregroundStyle(.pink) }
        if let date = asset.creationDate {
          Text(date, format: .dateTime.day().month(.wide).year().hour().minute())
        }
      }.font(.subheadline.weight(.medium))
      if asset.isFavorite { Label("Favorit geschützt", systemImage: "heart.fill").font(.caption) }
      if let hint = lib.hint(asset) {
        Label(hint, systemImage: "lightbulb").font(.caption).foregroundStyle(.secondary)
      }
      HStack {
        action(.trash, "trash.fill")
        Spacer()
        action(.archive, "icloud.and.arrow.up.fill")
        Spacer()
        action(.keep, "checkmark")
      }.padding(.horizontal, 10).disabled(image == nil || asset.isFavorite)
    }
    .task(id: retry) {
      failed = false
      image = await preview(asset, width: 1800)
      failed = image == nil
      if !Task.isCancelled, asset.mediaSubtypes.contains(.photoScreenshot), let image,
        let hint = await lib.classify(asset, image: image)
      {
        category = hint.tag == "Text" ? "Text lesen" : hint.tag
      }
    }
    .onDisappear { player?.pause() }
    .alert(
      "Wiedergabe nicht verfügbar",
      isPresented: Binding(get: { lib.error != nil }, set: { _ in lib.error = nil })
    ) {
      Button("OK") {}
    } message: {
      Text(lib.error ?? "")
    }
  }
  func choose(_ choice: Choice) {
    guard !asset.isFavorite else { return }
    if standalone {
      lib.undo(asset.localIdentifier)
      lib.marks.append(
        lib.manualMark(asset, choice))
      lib.rebuild()
      dismiss()
    } else {
      lib.choose(choice, asset)
    }
  }
  func action(_ choice: Choice, _ symbol: String) -> some View {
    Button {
      choose(choice)
    } label: {
      VStack {
        Image(systemName: symbol).font(.title2.bold()).frame(width: 60, height: 60).background(
          choice.color.opacity(0.15), in: Circle())
        Text(choice == .archive ? "OneDrive" : choice.title).font(.caption.weight(.semibold))
      }.foregroundStyle(choice.color)
    }
  }
  func play() {
    if playing {
      player?.pause()
      playing = false
      return
    }
    if asset.live {
      let options = PHLivePhotoRequestOptions()
      options.isNetworkAccessAllowed = true
      PHImageManager.default().requestLivePhoto(
        for: asset, targetSize: CGSize(width: 1200, height: 1200), contentMode: .aspectFit,
        options: options
      ) { result, info in
        guard info?[PHImageResultIsDegradedKey] as? Bool != true else { return }
        DispatchQueue.main.async {
          live = result
          playing = result != nil
          if !playing { lib.error = "Live Photo konnte nicht geladen werden." }
        }
      }
    } else {
      let options = PHVideoRequestOptions()
      options.isNetworkAccessAllowed = true
      PHImageManager.default().requestPlayerItem(forVideo: asset, options: options) { item, _ in
        DispatchQueue.main.async {
          if let item {
            player = AVPlayer(playerItem: item)
            playing = true
          } else {
            lib.error = "Video konnte nicht geladen werden."
          }
        }
      }
    }
  }
}
struct LiveView: UIViewRepresentable {
  let photo: PHLivePhoto
  func makeUIView(context: Context) -> PHLivePhotoView {
    let v = PHLivePhotoView()
    v.contentMode = .scaleAspectFit
    v.livePhoto = photo
    v.startPlayback(with: .full)
    return v
  }
  func updateUIView(_ uiView: PHLivePhotoView, context: Context) {}
}
