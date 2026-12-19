//
//  CapturedClip.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import Foundation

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
