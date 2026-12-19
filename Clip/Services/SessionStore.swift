//
//  SessionStore.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import Foundation
import Observation
import os

/// Primary data source for the app
///
/// Owns the list of sessions, the session currently recording, and the camera pipeline.
/// Views bind to this store and never talk to the camera or the file system directly.
///
/// - Note: Created once in `ClipApp` and passed down explicitly
@MainActor
@Observable
final class SessionStore {
    /// Saved sessions, newest first
    ///
    /// - Note: The active session is included once it has started
    private(set) var sessions: [Session] = []

    /// Session currently recording, if any
    private(set) var activeSessionID: UUID?

    /// Settings used the next time recording starts
    var settings = CaptureSettings()

    /// Last user-visible error, cleared on the next successful action
    var errorMessage: String?

    /// True while a clip is being cut from the buffer
    private(set) var isSavingClip = false

    let capture: CaptureControlling
    private let library: SessionStoring
    private let analyzer = SwingAnalyzer()
    private let logger = Logger(subsystem: "Clip", category: "SessionStore")

    private struct ClipConst {
        /// Length of a manually kept clip, in seconds
        static let manualKeepSeconds: Double = 5
    }

    init(capture: CaptureControlling, library: SessionStoring) {
        self.capture = capture
        self.library = library
        loadSessions()
        listenForDetectedSwings()
    }

    var activeSession: Session? {
        guard let activeSessionID else { return nil }
        return sessions.first { $0.id == activeSessionID }
    }

    /// Live copy of a session, so detail screens update as swings are added
    func session(with id: UUID) -> Session? {
        return sessions.first { $0.id == id }
    }

    var isRecording: Bool {
        return activeSessionID != nil
    }

    // MARK: - Recording

    /// Asks for camera access, starts the camera and opens a new session
    func startSession() async {
        guard !isRecording else { return }

        guard await capture.requestPermissions() else {
            errorMessage = "Clip needs camera and microphone access to record swings."
            return
        }

        await capture.start(with: settings)

        if case .failed(let reason) = capture.state {
            errorMessage = reason
            return
        }

        let session = Session(settings: settings)
        sessions.insert(session, at: 0)
        activeSessionID = session.id
        persist(session)
        errorMessage = nil
    }

    /// Stops the camera and closes the active session
    ///
    /// - Note: A session with no swings is deleted instead of saved
    func endSession() async {
        guard let index = activeIndex else { return }

        await capture.stop()

        sessions[index].endedAt = Date()
        let session = sessions[index]
        activeSessionID = nil

        if session.swings.isEmpty {
            sessions.remove(at: index)
            try? library.delete(session.id)
        }

        else {
            persist(session)
        }
    }

    /// Keeps the last few seconds of footage as a swing in the active session
    func keepRecentSwing() async {
        guard let sessionID = activeSessionID, !isSavingClip else { return }

        isSavingClip = true
        defer { isSavingClip = false }

        do {
            let clip = try await capture.keepRecent(seconds: ClipConst.manualKeepSeconds)
            try add(clip, to: sessionID)
            errorMessage = nil
        }

        catch {
            logger.error("Keeping swing failed: \(error.localizedDescription)")
            errorMessage = "Couldn't save that swing."
        }
    }

    /// Adds every automatically detected swing to the session that's recording
    ///
    /// - Note: Runs for the store's lifetime; clips arriving with no active session are discarded
    private func listenForDetectedSwings() {
        Task { [weak self, clips = capture.detectedClips] in
            for await clip in clips {
                guard let self, let sessionID = self.activeSessionID
                else {
                    try? FileManager.default.removeItem(at: clip.fileURL)
                    continue
                }

                do {
                    try self.add(clip, to: sessionID)
                }

                catch {
                    self.logger.error("Adding detected swing failed: \(error.localizedDescription)")
                }
            }
        }
    }

    /// Moves a clip into the library, appends it to the session as a new swing, and starts its analysis
    private func add(_ clip: CapturedClip, to sessionID: UUID) throws {
        let swing = try library.importClip(clip, into: sessionID)

        guard let index = sessions.firstIndex(where: { $0.id == sessionID }) else { return }
        sessions[index].swings.append(swing)
        persist(sessions[index])

        analyse(swing, in: sessionID)
    }

    // MARK: - Analysis

    /// Finds P1–P10 for a swing in the background and saves its pose track
    ///
    /// - Note: Needs the impact time, so manually kept clips are skipped for now
    private func analyse(_ swing: Swing, in sessionID: UUID) {
        guard let impactTime = swing.impactTime else { return }

        let clipURL = library.clipURL(for: swing, in: sessionID)

        Task.detached(priority: .utility) { [analyzer] in
            do {
                let analysis = try await analyzer.analyse(clipURL: clipURL, impactTime: impactTime)
                await self.apply(analysis, to: swing.id, in: sessionID)
            }

            catch {
                self.logger.error("Analysing swing failed: \(error.localizedDescription)")
            }
        }
    }

    /// Stores an analysis on its swing, if the swing still exists
    private func apply(_ analysis: SwingAnalysis, to swingID: UUID, in sessionID: UUID) {
        guard let sessionIndex = sessions.firstIndex(where: { $0.id == sessionID }),
              let swingIndex = sessions[sessionIndex].swings.firstIndex(where: { $0.id == swingID })
        else {
            return
        }

        var swing = sessions[sessionIndex].swings[swingIndex]
        swing.positions = analysis.positions
        swing.poseFileName = try? library.savePoseTrack(analysis.poseFrames, for: swing, in: sessionID)

        sessions[sessionIndex].swings[swingIndex] = swing
        persist(sessions[sessionIndex])
    }

    /// Changes frame rate, applying it live if the camera is running
    func setFrameRate(_ frameRate: FrameRate) async {
        settings.frameRate = frameRate

        if isRecording {
            await capture.setFrameRate(frameRate)
        }
    }

    // MARK: - Library

    func clipURL(for swing: Swing, in session: Session) -> URL {
        return library.clipURL(for: swing, in: session.id)
    }

    func deleteSession(_ session: Session) {
        guard session.id != activeSessionID else { return }

        sessions.removeAll { $0.id == session.id }

        do {
            try library.delete(session.id)
        }

        catch {
            logger.error("Delete failed: \(error.localizedDescription)")
        }
    }

    private func loadSessions() {
        do {
            sessions = try library.loadSessions()
        }

        catch {
            logger.error("Loading sessions failed: \(error.localizedDescription)")
            errorMessage = "Couldn't load saved sessions."
        }
    }

    private func persist(_ session: Session) {
        do {
            try library.save(session)
        }

        catch {
            logger.error("Saving session failed: \(error.localizedDescription)")
        }
    }

    private var activeIndex: Int? {
        guard let activeSessionID else { return nil }
        return sessions.firstIndex { $0.id == activeSessionID }
    }
}
