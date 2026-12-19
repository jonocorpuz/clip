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
/// - Note: Defaults to the back camera at 120 fps, aiming for 1/2000 s, never slower than 1/1000 s
nonisolated struct CaptureSettings: Codable, Hashable {
    var frameRate: FrameRate = .fps120

    /// Which camera films the session
    var camera: CameraPosition = .back

    /// Shutter the exposure controller aims for
    var targetShutter: Double = 1.0 / 2000.0

    /// Longest shutter allowed before the scene is reported as too dark
    var slowestShutter: Double = 1.0 / 1000.0
}

// MARK: - Codable

nonisolated extension CaptureSettings {
    private enum CodingKeys: String, CodingKey {
        case frameRate, camera, targetShutter, slowestShutter
    }

    /// Decodes settings, filling in anything saved before it existed (such as `camera`) with its default
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = CaptureSettings()

        frameRate = try container.decodeIfPresent(FrameRate.self, forKey: .frameRate) ?? defaults.frameRate
        camera = try container.decodeIfPresent(CameraPosition.self, forKey: .camera) ?? defaults.camera
        targetShutter = try container.decodeIfPresent(Double.self, forKey: .targetShutter) ?? defaults.targetShutter
        slowestShutter = try container.decodeIfPresent(Double.self, forKey: .slowestShutter) ?? defaults.slowestShutter
    }
}
