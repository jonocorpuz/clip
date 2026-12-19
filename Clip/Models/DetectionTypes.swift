//
//  DetectionTypes.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import Foundation

/// A sharp transient in the microphone signal that might be a club striking a ball
///
/// - Note: `time` is seconds on the capture clock
nonisolated struct ImpactEvent: Codable, Hashable, Sendable {
    let time: Double

    /// How far the transient rose above the background level, as a ratio
    let strength: Float
}

/// A swing confirmed by both the golfer's motion and an impact sound
///
/// - Note: All times are seconds on the capture clock
nonisolated struct DetectedSwing: Hashable, Sendable {
    let addressTime: Double
    let topTime: Double
    let impactTime: Double
}

/// Whether the camera can currently see someone to track
nonisolated enum GolferStatus: Equatable, Sendable {
    case searching
    case found
}
