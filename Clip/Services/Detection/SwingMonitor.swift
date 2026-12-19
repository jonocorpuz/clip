//
//  SwingMonitor.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import CoreMedia
import os

/// Watches the live feed and reports swings as they happen
///
/// Combines the three detection pieces: `PoseTracker` follows the golfer, `ImpactListener`
/// hears strikes, and `SwingDetector` decides which strikes belong to the golfer.
///
/// - Note: The detector is only touched on this monitor's serial queue
nonisolated final class SwingMonitor: SampleBufferConsumer, @unchecked Sendable {

    // MARK: - Constants

    private struct MonitorConst {
        /// Consecutive empty pose frames before the golfer counts as gone (~1 s at 15 fps)
        static let framesUntilLost = 15
    }

    // MARK: - Properties

    private let queue = DispatchQueue(label: "clip.swing-monitor")
    private let logger = Logger(subsystem: "Clip", category: "SwingMonitor")
    private let onSwing: @Sendable (DetectedSwing, _ latestPoseTime: Double) -> Void
    private let onStatus: @Sendable (GolferStatus) -> Void

    // Created in init once `self` can be captured, then never replaced
    private var poseTracker: PoseTracker!
    private var impactListener: ImpactListener!
    private var detector = SwingDetector()
    private var status = GolferStatus.searching
    private var missedFrames = 0

    // MARK: - Lifecycle

    /// - Parameters:
    ///   - captureFrameRate: Camera frame rate, so pose tracking can sample ~15 fps from it
    ///   - onSwing: Called for each confirmed swing, with the time of the newest pose frame
    ///   - onStatus: Called when the golfer comes into or leaves the frame
    init(captureFrameRate: Int,
         onSwing: @escaping @Sendable (DetectedSwing, _ latestPoseTime: Double) -> Void,
         onStatus: @escaping @Sendable (GolferStatus) -> Void) {

        self.onSwing = onSwing
        self.onStatus = onStatus

        poseTracker = PoseTracker(captureFrameRate: captureFrameRate) { [weak self] pose in
            self?.queue.async { self?.handle(pose) }
        }

        impactListener = ImpactListener { [weak self] impact in
            self?.queue.async { self?.detector.add(impact) }
        }
    }

    // MARK: - SampleBufferConsumer

    func consumeVideo(_ sampleBuffer: CMSampleBuffer) {
        poseTracker.consumeVideo(sampleBuffer)
    }

    func consumeAudio(_ sampleBuffer: CMSampleBuffer) {
        impactListener.consumeAudio(sampleBuffer)
    }

    // MARK: - Pose handling

    private func handle(_ pose: PoseFrame?) {
        guard let pose
        else {
            missedFrames += 1

            if missedFrames >= MonitorConst.framesUntilLost {
                update(.searching)
            }

            return
        }

        missedFrames = 0
        update(.found)

        for swing in detector.add(pose) {
            logger.info("Swing confirmed, impact at \(swing.impactTime, format: .fixed(precision: 3))")
            onSwing(swing, pose.time)
        }
    }

    private func update(_ newStatus: GolferStatus) {
        guard newStatus != status else { return }
        status = newStatus
        onStatus(newStatus)
    }
}
