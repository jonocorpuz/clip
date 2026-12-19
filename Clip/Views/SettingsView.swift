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

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    frameRateCard
                    aboutCard
                }
                .padding()
            }
            .background(Color.clipBackground)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Settings")
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(Color.clipInk)
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(Color.clipCoral)
                        .buttonStyle(.borderedProminent)
                        .tint(Color.clipInk)
                }
            }
        }
    }

    // MARK: - Cards

    private var frameRateCard: some View {
        card(title: "Frame rate",
             subtitle: "Higher fps = smoother slow-mo but a darker image.") {
            PillPicker(options: FrameRate.allCases,
                       selected: store.settings.frameRate,
                       label: \.label) { rate in
                Task { await store.setFrameRate(rate) }
            }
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
