//
//  CaptureSettings.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import Foundation

/// User-facing camera configuration for a recording session
///
/// Shutter values are exposure durations in seconds. The camera holds the shortest shutter
/// it can and raises ISO to compensate, and it never goes slower than `slowestShutter`.
///
/// - Note: Defaults to 120 fps, aiming for 1/2000 s, never slower than 1/1000 s
nonisolated struct CaptureSettings: Codable, Hashable {
    var frameRate: FrameRate = .fps120

    /// Shutter the exposure controller aims for
    var targetShutter: Double = 1.0 / 2000.0

    /// Longest shutter allowed before the scene is reported as too dark
    var slowestShutter: Double = 1.0 / 1000.0
}
