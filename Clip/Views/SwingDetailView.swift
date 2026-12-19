//
//  SwingDetailView.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import AVKit
import Combine
import SwiftUI

/// Looping playback of one swing with its P1 to P10 strip
struct SwingDetailView: View {
    let store: SessionStore
    let session: Session
    let swing: Swing

    @State private var player: AVQueuePlayer?
    @State private var looper: AVPlayerLooper?

    /// The position whose still was last tapped; cleared when playback resumes
    @State private var selected: SwingPosition?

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
                    infoRow

                    Text("Positions")
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(Color.clipInk)
                        .padding(.horizontal)

                    PositionStillsStrip(clipURL: store.clipURL(for: swing, in: session),
                                        positions: swing.positions,
                                        selected: selected,
                                        onSelect: select)
                }
            }
            .padding(.vertical)
        }
        .background(Color.clipMist)
        .navigationTitle(swing.recordedAt.timeLabel)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: startPlayback)
        .onDisappear { player?.pause() }
        .task(id: player.map(ObjectIdentifier.init)) {
            await clearSelectionWhenPlaying()
        }
    }

    // MARK: - Subviews

    /// Club used and time recorded, in muted text
    private var infoRow: some View {
        HStack {
            Text(swing.club?.name ?? "No club")
            Spacer()
            Text(swing.recordedAt.timeLabel)
        }
        .font(.system(.subheadline, design: .rounded, weight: .medium))
        .foregroundStyle(Color.clipSubtle)
        .padding(.horizontal)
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

    /// Watches the player and drops the selection as soon as playback resumes
    private func clearSelectionWhenPlaying() async {
        guard let player else { return }

        for await status in player.publisher(for: \.timeControlStatus).values where status == .playing {
            selected = nil
        }
    }

    /// Jumps to a checkpoint, marks it selected and pauses so the frame can be studied
    private func select(_ position: SwingPosition, at time: Double) {
        selected = position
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
