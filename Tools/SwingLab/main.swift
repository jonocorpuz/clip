//
//  main.swift
//  SwingLab
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import Foundation

// Swing Lab: runs Clip's detection pipeline on a recorded video, on the Mac.
//
//   swing-lab <video> [output folder] [--fixture <file>]
//
// Prints what the live pipeline would have seen (impact sounds, pose coverage, hand height,
// confirmed swings) and writes a contact sheet of the swing with the skeleton drawn on.

/// Pose frames analysed per second, matching the live tracker
let liveAnalysisRate = 15.0

let arguments = CommandLine.arguments
guard arguments.count >= 2
else {
    print("usage: swing-lab <video> [output folder] [--fixture <file>]")
    exit(1)
}

let videoURL = URL(fileURLWithPath: arguments[1])
let hasOutputFolder = arguments.count >= 3 && !arguments[2].hasPrefix("--")
let outputURL = URL(fileURLWithPath: hasOutputFolder ? arguments[2] : "Tools/SwingLab/output")
try FileManager.default.createDirectory(at: outputURL, withIntermediateDirectories: true)

let source = try await VideoSource(url: videoURL)
print("Video: \(videoURL.lastPathComponent), \(Int(source.frameRate.rounded())) fps, orientation \(source.orientation)")

// MARK: - Pose pass (every frame)

let estimator = PoseEstimator()
var poses: [(time: Double, pose: PoseFrame?)] = []

try await source.forEachFrame { pixels, time in
    poses.append((time, await estimator.pose(in: pixels, orientation: source.orientation, at: time)))
}

let found = poses.filter { $0.pose != nil }.count
print("Pose: golfer found in \(found) of \(poses.count) frames (\(found * 100 / max(poses.count, 1))%)")

// MARK: - Audio pass

final class ImpactLog: @unchecked Sendable {
    var events: [ImpactEvent] = []
}

let impactLog = ImpactLog()
let listener = ImpactListener { impactLog.events.append($0) }
try await source.forEachAudioBuffer { listener.consumeAudio($0) }

print("Impacts heard: \(impactLog.events.count)")
for event in impactLog.events {
    print(String(format: "  %6.3f s  strength %.1fx", event.time, event.strength))
}

// MARK: - Live simulation (15 fps poses + impacts, in time order)

let liveStride = max(1, Int((source.frameRate / liveAnalysisRate).rounded()))
let livePoses = poses.enumerated().filter { $0.offset % liveStride == 0 }.compactMap { $0.element.pose }

var detector = SwingDetector()
var pendingImpacts = impactLog.events.sorted { $0.time < $1.time }
var swings: [DetectedSwing] = []

for pose in livePoses {
    while let next = pendingImpacts.first, next.time <= pose.time {
        detector.add(next)
        pendingImpacts.removeFirst()
    }

    swings += detector.add(pose)
}

print("Swings confirmed: \(swings.count)")
for swing in swings {
    print(String(format: "  address %.2f s, top %.2f s, impact %.3f s", swing.addressTime, swing.topTime, swing.impactTime))
}

// MARK: - Hand height trace

/// Hand height in torso lengths above the hips, as the detector measures it
func handHeight(_ pose: PoseFrame?) -> Double? {
    guard let pose, let hands = pose.hands, let hips = pose.hips, let torso = pose.torsoLength else { return nil }
    return (hips.y - hands.y) / torso
}

let focus = swings.first.map { ($0.addressTime - 0.5, $0.impactTime + 1.0) }
    ?? impactLog.events.first.map { ($0.time - 2.0, $0.time + 1.0) }
    ?? (0, poses.last?.time ?? 0)

print("Hand height (torso lengths above hips), \(String(format: "%.1f", focus.0))–\(String(format: "%.1f", focus.1)) s:")
for entry in poses where entry.time >= focus.0 && entry.time <= focus.1 && Int((entry.time * 10).rounded()) % 1 == 0 {
    let tenth = (entry.time * 10).rounded() / 10
    guard abs(entry.time - tenth) < 0.5 / source.frameRate else { continue }

    let height = handHeight(entry.pose).map { String(format: "%5.2f", $0) } ?? "  -- "
    let bar = handHeight(entry.pose).map { String(repeating: "█", count: max(0, Int(($0 + 0.5) * 10))) } ?? ""
    print(String(format: "  %5.1f s ", tenth) + height + " " + bar)
}

