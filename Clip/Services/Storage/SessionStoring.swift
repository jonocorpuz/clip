//
//  SessionStoring.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import Foundation

/// Persistence for sessions and their swing clips
///
/// Layout on disk: `Documents/Sessions/<session id>/session.json` plus one `.mov` per swing.
@MainActor
protocol SessionStoring: AnyObject {
    /// All saved sessions, newest first
    func loadSessions() throws -> [Session]

    /// Writes the session's metadata, creating its folder if needed
    func save(_ session: Session) throws

    /// Moves a captured clip into the session's folder and describes it as a new `Swing`
    ///
    /// - Note: Does not append the swing to the session or save it; the caller does that
    func importClip(_ clip: CapturedClip, into sessionID: UUID) throws -> Swing

    /// Full file URL of a swing's clip
    func clipURL(for swing: Swing, in sessionID: UUID) -> URL

    /// Writes a swing's pose track next to its clip
    ///
    /// - Returns: The file name to store in `Swing.poseFileName`
    func savePoseTrack(_ frames: [PoseFrame], for swing: Swing, in sessionID: UUID) throws -> String

    /// Removes the session folder and everything in it
    func delete(_ sessionID: UUID) throws
}
