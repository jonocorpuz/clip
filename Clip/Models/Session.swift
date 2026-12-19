//
//  Session.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import Foundation

/// A single kept swing and everything known about it
///
/// - Note: `clipFileName` is relative to the owning session's folder; ask `SessionStoring` for the full URL
/// - Note: Position and impact times are seconds from the start of the clip
nonisolated struct Swing: Identifiable, Codable, Hashable {
    let id: UUID
    let clipFileName: String
    let recordedAt: Date
    let duration: Double
    let frameRate: FrameRate
    var impactTime: Double?
    var positions: [SwingPosition: Double]

    /// The golfer's tracked pose through the swing, relative to the session folder
    ///
    /// - Note: `nil` until the swing has been analysed
    var poseFileName: String?

    init(id: UUID = UUID(),
         clipFileName: String,
         recordedAt: Date,
         duration: Double,
         frameRate: FrameRate,
         impactTime: Double? = nil,
         positions: [SwingPosition: Double] = [:]) {

        self.id = id
        self.clipFileName = clipFileName
        self.recordedAt = recordedAt
        self.duration = duration
        self.frameRate = frameRate
        self.impactTime = impactTime
        self.positions = positions
    }
}

/// One trip to the range: a stretch of continuous recording and the swings kept from it
nonisolated struct Session: Identifiable, Codable, Hashable {
    let id: UUID
    let startedAt: Date
    var endedAt: Date?
    var settings: CaptureSettings
    var swings: [Swing]

    init(id: UUID = UUID(),
         startedAt: Date = Date(),
         endedAt: Date? = nil,
         settings: CaptureSettings = CaptureSettings(),
         swings: [Swing] = []) {

        self.id = id
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.settings = settings
        self.swings = swings
    }

    /// Length of the session in seconds
    ///
    /// - Note: Measured to now while the session is still recording
    var duration: Double {
        return (endedAt ?? Date()).timeIntervalSince(startedAt)
    }

    var isActive: Bool {
        return endedAt == nil
    }
}
