//
//  PositionDetector.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import Foundation

/// Finds the P1–P10 checkpoints in a swing from the golfer's hand height
///
/// Down-the-line, most checkpoints are moments when the hands cross a landmark height:
///
/// | Position | Moment |
/// | :--- | :--- |
/// | P1 | Last frame before the hands start rising |
/// | P2 / P6 / P8 | Hands cross hip height (back / down / through) |
/// | P3 / P5 / P9 | Hands cross shoulder height (back / down / through) |
/// | P4 | Hands at their highest |
/// | P7 | The impact sound |
/// | P10 | Hands settle after the follow-through |
///
/// Crossing times are interpolated between frames, then snapped to the nearest real frame so each
/// checkpoint has a still to show.
///
/// - Note: Pure logic; feed it full-rate pose frames covering address through the finish
nonisolated struct PositionDetector {

    // MARK: - Constants

    private struct PositionConst {
        /// Hand height that marks shaft-parallel positions (hip height)
        static let hipHeight: Double = 0

        /// Hand height that marks arm-parallel positions (roughly shoulder height)
        static let shoulderHeight: Double = 0.9

        /// Rise above the address height that counts as the takeaway having started
        static let takeawayRise: Double = 0.05

        /// Hand speed, in torso lengths per second, below which the finish counts as settled
        static let settledSpeed: Double = 0.6

        /// Earliest the finish can settle after impact, in seconds
        static let earliestFinish: Double = 0.3

        /// Span hand speed is measured over, so frame-to-frame tracking jitter doesn't count as motion
        static let speedSpan: Double = 0.15
    }

    /// One frame's hand height
    private struct Sample {
        let time: Double
        let height: Double
    }

    // MARK: - Detection

    /// Times of each checkpoint, in the same clock as the frames
    ///
    /// - Parameters:
    ///   - frames: Pose frames in time order, ideally every frame of the clip
    ///   - impactTime: Time of the impact sound
    /// - Returns: Checkpoints that could be found; missing ones are left out
    func positions(in frames: [PoseFrame], impactTime: Double) -> [SwingPosition: Double] {
        let samples = frames.compactMap { frame in
            frame.handHeight.map { Sample(time: frame.time, height: $0) }
        }

        let backswing = samples.filter { $0.time < impactTime }
        let throughswing = samples.filter { $0.time > impactTime }

        guard let top = backswing.max(by: { $0.height < $1.height })
        else {
            return [.p7: impactTime]
        }

        let beforeTop = backswing.filter { $0.time <= top.time }
        let downswing = backswing.filter { $0.time >= top.time }

        var found: [SwingPosition: Double] = [.p4: top.time, .p7: impactTime]
        found[.p1] = address(in: beforeTop)
        found[.p2] = crossing(PositionConst.hipHeight, in: beforeTop, rising: true)
        found[.p3] = crossing(PositionConst.shoulderHeight, in: beforeTop, rising: true)
        found[.p5] = crossing(PositionConst.shoulderHeight, in: downswing, rising: false)
        found[.p6] = crossing(PositionConst.hipHeight, in: downswing, rising: false)
        found[.p8] = crossing(PositionConst.hipHeight, in: throughswing, rising: true)
        found[.p9] = crossing(PositionConst.shoulderHeight, in: throughswing, rising: true)
        found[.p10] = finish(in: throughswing, after: impactTime)

        return found.mapValues { nearestFrameTime(to: $0, in: frames) }
    }

    // MARK: - Checkpoints

    /// Last frame before the hands rise out of their address height
    private func address(in samples: [Sample]) -> Double? {
        guard let lowest = samples.map(\.height).min() else { return nil }

        let still = samples.filter { $0.height <= lowest + PositionConst.takeawayRise }
        return still.last?.time
    }

    /// First moment the hands pass `level` in the given direction, interpolated between frames
    private func crossing(_ level: Double, in samples: [Sample], rising: Bool) -> Double? {
        for (previous, current) in zip(samples, samples.dropFirst()) {
            let crossed = rising
                ? previous.height < level && current.height >= level
                : previous.height > level && current.height <= level

            if crossed {
                let fraction = (level - previous.height) / (current.height - previous.height)
                return previous.time + fraction * (current.time - previous.time)
            }
        }

        return nil
    }

    /// First moment after the follow-through that the hands stop moving
    private func finish(in samples: [Sample], after impactTime: Double) -> Double? {
        let candidates = samples.filter { $0.time - impactTime >= PositionConst.earliestFinish }

        let settled = candidates.first { sample in
            guard let later = samples.first(where: { $0.time >= sample.time + PositionConst.speedSpan }) else { return false }
            let speed = abs(later.height - sample.height) / (later.time - sample.time)
            return speed <= PositionConst.settledSpeed
        }

        return settled?.time
    }

    /// Snaps a time to the closest frame so the checkpoint has an exact still
    private func nearestFrameTime(to time: Double, in frames: [PoseFrame]) -> Double {
        return frames.min { abs($0.time - time) < abs($1.time - time) }?.time ?? time
    }
}
