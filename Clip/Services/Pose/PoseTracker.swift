//
//  PoseTracker.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import CoreMedia
import Vision
import os

/// Finds the golfer's body pose in the live camera feed
///
/// Runs Vision's human body pose request on a throttled subset of frames and reports the primary
/// golfer (the tallest, most central person) through `onPose`.
///
/// - Note: Not main-actor isolated. `onPose` is called from a `Task`, never the capture queue
nonisolated final class PoseTracker: SampleBufferConsumer, @unchecked Sendable {

    // MARK: - Constants

    private struct PoseConst {
        /// Target analysis rate, regardless of capture frame rate
        static let analysisFramesPerSecond = 15
        /// A joint must be at least this confident to count towards a person's score
        static let minimumJointConfidence: Float = 0.3
        /// Fewer confident joints than this means nobody usable is in frame
        static let minimumConfidentJoints = 6
        /// Buffers from the back camera are landscape while the phone is held upright
        static let orientation: CGImagePropertyOrientation = .right
    }

    // MARK: - State

    private let onPose: @Sendable (PoseFrame?) -> Void
    private let frameStride: Int
    private let request = DetectHumanBodyPoseRequest()
    private let queue = DispatchQueue(label: "Clip.PoseTracker")
    private let logger = Logger(subsystem: "Clip", category: "PoseTracker")

    /// Both only touched on `queue`
    private var frameCount = 0
    private var isBusy = false

    /// - Parameters:
    ///   - captureFrameRate: Frames per second the camera delivers, used to pick every Nth frame
    ///   - onPose: Receives the primary golfer's pose, or `nil` when nobody usable is in frame
    init(captureFrameRate: Int, onPose: @escaping @Sendable (PoseFrame?) -> Void) {
        self.frameStride = max(1, captureFrameRate / PoseConst.analysisFramesPerSecond)
        self.onPose = onPose
    }

    // MARK: - SampleBufferConsumer

    func consumeVideo(_ sampleBuffer: CMSampleBuffer) {
        nonisolated(unsafe) let sampleBuffer = sampleBuffer
        queue.async {
            self.frameCount += 1
            guard self.frameCount % self.frameStride == 0, !self.isBusy else { return }
            guard let image = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

            self.isBusy = true
            nonisolated(unsafe) let pixelBuffer = image
            let time = sampleBuffer.presentationTimeStamp.seconds
            Task {
                let pose = await self.analyse(pixelBuffer, at: time)
                self.queue.async {
                    self.isBusy = false
                    self.onPose(pose)
                }
            }
        }
    }

    func consumeAudio(_ sampleBuffer: CMSampleBuffer) {}

    // MARK: - Analysis

    /// Runs Vision on one frame, returning `nil` on failure or when nobody usable is in frame
    private func analyse(_ pixelBuffer: CVPixelBuffer, at time: Double) async -> PoseFrame? {
        do {
            let observations: [HumanBodyPoseObservation] = try await request.perform(
                on: pixelBuffer,
                orientation: PoseConst.orientation
            )
            return primaryGolfer(in: observations, at: time)
        }

        catch {
            logger.debug("Pose request failed: \(error.localizedDescription)")
            return nil
        }
    }

    /// Picks the tallest, most central person and converts them to a `PoseFrame`
    private func primaryGolfer(in observations: [HumanBodyPoseObservation], at time: Double) -> PoseFrame? {
        var best: (score: Double, frame: PoseFrame)?

        for observation in observations {
            var joints: [BodyJoint: PoseJoint] = [:]
            for (name, joint) in observation.allJoints() {
                guard let bodyJoint = BodyJoint(visionName: name) else { continue }
                // Vision's origin is bottom-left; PoseFrame's is top-left
                joints[bodyJoint] = PoseJoint(x: joint.location.x, y: 1 - joint.location.y, confidence: joint.confidence)
            }

            let confident = joints.values.filter { $0.confidence >= PoseConst.minimumJointConfidence }
            guard confident.count >= PoseConst.minimumConfidentJoints,
                  let top = confident.map(\.y).min(),
                  let bottom = confident.map(\.y).max() else { continue }

            let centreX = confident.map(\.x).reduce(0, +) / Double(confident.count)
            let score = (bottom - top) * (1 - abs(centreX - 0.5))
            if score > (best?.score ?? 0) {
                best = (score, PoseFrame(time: time, joints: joints))
            }
        }
        return best?.frame
    }
}

// MARK: - Joint Mapping

private extension BodyJoint {
    /// The matching joint for a Vision joint name, or `nil` for joints Clip ignores (ears, eyes)
    nonisolated init?(visionName: HumanBodyPoseObservation.JointName) {
        switch visionName {
        case .nose: self = .nose
        case .neck: self = .neck
        case .leftShoulder: self = .leftShoulder
        case .rightShoulder: self = .rightShoulder
        case .leftElbow: self = .leftElbow
        case .rightElbow: self = .rightElbow
        case .leftWrist: self = .leftWrist
        case .rightWrist: self = .rightWrist
        case .root: self = .root
        case .leftHip: self = .leftHip
        case .rightHip: self = .rightHip
        case .leftKnee: self = .leftKnee
        case .rightKnee: self = .rightKnee
        case .leftAnkle: self = .leftAnkle
        case .rightAnkle: self = .rightAnkle
        default: return nil
        }
    }
}
