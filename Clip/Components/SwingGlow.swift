//
//  SwingGlow.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import SwiftUI

/// A glowing, colour-cycling border around the screen's edge that flashes when a swing is recognized
///
/// Place it over the full-screen camera. Each time `trigger` changes, the glow sweeps in, turns once
/// and fades out. It ignores touches.
struct SwingGlow<Trigger: Equatable>: View {
    let trigger: Trigger

    @State private var intensity: Double = 0
    @State private var rotation: Angle = .zero

    var body: some View {
        let gradient = AngularGradient(colors: GlowConst.colors, center: .center, angle: rotation)
        let edge = RoundedRectangle(cornerRadius: GlowConst.cornerRadius, style: .continuous)

        ZStack {
            edge
                .strokeBorder(gradient, lineWidth: GlowConst.lineWidth * 2)
                .blur(radius: GlowConst.wideBlur)

            edge
                .strokeBorder(gradient, lineWidth: GlowConst.lineWidth)
                .blur(radius: GlowConst.softBlur)

            edge
                .strokeBorder(gradient, lineWidth: GlowConst.lineWidth / 3)
        }
        .opacity(intensity)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: trigger) {
            flash()
        }
    }

    /// Sweeps the glow in, spins the colours once and fades it out
    private func flash() {
        rotation = .zero

        withAnimation(.easeOut(duration: GlowConst.fadeIn)) {
            intensity = 1
        }

        withAnimation(.easeInOut(duration: GlowConst.spin)) {
            rotation = .degrees(360)
        }

        withAnimation(.easeIn(duration: GlowConst.fadeOut).delay(GlowConst.fadeIn + GlowConst.hold)) {
            intensity = 0
        }
    }
}

/// Sizes, timings and colours for `SwingGlow`
///
/// - Note: Lives outside the view because generic types can't hold static stored properties
private struct GlowConst {
    /// Matches the iPhone 18 Pro display corners closely enough to hug the edge
    static let cornerRadius: CGFloat = 56

    static let lineWidth: CGFloat = 10
    static let softBlur: CGFloat = 18
    static let wideBlur: CGFloat = 40

    static let fadeIn: Double = 0.18
    static let hold: Double = 0.9
    static let fadeOut: Double = 0.8
    static let spin: Double = 1.9

    /// Warm coral through gold to a soft magenta and back, so the glow stays on-brand
    static let colors: [Color] = [
        .clipCoral, Color(red: 1.0, green: 0.78, blue: 0.35), .clipCoralSoft,
        Color(red: 0.93, green: 0.36, blue: 0.62), Color(red: 0.55, green: 0.45, blue: 1.0), .clipCoral
    ]
}

#Preview {
    @Previewable @State var swings = 0

    ZStack {
        Color.black.ignoresSafeArea()

        Button("Recognize swing") { swings += 1 }
            .buttonStyle(.borderedProminent)
            .tint(.clipCoral)

        SwingGlow(trigger: swings)
    }
}
