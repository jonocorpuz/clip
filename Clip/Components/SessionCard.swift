//
//  SessionCard.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import SwiftUI

/// Minimal white card for one session on Home: name, time and swing count, then date
struct SessionCard: View {
    let session: Session

    private struct Const {
        static let radius: CGFloat = 28
        static let padding: CGFloat = 22
        static let badgeDotSize: CGFloat = 8
    }

    private var swingLabel: String {
        let count = session.swings.count
        return "\(count) \(count == 1 ? "swing" : "swings")"
    }

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(session.name)
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundStyle(Color.clipInk)

                Text("\(session.startedAt.timeLabel) · \(swingLabel)")
                    .font(.system(.subheadline, design: .rounded))
                    .foregroundStyle(Color.clipSubtle)

                Text(session.startedAt.dottedLabel)
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .foregroundStyle(Color.clipCoral)
            }

            Spacer()

            if session.isActive {
                recordingBadge
            }
        }
        .padding(Const.padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.clipCard, in: RoundedRectangle(cornerRadius: Const.radius, style: .continuous))
    }

    // MARK: - Subviews

    private var recordingBadge: some View {
        HStack(spacing: 6) {
            Circle().fill(.red).frame(width: Const.badgeDotSize, height: Const.badgeDotSize)
            Text("Recording")
                .font(.system(.caption, design: .rounded, weight: .bold))
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.clipCoral, in: Capsule())
    }
}

#Preview {
    VStack(spacing: 16) {
        ForEach(MockLibrary.sampleSessions) { session in
            SessionCard(session: session)
        }
    }
    .padding()
    .background(Color.clipBackground)
}
