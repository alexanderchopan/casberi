import SwiftUI
import AVFoundation

/// **THE FIRST SCREEN PLAYS THE FILM (owner, 2026-12-22, of the story drawn
/// in SwiftUI: "that onboarding is terrible", "i wanted it to be like the
/// social reel", then "it is ok if we use the same video and it remains in
/// english in the app").** Twelve seconds, no sound track and no end card, in
/// three beats, one for each part of its one line: "Casberi Wallet links
/// accounts, shows balances and moves money privately." The moves play under
/// the third part with no headline of their own, because buying, sending and
/// swapping are what moving money is. Home is the app's own, recorded: a
/// payment lands, Linked opens, then Public, Private and Privacy Pools, and
/// one hold fills its receipt with Privacy Pools' colour. The five moves stay
/// where they land, so the cover lifts from a picture, not from black. It is
/// silent to the hand too: every feel answers an act, and nobody is touching
/// a film (`mockups/reel-styles/social/build-v91-app.py`, `?app&intro`). It trades
/// translated words for the film's staging; the cover's spoken label still says the slogan in the reader's language, and Reduce
/// Motion keeps the still bubbles.
struct IntroFilm: UIViewRepresentable {
    static let url = Bundle.main.url(forResource: "intro-film", withExtension: "mp4")

    let url: URL

    /// How long the film runs, to lift the cover when it ends.
    static func seconds(_ url: URL) async -> Double {
        let length = try? await AVURLAsset(url: url).load(.duration)
        let seconds = length.map(CMTimeGetSeconds) ?? 0
        return seconds.isFinite && seconds > 0 ? seconds : 30
    }

    func makeUIView(context: Context) -> FilmView {
        let view = FilmView()
        view.play(url)
        return view
    }

    func updateUIView(_ view: FilmView, context: Context) {}

    static func dismantleUIView(_ view: FilmView, coordinator: ()) { view.stop() }

    final class FilmView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        private var player: AVPlayer?

        func play(_ url: URL) {
            let player = AVPlayer(url: url)
            // No track to hear, and nothing of yours playing is interrupted.
            player.isMuted = true
            player.allowsExternalPlayback = false
            if let layer = layer as? AVPlayerLayer {
                layer.player = player
                layer.videoGravity = .resizeAspect
            }
            self.player = player
            player.play()
        }

        func stop() {
            player?.pause()
            player = nil
        }
    }
}
