//
//  PoseTracker.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import CoreMedia
import ImageIO

/// Follows the golfer's body pose in the live camera feed
///
/// Samples about 15 frames per second from whatever rate the camera runs at, and skips frames
/// while an analysis is still running so work never piles up. The pose itself comes from `PoseEstimator`.
///
/// - Note: Not main-actor isolated. `onPose` is called on the tracker's own queue
nonisolated final class PoseTracker: SampleBufferConsumer, @unchecked Sendable {

    // MARK: - Constants

    private struct TrackerConst {
        /// Target analysis rate, regardless of capture frame rate
        static let analysisFramesPerSecond = 15

        /// Buffers from the back camera are landscape while the phone is held upright
        static let orientation: CGImagePropertyOrientation = .right
    }

    // MARK: - Properties

    private let estimator = PoseEstimator()
    private let onPose: @Sendable (PoseFrame?) -> Void
    private let frameStride: Int
    private let queue = DispatchQueue(label: "clip.pose-tracker")

    /// Both only touched on `queue`
    private var frameCount = 0
    private var isBusy = false

    // MARK: - Lifecycle

    /// - Parameters:
    ///   - captureFrameRate: Frames per second the camera delivers, used to pick every Nth frame
    ///   - onPose: Receives the primary golfer's pose, or `nil` when nobody usable is in frame
    init(captureFrameRate: Int, onPose: @escaping @Sendable (PoseFrame?) -> Void) {
        self.frameStride = max(1, captureFrameRate / TrackerConst.analysisFramesPerSecond)
        self.onPose = onPose
    }

    // MARK: - SampleBufferConsumer

    func consumeVideo(_ sampleBuffer: CMSampleBuffer) {
        // Sample buffers are immutable once delivered, so handing one to the queue is safe
        nonisolated(unsafe) let sampleBuffer = sampleBuffer

        queue.async { [self] in
            frameCount += 1

            guard frameCount % frameStride == 0, !isBusy,
                  let image = CMSampleBufferGetImageBuffer(sampleBuffer)
            else {
                return
            }

            isBusy = true
            nonisolated(unsafe) let pixelBuffer = image
            let time = sampleBuffer.presentationTimeStamp.seconds

            Task {
                let pose = await self.estimator.pose(in: pixelBuffer, orientation: TrackerConst.orientation, at: time)

                self.queue.async { [self] in
                    isBusy = false
                    onPose(pose)
                }
            }
        }
    }

    func consumeAudio(_ sampleBuffer: CMSampleBuffer) {}
}
