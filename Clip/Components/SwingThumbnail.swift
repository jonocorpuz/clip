//
//  SwingThumbnail.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import AVFoundation
import SwiftUI

/// Grid cell showing a still from a swing clip, when it was recorded and its frame rate
///
/// The still is generated lazily at about 40% of the clip, which usually lands mid-swing.
struct SwingThumbnail: View {
    let swing: Swing
    let clipURL: URL

    @State private var image: UIImage?

    private struct Const {
        static let radius: CGFloat = 22
        static let stillFraction = 0.4
        static let maxSize = CGSize(width: 600, height: 600)
        static let chipPadding = CGSize(width: 8, height: 4)
        static let chipOpacity = 0.6
        static let chipInset: CGFloat = 8
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            still
                .aspectRatio(3.0 / 4.0, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .clipped()
                .overlay(alignment: .topLeading) { clubChip }

            HStack {
                Text(swing.recordedAt.timeLabel)
                    .font(.system(.footnote, design: .monospaced, weight: .bold))
                    .foregroundStyle(Color.clipInk)
                Spacer()
                Text(swing.frameRate.label)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(Color.clipSubtle)
            }
            .padding(12)
        }
        .background(Color.clipCard, in: RoundedRectangle(cornerRadius: Const.radius, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: Const.radius, style: .continuous))
        .task(id: clipURL) {
            await loadStill()
        }
    }

    // MARK: - Subviews

    @ViewBuilder
    private var still: some View {
        if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        }

        else {
            ZStack {
                Color.clipMist
                Image(systemName: "figure.golf")
                    .font(.largeTitle)
                    .foregroundStyle(Color.clipSubtle)
            }
        }
    }

    /// Short club label on a dark translucent capsule, shown only when a club was chosen
    @ViewBuilder
    private var clubChip: some View {
        if let club = swing.club {
            Text(club.shortLabel)
                .font(.system(.caption, design: .rounded, weight: .bold))
                .foregroundStyle(Color.white)
                .padding(.horizontal, Const.chipPadding.width)
                .padding(.vertical, Const.chipPadding.height)
                .background(Color.clipInk.opacity(Const.chipOpacity), in: Capsule())
                .padding(Const.chipInset)
        }
    }

    // MARK: - Loading

    private func loadStill() async {
        let asset = AVURLAsset(url: clipURL)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = Const.maxSize

        let time = CMTime(seconds: swing.duration * Const.stillFraction, preferredTimescale: 600)

        do {
            let result = try await generator.image(at: time)
            image = UIImage(cgImage: result.image)
        }

        catch {
            image = nil
        }
    }
}

#Preview {
    let swing = MockLibrary.sampleSessions[0].swings[0]

    SwingThumbnail(swing: swing, clipURL: URL(fileURLWithPath: "/dev/null"))
        .frame(width: 180)
        .padding()
        .background(Color.clipMist)
}
