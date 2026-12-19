//
//  SessionLibrary.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import Foundation
import os

/// File-system implementation of `SessionStoring`
///
/// Each session is a folder named by its ID, holding `session.json` and the swing clips.
@MainActor
final class SessionLibrary: SessionStoring {

    // MARK: - Constants

    private struct FileConst {
        static let folderName = "Sessions"
        static let metadataName = "session.json"
        static let clipPrefix = "swing-"
        static let clipExtension = "mov"
        static let poseSuffix = "-pose.json"
    }

    // MARK: - Properties

    private let logger = Logger(subsystem: "Clip", category: "SessionLibrary")
    private let fileManager = FileManager.default
    private let rootURL: URL

    // MARK: - Lifecycle

    /// Creates the library, making the root folder if it is missing
    ///
    /// - Parameter rootURL: Folder holding all sessions. Defaults to `Documents/Sessions`
    init(rootURL: URL? = nil) {
        self.rootURL = rootURL ?? Self.defaultRootURL()
        try? fileManager.createDirectory(at: self.rootURL, withIntermediateDirectories: true)
    }

    // MARK: - SessionStoring

    /// Reads every session folder, skipping any whose `session.json` fails to decode
    ///
    /// - Returns: Sessions sorted newest first by `startedAt`
    func loadSessions() throws -> [Session] {
        let folders = try fileManager.contentsOfDirectory(at: rootURL, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])

        let sessions = folders.compactMap { folder -> Session? in
            let metadataURL = folder.appendingPathComponent(FileConst.metadataName)

            do {
                let data = try Data(contentsOf: metadataURL)
                return try makeDecoder().decode(Session.self, from: data)
            }

            catch {
                logger.warning("Skipping session folder \(folder.lastPathComponent, privacy: .public): \(error.localizedDescription, privacy: .public)")
                return nil
            }
        }

        return sessions.sorted { $0.startedAt > $1.startedAt }
    }

    /// Writes the session's metadata atomically, creating its folder if needed
    func save(_ session: Session) throws {
        let folder = folderURL(for: session.id)
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]

        let data = try encoder.encode(session)
        try data.write(to: folder.appendingPathComponent(FileConst.metadataName), options: .atomic)
    }

    /// Moves the clip into the session folder under a unique name and describes it as a `Swing`
    ///
    /// - Note: The clip file is moved, not copied, so the temporary source disappears
    func importClip(_ clip: CapturedClip, into sessionID: UUID) throws -> Swing {
        let folder = folderURL(for: sessionID)
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)

        let fileName = "\(FileConst.clipPrefix)\(UUID().uuidString).\(FileConst.clipExtension)"
        try fileManager.moveItem(at: clip.fileURL, to: folder.appendingPathComponent(fileName))

        // The impact sound marks P7 exactly, so detected swings start with one position filled in
        let positions: [SwingPosition: Double] = clip.impactOffset.map { [.p7: $0] } ?? [:]

        return Swing(clipFileName: fileName,
                     recordedAt: clip.recordedAt,
                     duration: clip.duration,
                     frameRate: clip.frameRate,
                     impactTime: clip.impactOffset,
                     positions: positions)
    }

    /// Full URL of a swing's clip inside its session folder
    func clipURL(for swing: Swing, in sessionID: UUID) -> URL {
        return folderURL(for: sessionID).appendingPathComponent(swing.clipFileName)
    }

    /// Writes the pose track as compact JSON beside the clip, e.g. `swing-<id>-pose.json`
    func savePoseTrack(_ frames: [PoseFrame], for swing: Swing, in sessionID: UUID) throws -> String {
        let clipName = (swing.clipFileName as NSString).deletingPathExtension
        let fileName = clipName + FileConst.poseSuffix

        let data = try JSONEncoder().encode(frames)
        try data.write(to: folderURL(for: sessionID).appendingPathComponent(fileName), options: .atomic)
        return fileName
    }

    /// Removes the session folder and everything in it
    ///
    /// - Note: Does nothing if the folder is already gone
    func delete(_ sessionID: UUID) throws {
        let folder = folderURL(for: sessionID)
        guard fileManager.fileExists(atPath: folder.path) else { return }
        try fileManager.removeItem(at: folder)
    }

    // MARK: - Helpers

    /// Folder holding one session's metadata and clips
    private func folderURL(for sessionID: UUID) -> URL {
        return rootURL.appendingPathComponent(sessionID.uuidString, isDirectory: true)
    }

    /// Decoder matching the encoder used in `save(_:)`
    private func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    /// `Documents/Sessions` in the app's sandbox
    private static func defaultRootURL() -> URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return documents.appendingPathComponent(FileConst.folderName, isDirectory: true)
    }
}
