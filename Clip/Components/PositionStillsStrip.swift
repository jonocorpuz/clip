//
//  PositionStillsStrip.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import AVFoundation
import SwiftUI

/// Horizontal scroll of P1 to P10 stills taken from a swing clip
///
/// Each tile shows the frame at that position's time. Positions with no detected time are dimmed and
/// show "--". Tapping a tile with a time calls `onSelect`, and the selected tile scrolls into view.
struct PositionStillsStrip: View {
    let clipURL: URL
    let positions: [SwingPosition: Double]
    let selected: SwingPosition?
    let onSelect: (SwingPosition, Double) -> Void

    @State private var stills: [SwingPosition: CGImage] = [:]

    private struct Const {
        static let tileSize = CGSize(width: 64, height: 114)
        static let radius: CGFloat = 12
        static let spacing: CGFloat = 10
        static let borderWidth: CGFloat = 3
        static let stillScale: CGFloat = 3
        static let placeholderOpacity = 0.5
        static let gradientHeight: CGFloat = 40
        static let gradientOpacity = 0.7
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: Const.spacing) {
                    ForEach(SwingPosition.allCases) { position in
                        tile(for: position)
                            .id(position)
                    }
                }
                .padding(.horizontal)
            }
            .onChange(of: selected) { _, position in
                guard let position else { return }

                withAnimation {
                    proxy.scrollTo(position, anchor: .center)
                }
            }
        }
        .task(id: clipURL) {
            await loadStills()
        }
    }

    // MARK: - Subviews

    private func tile(for position: SwingPosition) -> some View {
        let time = positions[position]
        let isSelected = selected == position

        return Button {
            if let time {
                onSelect(position, time)
            }
        } label: {
            VStack(spacing: 6) {
                image(for: position, hasTime: time != nil)
                    .frame(width: Const.tileSize.width, height: Const.tileSize.height)
                    .overlay(alignment: .bottom) { label(for: position, hasTime: time != nil) }
                    .clipShape(RoundedRectangle(cornerRadius: Const.radius, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: Const.radius, style: .continuous)
                            .strokeBorder(Color.clipCoral, lineWidth: isSelected ? Const.borderWidth : 0)
                    }

                Text(position.title)
                    .font(.system(.caption2, design: .rounded, weight: .medium))
                    .foregroundStyle(Color.clipSubtle)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .frame(width: Const.tileSize.width)
            }
            .opacity(time == nil ? Const.placeholderOpacity : 1)
        }
        .buttonStyle(.plain)
        .disabled(time == nil)
    }

    @ViewBuilder
    private func image(for position: SwingPosition, hasTime: Bool) -> some View {
        if let still = stills[position] {
            Image(decorative: still, scale: 1)
                .resizable()
                .scaledToFill()
        }

        else {
            Color.clipCard
                .overlay {
                    if hasTime {
                        ShimmerView()
                    }
                }
        }
    }

    /// "P4" on a dark gradient, or "P4" over "--" for positions with no time
    private func label(for position: SwingPosition, hasTime: Bool) -> some View {
        VStack(spacing: 0) {
            Text(position.label)
                .font(.system(.footnote, design: .rounded, weight: .bold))

            if !hasTime {
                Text("--")
                    .font(.system(.caption2, design: .monospaced))
            }
        }
        .foregroundStyle(hasTime ? Color.white : Color.clipSubtle)
        .frame(maxWidth: .infinity)
        .padding(.bottom, 6)
        .frame(height: Const.gradientHeight, alignment: .bottom)
        .background {
            if hasTime {
                LinearGradient(colors: [.clear, Color.clipInk.opacity(Const.gradientOpacity)],
                               startPoint: .top,
                               endPoint: .bottom)
            }
        }
    }

    // MARK: - Loading

    private func loadStills() async {
        stills = [:]

        let generator = StillGenerator(url: clipURL,
                                       maximumSize: CGSize(width: Const.tileSize.width * Const.stillScale,
                                                           height: Const.tileSize.height * Const.stillScale))

        for position in SwingPosition.allCases {
            guard let time = positions[position] else { continue }
            guard let image = await generator.still(at: time) else { continue }
            if Task.isCancelled { return }

            stills[position] = image
        }
    }
}

// MARK: - Still Generator

/// Wraps one `AVAssetImageGenerator` so every tile in the strip shares the same decoder
private struct StillGenerator {
    private let generator: AVAssetImageGenerator

    private struct Const {
        static let timescale: CMTimeScale = 600
    }

    init(url: URL, maximumSize: CGSize) {
        generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true

        // Exact frames matter here: the still must match what the player shows when it seeks
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        generator.maximumSize = maximumSize
    }

    /// The frame at `seconds`, or `nil` if it can't be decoded
    func still(at seconds: Double) async -> CGImage? {
        let time = CMTime(seconds: seconds, preferredTimescale: Const.timescale)
        return try? await generator.image(at: time).image
    }
}

// MARK: - Shimmer

/// A soft highlight sweeping across a placeholder while its content loads
private struct ShimmerView: View {
    @State private var phase: CGFloat = -1

    private struct Const {
        static let duration = 1.2
        static let highlightOpacity = 0.6
    }

    var body: some View {
        GeometryReader { proxy in
            LinearGradient(colors: [.clear, Color.white.opacity(Const.highlightOpacity), .clear],
                           startPoint: .leading,
                           endPoint: .trailing)
                .frame(width: proxy.size.width)
                .offset(x: phase * proxy.size.width)
        }
        .clipped()
        .onAppear {
            withAnimation(.linear(duration: Const.duration).repeatForever(autoreverses: false)) {
                phase = 1
            }
        }
    }
}

#Preview {
    PositionStillsStrip(
        clipURL: URL(fileURLWithPath: "/dev/null"),
        positions: [.p1: 0.2, .p2: 0.6, .p4: 1.1, .p7: 1.7, .p10: 2.4],
        selected: .p4,
        onSelect: { _, _ in }
    )
    .padding(.vertical)
    .background(Color.clipMist)
}
