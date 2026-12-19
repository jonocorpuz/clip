//
//  BodyJoint.swift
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
