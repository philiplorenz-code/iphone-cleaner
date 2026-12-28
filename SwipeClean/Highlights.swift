import AVKit
import Photos
import SwiftUI

struct Highlights: View {
  let asset: PHAsset
  @State private var frames = [(Double, UIImage)]()
  @State private var player: AVPlayer?
  @State private var loading = true
  @State private var online = false
  @State private var selected: Double?
  var body: some View {
    VStack {
      if let player { VideoPlayer(player: player).frame(maxHeight: 320) }
      if loading { ProgressView("Vorschauen erstellen …") }
      if !loading && frames.isEmpty {
        ContentUnavailableView {
          Label("Keine Vorschau", systemImage: "film")
        } description: {
          Text(
            online
              ? "Video konnte nicht gelesen werden." : "Eventuell liegt das Video nur in iCloud.")
        } actions: {
          if !online { Button("Aus iCloud laden") { online = true } }
        }
      }
      ScrollView {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 102))], spacing: 12) {
          ForEach(frames, id: \.0) { time, image in
            Button {
              selected = time
              player?.seek(
                to: CMTime(seconds: time, preferredTimescale: 600), toleranceBefore: .zero,
                toleranceAfter: .zero)
              player?.play()
            } label: {
              VStack {
                Image(uiImage: image).resizable().scaledToFit().frame(maxWidth: .infinity).frame(
                  height: 100
                )
                .background(.black, in: RoundedRectangle(cornerRadius: 10))
                .overlay {
                  if selected == time {
                    RoundedRectangle(cornerRadius: 10).stroke(.mint, lineWidth: 3)
                  }
                }
                Text(String(format: "%02d:%02d", Int(time) / 60, Int(time) % 60)).font(
                  .caption.monospacedDigit())
              }
            }
          }
        }.padding()
      }
    }.navigationTitle("Video-Highlights").navigationBarTitleDisplayMode(.inline)
      .onDisappear { player?.pause() }
      .task(id: online) {
        loading = true
        defer { loading = false }
        let source: AVAsset? = await withCheckedContinuation { cont in
          let options = PHVideoRequestOptions()
          options.isNetworkAccessAllowed = online
          PHImageManager.default().requestAVAsset(forVideo: asset, options: options) {
            video, _, _ in cont.resume(returning: video)
          }
        }
        guard let source, !Task.isCancelled else { return }
        player = AVPlayer(playerItem: AVPlayerItem(asset: source))
        let generator = AVAssetImageGenerator(asset: source)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 420, height: 420)
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.1, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = generator.requestedTimeToleranceBefore
        for t in CleanupRules.times(duration: asset.duration) {
          guard !Task.isCancelled else { return }
          if let result = try? await generator.image(
            at: CMTime(seconds: t, preferredTimescale: 600))
          {
            frames.append((t, UIImage(cgImage: result.image)))
          }
        }
      }
  }
}
