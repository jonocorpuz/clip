//
//  RecordView.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import SwiftUI

/// Full-screen camera with exposure readouts and the controls for keeping swings
struct RecordView: View {
    let store: SessionStore

    @Environment(\.dismiss) private var dismiss

    private var swingCount: Int {
        return store.activeSession?.swings.count ?? 0
    }

    private struct Const {
        static let shutterSize: CGFloat = 78
        static let sideSize: CGFloat = 52
        static let statusDotSize: CGFloat = 8
    }

    var body: some View {
        ZStack {
            CameraPreview(session: store.capture.previewSession)
                .ignoresSafeArea()
                .background(Color.clipInk)

            VStack(spacing: 12) {
                topBar
                golferStatusChip
                if store.capture.exposure.isLowLight {
                    lowLightWarning
                }
                Spacer()
                bottomBar
            }
            .padding()
        }
        .statusBarHidden()
        .sensoryFeedback(.success, trigger: swingCount)
    }

    // MARK: - Top

    private var topBar: some View {
        HStack(spacing: 8) {
            frameRateMenu
            chip("shutter \(store.capture.exposure.shutterLabel)")
            chip("ISO \(Int(store.capture.exposure.iso))")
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
            HStack(spacing: 4) {
                Text(store.settings.frameRate.label)
                Image(systemName: "chevron.down").font(.caption2)
            }
            .font(.system(.footnote, design: .monospaced, weight: .bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.clipCoral, in: Capsule())
        }
    }

    private func chip(_ text: String) -> some View {
        Text(text)
            .font(.system(.footnote, design: .monospaced, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.black.opacity(0.5), in: Capsule())
    }

    /// Tells the golfer whether auto-detection can see them
    private var golferStatusChip: some View {
        let isTracking = store.capture.golferStatus == .found

        return HStack(spacing: 8) {
            Circle()
                .fill(isTracking ? Color.clipCoral : Color.clipSubtle)
                .frame(width: Const.statusDotSize, height: Const.statusDotSize)

            Text(isTracking ? "Tracking · swings save automatically" : "Step into frame to start tracking")
                .font(.system(.footnote, design: .rounded, weight: .semibold))
                .foregroundStyle(.white)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.black.opacity(0.5), in: Capsule())
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.easeInOut, value: isTracking)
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
        HStack {
            sideButton(symbol: "chevron.down") { dismiss() }

            Spacer()

            keepButton

            Spacer()

            sideButton(symbol: "stop.fill") {
                Task {
                    await store.endSession()
                    dismiss()
                }
            }
        }
    }

    private var keepButton: some View {
        VStack(spacing: 8) {
            Button {
                Task { await store.keepRecentSwing() }
            } label: {
                ZStack {
                    Circle().stroke(.white, lineWidth: 4)
                    Circle().fill(Color.clipCoral).padding(8)

                    if store.isSavingClip {
                        ProgressView().tint(.white)
                    }
                }
                .frame(width: Const.shutterSize, height: Const.shutterSize)
            }
            .buttonStyle(PressScaleStyle())
            .disabled(store.isSavingClip)
            .accessibilityLabel("Keep swing")

            Text("\(swingCount) \(swingCount == 1 ? "swing" : "swings")")
                .font(.system(.caption, design: .monospaced, weight: .bold))
                .foregroundStyle(.white)
                .contentTransition(.numericText())
                .scaleEffect(store.isSavingClip ? 1.2 : 1)
                .animation(.spring(duration: 0.3), value: store.isSavingClip)
                .animation(.default, value: swingCount)
        }
    }

    private func sideButton(symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Color.clipCoral)
                .frame(width: Const.sideSize, height: Const.sideSize)
                .background(Color.clipInk, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(PressScaleStyle())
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
