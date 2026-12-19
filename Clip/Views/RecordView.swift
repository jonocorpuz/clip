//
//  RecordView.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import SwiftUI

/// Full-screen camera with the frame-rate and club menus and a stop button
///
/// Exposure is fully automatic and never shown. Swings save on their own.
struct RecordView: View {
    let store: SessionStore

    @Environment(\.dismiss) private var dismiss

    private struct Const {
        static let stopSize: CGFloat = 78
        static let ringWidth: CGFloat = 4
        static let stopInset: CGFloat = 24
        static let stopRadius: CGFloat = 8
        static let sideSize: CGFloat = 52
        static let sideRadius: CGFloat = 18
    }

    var body: some View {
        ZStack {
            CameraPreview(session: store.capture.previewSession)
                .ignoresSafeArea()
                .background(Color.clipInk)

            VStack(spacing: 12) {
                topBar
                if store.capture.exposure.isLowLight {
                    lowLightWarning
                }
                Spacer()
                bottomBar
            }
            .padding()

            SwingGlow(trigger: store.capture.lastRecognizedSwing)
        }
        .statusBarHidden()
        .sensoryFeedback(.success, trigger: store.capture.lastRecognizedSwing)
    }

    // MARK: - Top

    private var topBar: some View {
        HStack(spacing: 8) {
            frameRateMenu
            clubMenu
            Spacer()
        }
    }

    private var frameRateMenu: some View {
        Menu {
            ForEach(FrameRate.allCases) { rate in
                Button {
                    Task { await store.setFrameRate(rate) }
                } label: {
                    if rate == store.settings.frameRate {
                        Label(rate.label, systemImage: "checkmark")
                    }

                    else {
                        Text(rate.label)
                    }
                }
            }
        } label: {
            menuLabel(store.settings.frameRate.label)
        }
    }

    /// Picks the club the next swings are tagged with
    private var clubMenu: some View {
        let selected = store.preferences.club

        return Menu {
            Button {
                store.selectClub(nil)
            } label: {
                if selected == nil {
                    Label("No club", systemImage: "checkmark")
                }

                else {
                    Text("No club")
                }
            }

            ForEach(Club.allCases) { club in
                Button {
                    store.selectClub(club)
                } label: {
                    if club == selected {
                        Label(club.name, systemImage: "checkmark")
                    }

                    else {
                        Text(club.name)
                    }
                }
            }
        } label: {
            menuLabel(selected?.shortLabel ?? "Club")
        }
    }

    /// Coral capsule with a chevron, shared by both top menus
    private func menuLabel(_ text: String) -> some View {
        HStack(spacing: 4) {
            Text(text)
            Image(systemName: "chevron.down").font(.caption2)
        }
        .font(.system(.footnote, design: .monospaced, weight: .bold))
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.clipCoral, in: Capsule())
    }

    private var lowLightWarning: some View {
        Label("Too dark for a sharp club", systemImage: "exclamationmark.triangle.fill")
            .font(.system(.footnote, design: .rounded, weight: .bold))
            .foregroundStyle(Color.clipInk)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Color.clipCoralSoft, in: Capsule())
    }

    // MARK: - Bottom

    private var bottomBar: some View {
        ZStack {
            stopButton

            HStack {
                minimiseButton
                Spacer()
            }
        }
    }

    /// Ends the session and returns to Home
    private var stopButton: some View {
        Button {
            Task {
                await store.endSession()
                dismiss()
            }
        } label: {
            ZStack {
                Circle().stroke(.white, lineWidth: Const.ringWidth)
                RoundedRectangle(cornerRadius: Const.stopRadius, style: .continuous)
                    .fill(Color.clipCoral)
                    .padding(Const.stopInset)
            }
            .frame(width: Const.stopSize, height: Const.stopSize)
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel("Stop session")
    }

    /// Hides the camera but keeps the session recording
    private var minimiseButton: some View {
        Button { dismiss() } label: {
            Image(systemName: "chevron.down")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Color.clipCoral)
                .frame(width: Const.sideSize, height: Const.sideSize)
                .background(Color.clipInk, in: RoundedRectangle(cornerRadius: Const.sideRadius, style: .continuous))
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel("Minimise")
    }
}

/// Shrinks slightly while pressed
private struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

#Preview {
    RecordView(store: .preview)
}
