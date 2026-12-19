//
//  SettingsView.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import SwiftUI

/// Sheet with recording preferences
struct SettingsView: View {
    let store: SessionStore

    @Environment(\.dismiss) private var dismiss

    private struct Const {
        static let radius: CGFloat = 24
    }

    /// Bridges the picker to the store's async frame-rate change
    private var frameRate: Binding<FrameRate> {
        return Binding(
            get: { store.settings.frameRate },
            set: { newValue in Task { await store.setFrameRate(newValue) } }
        )
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    frameRateCard
                    shutterCard
                    aboutCard
                }
                .padding()
            }
            .background(Color.clipMist)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .tint(Color.clipCoral)
                }
            }
        }
    }

    // MARK: - Cards

    private var frameRateCard: some View {
        card(title: "Frame rate",
             subtitle: "Higher fps = smoother slow-mo but a darker image.") {
            Picker("Frame rate", selection: frameRate) {
                ForEach(FrameRate.allCases) { rate in
                    Text(rate.label).tag(rate)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    private var shutterCard: some View {
        card(title: "Shutter target",
             subtitle: "Clip holds the fastest shutter it can so the club stays sharp.") {
            Text("1/\(Int((1.0 / store.settings.targetShutter).rounded())) s")
                .font(.system(.title3, design: .monospaced, weight: .bold))
                .foregroundStyle(Color.clipCoral)
        }
    }

    private var aboutCard: some View {
        card(title: "About", subtitle: "Clip records golf swings from a tripod and keeps the good ones.") {
            Text("Version 1.0")
                .font(.system(.footnote, design: .monospaced))
                .foregroundStyle(Color.clipSubtle)
        }
    }

    private func card<Content: View>(title: String,
                                     subtitle: String,
                                     @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.system(.headline, design: .rounded, weight: .bold))
                .foregroundStyle(Color.clipInk)
            Text(subtitle)
                .font(.system(.subheadline, design: .rounded))
                .foregroundStyle(Color.clipSubtle)
            content()
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.clipCard, in: RoundedRectangle(cornerRadius: Const.radius, style: .continuous))
    }
}

#Preview {
    SettingsView(store: .preview)
}
