//
//  FrameRate.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import Foundation

/// Recording frame rates offered to the user
///
/// - Note: Raw value is frames per second
nonisolated enum FrameRate: Int, CaseIterable, Codable, Identifiable {
    case fps60 = 60
    case fps120 = 120
    case fps240 = 240

    var id: Int { rawValue }

    /// Short label for pickers, e.g. "120 fps"
    var label: String {
        return "\(rawValue) fps"
    }
}
