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

    /// Frame rate and club, remembered between launches
    private(set) var preferences: RecordingPreferences {
        didSet { savePreferences() }
    }

    /// Last user-visible error, cleared on the next successful action
    var errorMessage: String?

    /// True while stopping waits for the last swing to save
    private(set) var isEndingSession = false

    let capture: CaptureControlling
    private let library: SessionStoring
    private let analyzer = SwingAnalyzer()
    private let liveActivity = RecordingActivityService.shared
    private let logger = Logger(subsystem: "Clip", category: "SessionStore")

    private struct StoreConst {
        static let preferencesKey = "recordingPreferences"
    }

    init(capture: CaptureControlling, library: SessionStoring) {
        self.capture = capture
        self.library = library
        self.preferences = Self.loadPreferences()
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

    /// Camera setup for the next (or current) session
    var settings: CaptureSettings {
        return preferences.captureSettings
    }

    // MARK: - Recording

    /// Asks for camera access and starts the preview, without recording
    ///
    /// - Note: Called when the record screen appears; does nothing if the camera is already on
    func openCamera() async {
        guard capture.state != .running else { return }

        guard await capture.requestPermissions() else {
            errorMessage = "Clip needs camera and microphone access to record swings."
            return
        }

        await capture.startCamera(with: settings)

        if case .failed(let reason) = capture.state {
            errorMessage = reason
        }
    }

    /// Turns the camera off when the record screen closes, unless a session is still recording
    func closeCamera() async {
        guard !isRecording, !isEndingSession else { return }
        await capture.stopCamera()
    }

    /// Opens a new session and starts detecting swings on the running camera
    func startSession() async {
        guard !isRecording, !isEndingSession else { return }

        if capture.state != .running {
            await openCamera()
            guard capture.state == .running else { return }
        }

        capture.startDetecting()

        let session = Session(settings: settings)
        sessions.insert(session, at: 0)
        activeSessionID = session.id
        persist(session)
        liveActivity.start(for: session, club: preferences.club)
        errorMessage = nil
    }

    /// Stops detecting and closes the active session; the camera stays on for the next one
    ///
    /// - Note: Waits for a swing that was just hit to finish saving. A session with no swings is deleted instead of saved
    func endSession() async {
        guard activeSessionID != nil, !isEndingSession else { return }

        isEndingSession = true
        defer { isEndingSession = false }

        await capture.stopDetecting()

        // Look the session up again: swings may have been added while the last one saved
        guard let index = activeIndex else { return }

        sessions[index].endedAt = Date()
        let session = sessions[index]
        activeSessionID = nil
        liveActivity.end()

        if session.swings.isEmpty {
            sessions.remove(at: index)
            try? library.delete(session.id)
        }

        else {
            persist(session)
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
        var swing = try library.importClip(clip, into: sessionID)
        swing.club = preferences.club

        guard let index = sessions.firstIndex(where: { $0.id == sessionID }) else { return }
        sessions[index].swings.append(swing)
        persist(sessions[index])
        liveActivity.swingSaved(totalSwings: sessions[index].swings.count)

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

    /// Changes frame rate, applying it live if the camera is on
    func setFrameRate(_ frameRate: FrameRate) async {
        preferences.captureSettings.frameRate = frameRate
        await capture.setFrameRate(frameRate)
    }

    /// Switches between the back and front camera, live if the camera is on
    func flipCamera() async {
        let position = preferences.captureSettings.camera.flipped
        preferences.captureSettings.camera = position
        await capture.setCamera(position)
    }

    /// Sets the club stamped on swings from now on
    func selectClub(_ club: Club?) {
        preferences.club = club
        liveActivity.clubChanged(to: club)
    }

    // MARK: - Library

    /// Renames a session; a blank name restores its default
    func renameSession(_ sessionID: UUID, to name: String) {
        guard let index = sessions.firstIndex(where: { $0.id == sessionID }) else { return }

        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        sessions[index].name = trimmed.isEmpty ? Session.defaultName(for: sessions[index].startedAt) : trimmed
        persist(sessions[index])
    }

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

    // MARK: - Preferences

    private static func loadPreferences() -> RecordingPreferences {
        guard let data = UserDefaults.standard.data(forKey: StoreConst.preferencesKey),
              let saved = try? JSONDecoder().decode(RecordingPreferences.self, from: data)
        else {
            return RecordingPreferences()
        }

        return saved
    }

    private func savePreferences() {
        guard let data = try? JSONEncoder().encode(preferences) else { return }
        UserDefaults.standard.set(data, forKey: StoreConst.preferencesKey)
    }
}
