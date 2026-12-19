//
//  RecordingActivityAttributes.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import ActivityKit
import Foundation

/// What the Live Activity shows while a session is recording, in the Dynamic Island and on the Lock Screen
///
/// - Note: Compiled into both the app and the ClipWidgets extension, so it only depends on Foundation and ActivityKit
nonisolated struct RecordingActivityAttributes: ActivityAttributes {

    /// The parts that change during a session
    struct ContentState: Codable, Hashable, Sendable {
        /// Swings saved so far
        var swingCount: Int

        /// Compact label of the selected club, e.g. "7i"; `nil` when none is selected
        var clubLabel: String?

        /// True for a few seconds after a swing is saved, so the island can say so
        var justSavedSwing: Bool
    }

    /// The session's name, e.g. "Saturday Morning Session"
    let sessionName: String

    /// When recording began; the island's timer counts up from here
    let startedAt: Date
}
