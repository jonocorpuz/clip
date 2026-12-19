//
//  RecordPill.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import SwiftUI

/// Floating capsule pinned to the bottom of Home
///
/// Idle it reads "Start session". While recording it shows a red dot, the live timer, the swing
/// count and an animated level-meter decoration.
struct RecordPill: View {
    let isRecording: Bool
    let elapsed: Double
    let swingCount: Int
    let action: () -> Void

    private struct Const {
        static let height: CGFloat = 68
        static let buttonSize: CGFloat = 52
        static let buttonRadius: CGFloat = 18
        static let dotSize: CGFloat = 12
        static let padding: CGFloat = 8
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                content
                Spacer(minLength: 0)
                trailingButton
            }
            .padding(.leading, 20)
            .padding(.trailing, Const.padding)
            .frame(height: Const.height)
            .background(Color.clipCoral, in: Capsule())
            .shadow(color: Color.clipCoral.opacity(0.4), radius: 16, y: 8)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isRecording ? "Open recording" : "Start session")
    }

    // MARK: - Subviews

    @ViewBuilder
    private var content: some View {
        if isRecording {
            Circle()
                .fill(.red)
                .frame(width: Const.dotSize, height: Const.dotSize)
                .overlay(Circle().stroke(.white.opacity(0.8), lineWidth: 2))

            VStack(alignment: .leading, spacing: 2) {
                Text(elapsed.clockLabel)
                    .font(.system(.title3, design: .monospaced, weight: .bold))
                    .contentTransition(.numericText())
                Text("\(swingCount) \(swingCount == 1 ? "swing" : "swings")")
                    .font(.system(.caption, design: .rounded, weight: .medium))
                    .opacity(0.85)
            }
            .foregroundStyle(.white)

            LevelMeter()
        }

        else {
            Text("Start session")
                .font(.system(.title3, design: .rounded, weight: .bold))
                .foregroundStyle(.white)
        }
    }

    private var trailingButton: some View {
        Image(systemName: isRecording ? "arrow.up.left.and.arrow.down.right" : "record.circle")
            .font(.system(size: 20, weight: .bold))
            .foregroundStyle(Color.clipCoral)
            .frame(width: Const.buttonSize, height: Const.buttonSize)
            .background(Color.clipInk, in: RoundedRectangle(cornerRadius: Const.buttonRadius, style: .continuous))
    }
}

/// Decorative bars that bounce like an audio level meter
private struct LevelMeter: View {
    private struct Const {
        static let barCount = 9
        static let barWidth: CGFloat = 3
        static let maxHeight: CGFloat = 26
        static let minHeight: CGFloat = 5
        static let interval: TimeInterval = 0.12
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: Const.interval)) { context in
            let time = context.date.timeIntervalSinceReferenceDate

            HStack(spacing: 3) {
                ForEach(0..<Const.barCount, id: \.self) { index in
                    Capsule()
                        .fill(.white.opacity(0.9))
                        .frame(width: Const.barWidth, height: height(at: index, time: time))
                }
            }
            .animation(.easeInOut(duration: Const.interval), value: time)
        }
        .frame(height: Const.maxHeight)
    }

    /// Smoothly varying height per bar, offset so neighbours move out of phase
    private func height(at index: Int, time: TimeInterval) -> CGFloat {
        let wave = abs(sin(time * 4 + Double(index) * 0.9))
        return Const.minHeight + CGFloat(wave) * (Const.maxHeight - Const.minHeight)
    }
}

#Preview {
    VStack(spacing: 20) {
        RecordPill(isRecording: false, elapsed: 0, swingCount: 0, action: {})
        RecordPill(isRecording: true, elapsed: 1123, swingCount: 7, action: {})
    }
    .padding()
    .background(Color.clipMist)
}
