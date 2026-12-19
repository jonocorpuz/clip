//
//  PoseJoint.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import Foundation

/// One joint's position in the upright (portrait) image
///
/// - Note: Normalized 0...1 with the origin at the top-left and y pointing down, matching SwiftUI drawing
nonisolated struct PoseJoint: Codable, Hashable, Sendable {
    let x: Double
    let y: Double
    let confidence: Float
}
