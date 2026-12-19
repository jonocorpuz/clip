//
//  SwingDetailView.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import AVKit
import SwiftUI

/// Looping playback of one swing with its P1 to P10 strip
struct SwingDetailView: View {
    let store: SessionStore
    let session: Session
    let swing: Swing

    @State private var player: AVQueuePlayer?
    @State private var looper: AVPlayerLooper?

    private struct Const {
        static let radius: CGFloat = 24
        static let timescale: CMTimeScale = 600

        /// Clips are recorded upright at 1080x1920
        static let portraitAspect: CGFloat = 9.0 / 16.0
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                if let player {
                    VideoPlayer(player: player)
                        .aspectRatio(Const.portraitAspect, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: Const.radius, style: .continuous))
                        .padding(.horizontal)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Positions")
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(Color.clipInk)
                        .padding(.horizontal)

                    PositionStrip(positions: swing.positions, onSelect: seek)
                }
            }
            .padding(.vertical)
        }
        .background(Color.clipMist)
        .navigationTitle(swing.recordedAt.timeLabel)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: startPlayback)
        .onDisappear { player?.pause() }
    }

    // MARK: - Playback

    private func startPlayback() {
        guard player == nil else {
            player?.play()
            return
        }

        let item = AVPlayerItem(url: store.clipURL(for: swing, in: session))
        let queue = AVQueuePlayer()
        looper = AVPlayerLooper(player: queue, templateItem: item)
        player = queue
        queue.play()
    }

    /// Jumps to a checkpoint and pauses so the frame can be studied
    private func seek(to time: Double) {
        player?.pause()
        player?.seek(to: CMTime(seconds: time, preferredTimescale: Const.timescale),
                     toleranceBefore: .zero,
                     toleranceAfter: .zero)
    }
}

#Preview {
    let session = MockLibrary.sampleSessions[1]

    NavigationStack {
        SwingDetailView(store: .preview, session: session, swing: session.swings[0])
    }
}
