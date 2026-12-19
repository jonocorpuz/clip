//
//  RecordingLiveActivity.swift
//  ClipWidgets
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import ActivityKit
import SwiftUI
import WidgetKit

/// The recording session in the Dynamic Island and on the Lock Screen
///
/// Shows a red recording dot, the elapsed time and the swing count. The timer is drawn by the system
/// from `startedAt`, so the app only pushes an update when a swing is saved or the club changes.
struct RecordingLiveActivity: Widget {

    private struct LayoutConst {
        static let dotSize: CGFloat = 8
        static let lockScreenPadding: CGFloat = 16
    }

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RecordingActivityAttributes.self) { context in
            lockScreen(context)
                .padding(LayoutConst.lockScreenPadding)
                .activityBackgroundTint(Color.clipInk)
                .activitySystemActionForegroundColor(.white)
        }

        dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label {
                        Text("Recording")
                    }

                    icon: {
                        recordingDot
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                }

                DynamicIslandExpandedRegion(.trailing) {
                    elapsed(context)
                        .font(.subheadline.monospacedDigit().weight(.semibold))
                        .foregroundStyle(Color.clipCoral)
                }

                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Text(context.attributes.sessionName)
                            .lineLimit(1)

                        Spacer()

                        Text(summary(context.state))
                            .foregroundStyle(.secondary)
                    }
                    .font(.footnote)
                }
            }

            compactLeading: {
                recordingDot
            }

            compactTrailing: {
                Text("\(context.state.swingCount)")
                    .font(.caption.monospacedDigit().weight(.bold))
                    .foregroundStyle(context.state.justSavedSwing ? Color.clipCoral : .white)
            }

            minimal: {
                recordingDot
            }
            .keylineTint(Color.clipCoral)
        }
    }

    // MARK: - Pieces

    private var recordingDot: some View {
        Circle()
            .fill(Color.red)
            .frame(width: LayoutConst.dotSize, height: LayoutConst.dotSize)
    }

    private func elapsed(_ context: ActivityViewContext<RecordingActivityAttributes>) -> some View {
        Text(context.attributes.startedAt, style: .timer)
            .multilineTextAlignment(.trailing)
    }

    private func lockScreen(_ context: ActivityViewContext<RecordingActivityAttributes>) -> some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Label {
                    Text("Recording")
                }

                icon: {
                    recordingDot
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.clipCoral)

                Text(context.attributes.sessionName)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(1)

                Text(summary(context.state))
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
            }

            Spacer()

            elapsed(context)
                .font(.title2.monospacedDigit().weight(.bold))
                .foregroundStyle(.white)
                .frame(maxWidth: 110, alignment: .trailing)
        }
    }

    // MARK: - Text

    /// e.g. "Swing saved", "3 swings · 7i"
    private func summary(_ state: RecordingActivityAttributes.ContentState) -> String {
        if state.justSavedSwing {
            return "Swing saved"
        }

        let swings = state.swingCount == 1 ? "1 swing" : "\(state.swingCount) swings"

        guard let club = state.clubLabel else { return swings }
        return "\(swings) · \(club)"
    }
}

#Preview("Island expanded", as: .dynamicIsland(.expanded), using: RecordingActivityAttributes(sessionName: "Saturday Morning Session", startedAt: .now.addingTimeInterval(-754))) {
    RecordingLiveActivity()
}

contentStates: {
    RecordingActivityAttributes.ContentState(swingCount: 12, clubLabel: "7i", justSavedSwing: false)
}
