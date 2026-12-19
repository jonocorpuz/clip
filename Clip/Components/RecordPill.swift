//
//  RecordPill.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import SwiftUI

/// Floating capsule pinned to the bottom of Home
///
/// The whole pill is one tap target. Idle it reads "Start session"; while recording it shows a
/// red dot, "Recording" and the live timer.
struct RecordPill: View {
    let isRecording: Bool
    let elapsed: Double
    let action: () -> Void

    private struct Const {
        static let height: CGFloat = 68
        static let dotSize: CGFloat = 12
        static let padding: CGFloat = 24
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                content
            }
            .padding(.horizontal, Const.padding)
            .frame(maxWidth: .infinity)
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

            Text("Recording")
                .font(.system(.title3, design: .rounded, weight: .bold))
                .foregroundStyle(.white)

            Spacer(minLength: 0)

            Text(elapsed.clockLabel)
                .font(.system(.title3, design: .monospaced, weight: .bold))
                .foregroundStyle(.white)
                .contentTransition(.numericText())
        }

        else {
            Text("Start session")
                .font(.system(.title3, design: .rounded, weight: .bold))
                .foregroundStyle(.white)
        }
    }
}

#Preview {
    VStack(spacing: 20) {
        RecordPill(isRecording: false, elapsed: 0, action: {})
        RecordPill(isRecording: true, elapsed: 1123, action: {})
    }
    .padding()
    .background(Color.clipBackground)
}
