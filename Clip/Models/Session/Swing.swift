//
//  Swing.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import Foundation

/// A single kept swing and everything known about it, owned by its `Session`
///
/// - Note: `clipFileName` is relative to the owning session's folder; ask `SessionStoring` for the full URL
/// - Note: Position and impact times are seconds from the start of the clip
nonisolated struct Swing: Identifiable, Codable, Hashable {
    let id: UUID
    let clipFileName: String
    let recordedAt: Date
    let duration: Double
    let frameRate: FrameRate

    /// The club selected when the swing was hit; `nil` if none was chosen
    var club: Club?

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
         club: Club? = nil,
         impactTime: Double? = nil,
         positions: [SwingPosition: Double] = [:]) {

        self.id = id
        self.clipFileName = clipFileName
        self.recordedAt = recordedAt
        self.duration = duration
        self.frameRate = frameRate
        self.club = club
        self.impactTime = impactTime
        self.positions = positions
    }
}
