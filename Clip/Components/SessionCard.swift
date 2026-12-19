//
//  SessionCard.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import SwiftUI

/// Large rounded card summarising one session on Home
struct SessionCard: View {
    let session: Session

    private struct Const {
        static let radius: CGFloat = 28
        static let padding: CGFloat = 22
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Range session")
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .foregroundStyle(Color.clipInk)
                    Text("\(session.startedAt.timeLabel) · \(session.settings.frameRate.label)")
                        .font(.system(.subheadline, design: .rounded))
                        .foregroundStyle(Color.clipSubtle)
                }

                Spacer()

                if session.isActive {
                    recordingBadge
                }
            }

            HStack {
                figure(symbol: "calendar", text: session.startedAt.dottedLabel)
                Spacer()
                figure(symbol: "clock", text: session.duration.clockLabel)
                Spacer()
                figure(symbol: "figure.golf", text: "\(session.swings.count)")
            }
        }
        .padding(Const.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.clipCard, in: RoundedRectangle(cornerRadius: Const.radius, style: .continuous))
    }

    // MARK: - Subviews

    private var recordingBadge: some View {
        HStack(spacing: 6) {
            Circle().fill(.red).frame(width: 8, height: 8)
            Text("Recording")
                .font(.system(.caption, design: .rounded, weight: .bold))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.clipCoral, in: Capsule())
    }

    private func figure(symbol: String, text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .foregroundStyle(Color.clipCoral)
            Text(text)
                .font(.system(.footnote, design: .monospaced, weight: .medium))
                .foregroundStyle(Color.clipSubtle)
        }
    }
}

#Preview {
    VStack(spacing: 16) {
        ForEach(MockLibrary.sampleSessions) { session in
            SessionCard(session: session)
        }
    }
    .padding()
    .background(Color.clipMist)
}
