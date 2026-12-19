//
//  main.swift
//  SwingLab
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import Foundation

// Swing Lab: runs Clip's detection pipeline on a recorded video, on the Mac.
//
//   swift-lab <video> [output folder]
//
// Prints what the live pipeline would have seen (impact sounds, pose coverage, hand height,
// confirmed swings) and writes a contact sheet of the swing with the skeleton drawn on.

/// Pose frames analysed per second, matching the live tracker
let liveAnalysisRate = 15.0

let arguments = CommandLine.arguments
guard arguments.count >= 2
else {
    print("usage: swing-lab <video> [output folder]")
    exit(1)
}

let videoURL = URL(fileURLWithPath: arguments[1])
let outputURL = URL(fileURLWithPath: arguments.count >= 3 ? arguments[2] : "Tools/SwingLab/output")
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
