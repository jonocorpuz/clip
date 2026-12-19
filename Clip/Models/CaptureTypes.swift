//
//  CaptureTypes.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import Foundation

/// Lifecycle of the camera pipeline
nonisolated enum CaptureState: Equatable {
    case idle
    case configuring
    case running
    case failed(String)
}

/// Snapshot of what the exposure controller is currently doing
///
/// - Note: `isLowLight` is true when ISO is at its maximum and the shutter is already at its slowest allowed value
nonisolated struct ExposureReading: Equatable {
    var shutter: Double = 0
    var iso: Float = 0
    var isLowLight: Bool = false

    /// Shutter formatted as a fraction, e.g. "1/2000"
    var shutterLabel: String {
        guard shutter > 0 else { return "--" }
        return "1/\(Int((1.0 / shutter).rounded()))"
    }
}

/// A clip cut from the rolling buffer, waiting to be moved into the library
///
/// - Note: `fileURL` points into a temporary folder. The library moves the file, so it is only valid until imported
nonisolated struct CapturedClip: Sendable {
    let fileURL: URL
    let duration: Double
    let frameRate: FrameRate
    let recordedAt: Date

    /// Where the clip starts on the capture clock, in seconds
    let startTime: Double

    /// Impact, in seconds from the start of the clip; `nil` for manually kept clips
    var impactOffset: Double? = nil
}
