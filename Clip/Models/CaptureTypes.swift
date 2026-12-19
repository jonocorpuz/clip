//
//  CaptureTypes.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import Foundation

/// Lifecycle of the camera pipeline
enum CaptureState: Equatable {
    case idle
    case configuring
    case running
    case failed(String)
}

/// Snapshot of what the exposure controller is currently doing
///
/// - Note: `isLowLight` is true when ISO is at its maximum and the shutter is already at its slowest allowed value
struct ExposureReading: Equatable {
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
struct CapturedClip {
    let fileURL: URL
    let duration: Double
    let frameRate: FrameRate
    let recordedAt: Date
}
