import AVFoundation
import SwiftUI
import UIKit

/// Only the active page owns a player. Adjacent pages keep a bundled poster.
struct HomeStorySurface: UIViewRepresentable {
    let resource: String
    let active: Bool
    let playing: Bool
    let muted: Bool
    let fullScreen: Bool
    let reduceMotion: Bool
    let didFinish: () -> Void

    func makeUIView(context: Context) -> Surface { Surface(frame: .zero) }
    func updateUIView(_ view: Surface, context: Context) { view.render(self) }
    static func dismantleUIView(_ view: Surface, coordinator: ()) { view.releaseVideo() }

    final class Surface: UIView {
        private final class Cinema: UIView {
            override class var layerClass: AnyClass { AVPlayerLayer.self }
            var video: AVPlayerLayer { layer as! AVPlayerLayer }
        }

        private let poster = UIImageView()
        private let cinema = Cinema()
        private var resource: String?
        private var readyObservation: NSKeyValueObservation?
        private var endObserver: NSObjectProtocol?
        private var didFinish: (() -> Void)?
        private var animates = true
        private var wantsPlayback = false

        override init(frame: CGRect) {
            super.init(frame: frame)
            clipsToBounds = true
            isUserInteractionEnabled = false
            backgroundColor = .black
            addSubview(cinema)
            addSubview(poster)
        }

        required init?(coder: NSCoder) { nil }

        override func layoutSubviews() {
            super.layoutSubviews()
            poster.frame = bounds
            cinema.frame = bounds
        }

        private func url(_ name: String, _ ext: String) -> URL? {
            Bundle.main.url(forResource: name, withExtension: ext)
                ?? Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Animations")
        }

        func render(_ page: HomeStorySurface) {
            if resource != page.resource {
                releaseVideo()
                resource = page.resource
                poster.image = url(page.resource + "-poster", "jpg").flatMap { UIImage(contentsOfFile: $0.path) }
            }
            poster.contentMode = page.fullScreen ? .scaleAspectFit : .scaleAspectFill
            cinema.video.videoGravity = page.fullScreen ? .resizeAspect : .resizeAspectFill
            guard page.active else {
                releaseVideo()
                return
            }
            animates = !page.reduceMotion
            didFinish = page.didFinish
            if cinema.video.player == nil, page.playing, let url = url(page.resource, "mp4") {
                prepare(url: url, muted: page.muted)
            }
            guard let player = cinema.video.player else { return }
            player.isMuted = page.muted
            if wantsPlayback != page.playing {
                wantsPlayback = page.playing
                if wantsPlayback { player.play() } else { player.pause() }
            }
        }

        private func prepare(url: URL, muted: Bool) {
            let item = AVPlayerItem(url: url)
            let player = AVPlayer(playerItem: item)
            player.isMuted = muted
            player.actionAtItemEnd = .pause
            player.preventsDisplaySleepDuringVideoPlayback = false
            cinema.video.player = player
            readyObservation = cinema.video.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self, weak player] _, change in
                guard change.newValue == true else { return }
                DispatchQueue.main.async {
                    guard let self, let player, self.cinema.video.player === player else { return }
                    UIView.animate(withDuration: self.animates ? 0.18 : 0) {
                        self.poster.alpha = 0
                    }
                }
            }
            endObserver = NotificationCenter.default.addObserver(
                forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main
            ) { [weak self, weak player] _ in
                DispatchQueue.main.async {
                    guard let self, let player, self.cinema.video.player === player else { return }
                    if self.wantsPlayback { self.didFinish?() } else { player.seek(to: .zero) }
                }
            }
        }

        func releaseVideo() {
            if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
            endObserver = nil
            readyObservation?.invalidate()
            readyObservation = nil
            didFinish = nil
            wantsPlayback = false
            guard let player = cinema.video.player else { return }
            player.pause()
            poster.layer.removeAllAnimations()
            poster.alpha = 1
            cinema.video.player = nil
            player.replaceCurrentItem(with: nil)
        }
    }
}
