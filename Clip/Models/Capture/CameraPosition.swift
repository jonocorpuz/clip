//
//  CameraPosition.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import Foundation

/// Which way the camera faces
///
/// - Note: Defaults to `.back` in `CaptureSettings`. The front camera may top out at a lower frame rate
nonisolated enum CameraPosition: String, CaseIterable, Codable, Sendable {
    case back
    case front

    /// The other camera
    var flipped: CameraPosition {
        return self == .back ? .front : .back
    }

    /// e.g. "Back camera"
    var label: String {
        return "\(rawValue.capitalized) camera"
    }
}
