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
        static let recordInset: CGFloat = 8
        static let stopRadius: CGFloat = 8
        static let sideSize: CGFloat = 52
        static let sideRadius: CGFloat = 18

        /// Wide enough for the longest club name ("Pitching Wedge"), so the menu doesn't jump as clubs change
        static let clubMenuWidth: CGFloat = 170
        static let menuPadding: CGFloat = 12
        static let menuVerticalPadding: CGFloat = 8

        /// Corner radius for the ink menu, in step with the minimise button's rounded square
        static let menuRadius: CGFloat = 12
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
        .task {
            await store.openCamera()
        }
        .onDisappear {
            Task { await store.closeCamera() }
        }
        .sensoryFeedback(.success, trigger: store.capture.lastRecognizedSwing)
    }

    // MARK: - Top

    private var topBar: some View {
        HStack(spacing: 8) {
            frameRateMenu
            Spacer()

            if let session = store.activeSession {
                recordingTimer(since: session.startedAt)
            }

            Spacer()
            clubMenu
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
            menuLabel {
                Text(store.settings.frameRate.label)
                    .font(.system(.footnote, design: .monospaced, weight: .bold))
            }
        }
    }

    /// Red dot and elapsed time, shown only while a session records
    private func recordingTimer(since start: Date) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(.red)
                .frame(width: 8, height: 8)

            Text(start, style: .timer)
                .monospacedDigit()
        }
        .font(.system(.footnote, design: .rounded, weight: .bold))
        .foregroundStyle(.white)
        .padding(.horizontal, Const.menuPadding)
        .padding(.vertical, Const.menuVerticalPadding)
        .background(.black.opacity(0.5), in: Capsule())
        .transition(.opacity)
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
            menuLabel(width: Const.clubMenuWidth, style: .ink) {
                Label(selected?.name ?? "Select club", systemImage: "figure.golf")
                    .font(.system(.footnote, design: .rounded, weight: .bold))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    /// Colour schemes for the top menus
    private enum MenuStyle {
        /// White on a coral capsule
        case coral

        /// Coral on an ink rounded square, matching the minimise button
        case ink
    }

    /// A menu label with a trailing chevron, shared by both top menus
    ///
    /// - Parameter width: Fixed width; `nil` hugs the content
    private func menuLabel<Content: View>(width: CGFloat? = nil,
                                          style: MenuStyle = .coral,
                                          @ViewBuilder _ content: () -> Content) -> some View {
        let shape = style == .ink
            ? AnyShape(RoundedRectangle(cornerRadius: Const.menuRadius, style: .continuous))
            : AnyShape(Capsule())

        return HStack(spacing: 6) {
            content()
            Image(systemName: "chevron.down")
                .font(.caption2.weight(.bold))
        }
        .frame(width: width.map { $0 - 2 * Const.menuPadding })
        .foregroundStyle(style == .ink ? Color.clipCoral : .white)
        .padding(.horizontal, Const.menuPadding)
        .padding(.vertical, Const.menuVerticalPadding)
        .background(style == .ink ? Color.clipInk : Color.clipCoral, in: shape)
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
            recordButton

            HStack {
                sideButton(systemImage: "chevron.down", label: "Close camera") {
                    dismiss()
                }

                Spacer()

                sideButton(systemImage: "arrow.triangle.2.circlepath.camera", label: "Flip camera") {
                    Task { await store.flipCamera() }
                }
                .disabled(store.isEndingSession)
            }
        }
    }

    /// Starts a session, or stops the one recording; the screen stays open either way
    private var recordButton: some View {
        let isRecording = store.isRecording

        return Button {
            Task {
                if isRecording {
                    await store.endSession()
                }

                else {
                    await store.startSession()
                }
            }
        } label: {
            ZStack {
                Circle().stroke(.white, lineWidth: Const.ringWidth)

                // A coral dot to record that morphs into a coral square to stop
                RoundedRectangle(cornerRadius: isRecording ? Const.stopRadius : Const.stopSize, style: .continuous)
                    .fill(Color.clipCoral)
                    .padding(isRecording ? Const.stopInset : Const.recordInset)

                if store.isEndingSession {
                    ProgressView()
                        .tint(.white)
                }
            }
            .frame(width: Const.stopSize, height: Const.stopSize)
            .animation(.spring(duration: 0.3), value: isRecording)
        }
        .buttonStyle(PressScaleStyle())
        .disabled(store.isEndingSession || store.capture.state != .running)
        .accessibilityLabel(isRecording ? "Stop recording" : "Start recording")
    }

    /// Coral icon on an ink rounded square, used for the buttons either side of record
    private func sideButton(systemImage: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(Color.clipCoral)
                .frame(width: Const.sideSize, height: Const.sideSize)
                .background(Color.clipInk, in: RoundedRectangle(cornerRadius: Const.sideRadius, style: .continuous))
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel(label)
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
