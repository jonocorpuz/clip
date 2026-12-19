//
//  PoseFrame.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import Foundation

/// Body joints Clip tracks, mirroring Vision's human body pose joints
///
/// - Note: "left" and "right" are the golfer's own left and right, not the image's
nonisolated enum BodyJoint: String, CaseIterable, Codable, CodingKeyRepresentable, Sendable {
    case nose, neck
    case leftShoulder, rightShoulder
    case leftElbow, rightElbow
    case leftWrist, rightWrist
    case root
    case leftHip, rightHip
    case leftKnee, rightKnee
    case leftAnkle, rightAnkle
}

/// One joint's position in the upright (portrait) image
///
/// - Note: Normalized 0...1 with the origin at the top-left and y pointing down, matching SwiftUI drawing
nonisolated struct PoseJoint: Codable, Hashable, Sendable {
    let x: Double
    let y: Double
    let confidence: Float
}

/// The primary golfer's pose in a single video frame
///
/// - Note: `time` is seconds on the capture clock, the same clock as audio timestamps and `ImpactEvent.time`
nonisolated struct PoseFrame: Codable, Hashable, Sendable {
    let time: Double
    let joints: [BodyJoint: PoseJoint]

    private struct PoseConst {
        /// Joints below this confidence are treated as missing
        static let minimumConfidence: Float = 0.3
    }

    /// A joint, if Vision was confident enough about it
    func joint(_ name: BodyJoint) -> PoseJoint? {
        guard let joint = joints[name], joint.confidence >= PoseConst.minimumConfidence else { return nil }
        return joint
    }

    /// Midpoint of two joints, or whichever one is visible if only one is
    ///
    /// - Note: Down-the-line, the far-side joint is often hidden, so one side is accepted on its own
    func midpoint(_ first: BodyJoint, _ second: BodyJoint) -> (x: Double, y: Double)? {
        switch (joint(first), joint(second)) {
        case let (a?, b?): return ((a.x + b.x) / 2, (a.y + b.y) / 2)
        case let (a?, nil): return (a.x, a.y)
        case let (nil, b?): return (b.x, b.y)
        case (nil, nil): return nil
        }
    }

    /// Centre of the hands
    var hands: (x: Double, y: Double)? {
        return midpoint(.leftWrist, .rightWrist)
    }

    var shoulders: (x: Double, y: Double)? {
        return midpoint(.leftShoulder, .rightShoulder)
    }

    var hips: (x: Double, y: Double)? {
        return midpoint(.leftHip, .rightHip)
    }

    /// Vertical distance from shoulders to hips, used to scale every other measurement
    var torsoLength: Double? {
        guard let shoulders, let hips else { return nil }
        let length = hips.y - shoulders.y
        return length > 0 ? length : nil
    }

    /// How high the hands are, in torso lengths above the hips
    ///
    /// - Note: 0 is hip height and 1 is roughly shoulder height. At address the hands sit a little below 0
    var handHeight: Double? {
        guard let hands, let hips, let torsoLength else { return nil }

        // Image y points down, so "above the hips" is hips.y minus hands.y
        return (hips.y - hands.y) / torsoLength
    }
}
