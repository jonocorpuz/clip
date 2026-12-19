//
//  DetectedSwing.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import Foundation

/// A swing confirmed by both the golfer's motion and an impact sound
///
/// - Note: All times are seconds on the capture clock
nonisolated struct DetectedSwing: Hashable, Sendable {
    let addressTime: Double
    let topTime: Double
    let impactTime: Double
}
