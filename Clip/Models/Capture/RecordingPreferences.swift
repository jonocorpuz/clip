//
//  RecordingPreferences.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import Foundation

/// Choices the golfer makes before and during recording, remembered between launches
///
/// - Note: Saved to `UserDefaults` by `SessionStore`. Belongs to the device for now; it can move onto a `Profile` later
nonisolated struct RecordingPreferences: Codable, Equatable {
    /// Camera setup used when the next session starts
    var captureSettings = CaptureSettings()

    /// Club stamped on each swing as it's saved; `nil` when none is selected
    var club: Club?
}
