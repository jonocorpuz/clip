//
//  PoseEstimator.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import CoreVideo
import ImageIO
import Vision
import os

/// Finds the primary golfer's pose in a single image
///
/// Wraps Vision's human body pose request and converts its result to a `PoseFrame`. When several
/// people are visible (a busy driving range), the golfer is the tallest, most central person.
///
/// - Note: Stateless apart from the reusable request, so the live tracker and offline analysis share it
nonisolated struct PoseEstimator: Sendable {

    // MARK: - Constants

    private struct PoseConst {
        /// A joint must be at least this confident to count towards a person's score
        static let minimumJointConfidence: Float = 0.3

        /// Fewer confident joints than this means nobody usable is in frame
        static let minimumConfidentJoints = 6
    }

    // MARK: - Properties

    private let request = DetectHumanBodyPoseRequest()
    private let logger = Logger(subsystem: "Clip", category: "PoseEstimator")

    // MARK: - Estimation

    /// The golfer's pose in one image
    ///
    /// - Parameters:
    ///   - pixelBuffer: The frame, as delivered by the camera or read from a file
    ///   - orientation: How to rotate the buffer so the golfer is upright
    ///   - time: Timestamp to stamp on the returned frame, in seconds
    /// - Returns: `nil` if Vision fails or nobody usable is in frame
    func pose(in pixelBuffer: CVPixelBuffer, orientation: CGImagePropertyOrientation, at time: Double) async -> PoseFrame? {
        do {
            let observations = try await request.perform(on: pixelBuffer, orientation: orientation)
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
                  let bottom = confident.map(\.y).max()
            else {
                continue
            }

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