// MARK: - Contact sheet

let sheetTimes = stride(from: focus.0, through: focus.1, by: (focus.1 - focus.0) / 23).map { $0 }
let tiles = sheetTimes.map { time -> (time: Double, caption: String, pose: PoseFrame?) in
    let nearest = poses.min { abs($0.time - time) < abs($1.time - time) }
    let height = handHeight(nearest?.pose).map { String(format: " h%.1f", $0) } ?? " no pose"
    return (time, String(format: "%.2fs", time) + height, nearest?.pose)
}

let sheetURL = outputURL.appendingPathComponent("\(videoURL.deletingPathExtension().lastPathComponent)-skeleton.png")
try await SkeletonRenderer(asset: source.asset).renderSheet(tiles, to: sheetURL)
print("Contact sheet: \(sheetURL.path)")

// MARK: - P1–P10

for (index, swing) in swings.enumerated() {
    let window = poses.filter { $0.time >= swing.impactTime - 2.5 && $0.time <= swing.impactTime + 1.5 }.compactMap(\.pose)
    let positions = PositionDetector().positions(in: window, impactTime: swing.impactTime)

    print("Positions, swing \(index + 1):")
    for position in SwingPosition.allCases {
        let time = positions[position].map { String(format: "%.3f s", $0) } ?? "not found"
        print("  \(position.label.padding(toLength: 4, withPad: " ", startingAt: 0)) \(position.title.padding(toLength: 19, withPad: " ", startingAt: 0)) \(time)")
    }

    let positionTiles = SwingPosition.allCases.compactMap { position -> (time: Double, caption: String, pose: PoseFrame?)? in
        guard let time = positions[position] else { return nil }
        let pose = window.min { abs($0.time - time) < abs($1.time - time) }
        return (time, "\(position.label) \(String(format: "%.2fs", time))", pose)
    }

    let positionsURL = outputURL.appendingPathComponent("\(videoURL.deletingPathExtension().lastPathComponent)-positions-\(index + 1).png")
    try await SkeletonRenderer(asset: source.asset).renderSheet(positionTiles, to: positionsURL, columns: 5)
    print("Position sheet: \(positionsURL.path)")
}

// MARK: - App analyser check

// Runs the exact per-swing analysis the app performs after saving a clip, and compares it with the above
for swing in swings {
    let analysis = try await SwingAnalyzer().analyse(clipURL: videoURL, impactTime: swing.impactTime)
    let summary = SwingPosition.allCases.map { position in
        "\(position.label) " + (analysis.positions[position].map { String(format: "%.2f", $0) } ?? "--")
    }
    print("SwingAnalyzer: \(analysis.poseFrames.count) pose frames; " + summary.joined(separator: ", "))
}

// MARK: - Test fixture export

// `--fixture <file>` writes what the detectors saw as JSON, so a real swing can become a unit test.
// Only the joints the detectors use are kept, rounded, to keep the file small.
if let flagIndex = arguments.firstIndex(of: "--fixture"), flagIndex + 1 < arguments.count {
    let usedJoints: Set<BodyJoint> = [.leftWrist, .rightWrist, .leftShoulder, .rightShoulder, .leftHip, .rightHip]

    func trimmed(_ pose: PoseFrame) -> PoseFrame {
        let round = { (value: Double) in (value * 10_000).rounded() / 10_000 }
        let joints = pose.joints.filter { usedJoints.contains($0.key) }.mapValues {
            PoseJoint(x: round($0.x), y: round($0.y), confidence: (($0.confidence * 100).rounded()) / 100)
        }
        return PoseFrame(time: round(pose.time), joints: joints)
    }

    struct Fixture: Encodable {
        let frameRate: Double
        let impacts: [ImpactEvent]
        let livePoses: [PoseFrame]
        let swingPoses: [PoseFrame]
    }

    let impact = swings.first?.impactTime ?? 0
    let fixture = Fixture(
        frameRate: source.frameRate,
        impacts: impactLog.events,
        livePoses: livePoses.map(trimmed),
        swingPoses: poses.filter { $0.time >= impact - 2.5 && $0.time <= impact + 1.5 }.compactMap(\.pose).map(trimmed)
    )

    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    let fixtureURL = URL(fileURLWithPath: arguments[flagIndex + 1])
    try encoder.encode(fixture).write(to: fixtureURL)
    print("Fixture: \(fixtureURL.path)")
}
