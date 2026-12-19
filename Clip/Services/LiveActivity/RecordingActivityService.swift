//
//  RecordingActivityService.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import ActivityKit
import Foundation
import os

/// Shows the recording session in the Dynamic Island and on the Lock Screen
///
/// Wraps ActivityKit's single recording `Activity`. The store tells it when a session starts, when a
/// swing is saved or the club changes, and when the session ends.
///
/// - Note: Does nothing if the user has turned Live Activities off for Clip
@MainActor
final class RecordingActivityService {
    static let shared = RecordingActivityService()

    private var activity: Activity<RecordingActivityAttributes>?
    private var state = RecordingActivityAttributes.ContentState(swingCount: 0, clubLabel: nil, justSavedSwing: false)
    private var clearFlashTask: Task<Void, Never>?
    private let logger = Logger(subsystem: "Clip", category: "LiveActivity")

    private struct ActivityConst {
        /// How long the island says "Swing saved" before going back to the count
        static let flashSeconds: Double = 4
    }

    private init() {}

    // MARK: - Lifecycle

    /// Starts the Live Activity for a session that has just begun recording
    func start(for session: Session, club: Club?) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        end()

        let attributes = RecordingActivityAttributes(sessionName: session.name, startedAt: session.startedAt)
        state = .init(swingCount: session.swings.count, clubLabel: club?.shortLabel, justSavedSwing: false)

        do {
            activity = try Activity.request(attributes: attributes, content: .init(state: state, staleDate: nil))
        }

        catch {
            logger.error("Couldn't start Live Activity: \(error.localizedDescription)")
        }
    }

    /// Ends the Live Activity straight away
    func end() {
        clearFlashTask?.cancel()

        guard let activity else { return }
        self.activity = nil

        let finalState = state
        Task {
            await activity.end(.init(state: finalState, staleDate: nil), dismissalPolicy: .immediate)
        }
    }

    // MARK: - Updates

    /// Bumps the swing count and briefly flashes "Swing saved", expanding the island if Clip isn't on screen
    func swingSaved(totalSwings: Int) {
        state.swingCount = totalSwings
        state.justSavedSwing = true

        let alert = AlertConfiguration(title: "Swing saved", body: "Swing \(totalSwings) is in your session.", sound: .default)
        push(alert: alert)

        clearFlashTask?.cancel()
        clearFlashTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(ActivityConst.flashSeconds))
            guard !Task.isCancelled, let self else { return }

            self.state.justSavedSwing = false
            self.push()
        }
    }

    /// Shows a newly selected club
    func clubChanged(to club: Club?) {
        state.clubLabel = club?.shortLabel
        push()
    }

    // MARK: - Helpers

    private func push(alert: AlertConfiguration? = nil) {
        guard let activity else { return }

        let content = ActivityContent(state: state, staleDate: nil)
        Task {
            await activity.update(content, alertConfiguration: alert)
        }
    }
}
