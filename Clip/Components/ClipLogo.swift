//
//  ClipLogo.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import SwiftUI

/// Lowercase "clip" wordmark followed by a coral recording dot
struct ClipLogo: View {
    /// Font size of the lettering in points
    let size: CGFloat

    private struct Const {
        static let dotRatio: CGFloat = 0.2
        static let spacingRatio: CGFloat = 0.06
    }

    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: size * Const.spacingRatio) {
            Text("clip")
                .font(.system(size: size, weight: .black, design: .rounded))
                .foregroundStyle(Color.clipInk)

            Circle()
                .fill(Color.clipCoral)
                .frame(width: size * Const.dotRatio, height: size * Const.dotRatio)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Clip")
    }
}

#Preview {
    VStack(spacing: 24) {
        ClipLogo(size: 24)
        ClipLogo(size: 64)
    }
    .padding()
    .background(Color.clipBackground)
}
