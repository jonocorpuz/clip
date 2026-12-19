//
//  PositionStrip.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import SwiftUI

/// Horizontal scroll of P1 to P10 chips for a swing
///
/// Positions with no detected time are dimmed and show "--". Tapping one with a time calls `onSelect`.
struct PositionStrip: View {
    let positions: [SwingPosition: Double]
    let onSelect: (Double) -> Void

    private struct Const {
        static let width: CGFloat = 84
        static let radius: CGFloat = 20
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(SwingPosition.allCases) { position in
                    chip(for: position)
                }
            }
            .padding(.horizontal)
        }
    }

    private func chip(for position: SwingPosition) -> some View {
        let time = positions[position]

        return Button {
            if let time {
                onSelect(time)
            }
        } label: {
            VStack(spacing: 4) {
                Text(position.label)
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .foregroundStyle(time == nil ? Color.clipSubtle : Color.clipCoral)
                Text(position.title)
                    .font(.system(.caption2, design: .rounded))
                    .foregroundStyle(Color.clipSubtle)
                    .lineLimit(1)
                Text(time.map { String(format: "%.2fs", $0) } ?? "--")
                    .font(.system(.caption, design: .monospaced, weight: .medium))
                    .foregroundStyle(Color.clipInk)
            }
            .padding(.vertical, 12)
            .frame(width: Const.width)
            .background(Color.clipCard, in: RoundedRectangle(cornerRadius: Const.radius, style: .continuous))
            .opacity(time == nil ? 0.5 : 1)
        }
        .buttonStyle(.plain)
        .disabled(time == nil)
    }
}

#Preview {
    PositionStrip(
        positions: [.p1: 0.2, .p2: 0.6, .p4: 1.1, .p7: 1.7, .p10: 2.4],
        onSelect: { _ in }
    )
    .padding(.vertical)
    .background(Color.clipMist)
}
