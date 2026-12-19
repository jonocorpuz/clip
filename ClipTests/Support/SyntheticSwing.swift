//
//  SyntheticSwing.swift
//  ClipTests
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import Foundation
@testable import Clip

/// Builds fake pose frames for a golfer whose hands follow a chosen height curve
///
/// The body is fixed (hips at y 0.6, shoulders at y 0.35, so one torso length is 0.25) and only the
/// hands move, which is all the detectors look at. Heights are in torso lengths above the hips.
enum SyntheticSwing {

    private struct BodyConst {
        static let hipY = 0.6
        static let shoulderY = 0.35
        static let torso = hipY - shoulderY
        static let confidence: Float = 0.9

        /// Matches the live tracker's analysis rate
        static let framesPerSecond = 15.0
    }

    /// A pose with the hands at `height` torso lengths above the hips
    static func frame(at time: Double, handHeight height: Double) -> PoseFrame {
        func joint(_ y: Double) -> PoseJoint {
            return PoseJoint(x: 0.5, y: y, confidence: BodyConst.confidence)
        }

        let handY = BodyConst.hipY - height * BodyConst.torso

        return PoseFrame(time: time, joints: [
            .leftHip: joint(BodyConst.hipY), .rightHip: joint(BodyConst.hipY),
            .leftShoulder: joint(BodyConst.shoulderY), .rightShoulder: joint(BodyConst.shoulderY),
            .leftWrist: joint(handY), .rightWrist: joint(handY)
        ])
    }

    /// Hand height through a full swing, shaped like the real range swing in the fixture
    ///
    /// ~0.7 s backswing up to 1.9, ~0.3 s downswing, fast release, then a held finish at 1.3.
    static func handHeight(at time: Double, impact: Double) -> Double {
        let top = impact - 0.3
        let takeaway = top - 0.7

        if time < takeaway { return -0.3 }
        if time < top { return -0.3 + 2.2 * (time - takeaway) / 0.7 }
        if time < impact { return 1.9 - 2.2 * (time - top) / 0.3 }
        if time < impact + 0.3 { return -0.3 + 1.6 * (time - impact) / 0.3 }
        return 1.3
    }

    /// Feeds a detector live-rate frames and impacts in time order, returning every confirmed swing
    ///
    /// - Parameter height: Hand height at a time, or `nil` when nobody is in frame
    static func run(duration: Double, impacts: [Double], height: (Double) -> Double?) -> [DetectedSwing] {
        var detector = SwingDetector()
        var pending = impacts.sorted()
        var confirmed: [DetectedSwing] = []

        for time in stride(from: 0.0, to: duration, by: 1 / BodyConst.framesPerSecond) {
            while let next = pending.first, next <= time {
                detector.add(ImpactEvent(time: next, strength: 10))
                pending.removeFirst()
            }

            if let handHeight = height(time) {
                confirmed += detector.add(frame(at: time, handHeight: handHeight))
            }
        }

        return confirmed
    }
}
