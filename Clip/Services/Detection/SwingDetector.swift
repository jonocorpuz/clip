//
//  SwingDetector.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import Foundation

/// Decides whether an impact sound belongs to the golfer in frame
///
/// At a driving range most impact sounds come from neighbouring bays. An impact only counts
/// when the tracked golfer's hands tell the same story around it:
///
/// 1. **Top:** shortly before the impact, the hands were up near or above the shoulders
/// 2. **Downswing:** the hands came down fast just before the sound. This is what separates a
///    swing from slowly lowering the club out of a held finish
/// 3. **Impact:** at the moment of the sound, the hands are back down near the hips
/// 4. **Address:** before the top, the hands were low and still (used for timing; not required)
///
/// Hand height is measured in torso lengths above the hips, so it doesn't depend on how far
/// away the camera is.
///
/// - Note: Pure logic with no camera or threading, so it can be tested with synthetic poses
nonisolated struct SwingDetector {

    // MARK: - Constants

    private struct DetectorConst {
        /// Hand height (torso lengths above the hips) that counts as reaching the top
        static let topHeight: Double = 0.8

        /// Hand height at or below which the hands count as back down at impact
        static let impactHeight: Double = 0.5

        /// Hand height at or below which the golfer can be at address
        static let addressHeight: Double = 0.4

        /// How long before impact the top may happen, in seconds (slow tempo ... fast tempo)
        static let topWindow: ClosedRange<Double> = 0.1...1.6

        /// Where to look for the downswing, in seconds before ... after the sound
        static let downswingWindow: ClosedRange<Double> = -0.5...0.1

        /// Slowest hand drop that counts as a downswing, in torso lengths per second
        ///
        /// - Note: A real downswing measured ~11; lowering the club from a held finish measured ~1.4
        static let downswingSpeed: Double = 4.0

        /// How close to the sound the hands must be low, in seconds before ... after
        static let impactWindow: ClosedRange<Double> = -0.25...0.3

        /// How far back before the top to look for address, in seconds
        static let addressLookback: Double = 3.0

        /// Largest hand movement between frames, in torso lengths, that still counts as still
        static let stillMovement: Double = 0.08

        /// Wait this long after an impact for pose frames to arrive before judging it
        static let confirmDelay: Double = 0.35

        /// Impacts older than this with no pose to judge them are discarded
        static let staleImpact: Double = 2.0

        /// Minimum time between two confirmed swings
        static let swingCooldown: Double = 2.0

        /// Pose history kept, in seconds
        static let historyLength: Double = 5.0
    }

    // MARK: - State

    private var history: [PoseFrame] = []
    private var pendingImpacts: [ImpactEvent] = []
    private var lastSwingTime = -Double.infinity

    // MARK: - Input

    /// Records a sound that might be an impact; it's judged once enough pose frames have arrived
    mutating func add(_ impact: ImpactEvent) {
        pendingImpacts.append(impact)
    }

    /// Records the golfer's pose and judges any impacts that are now ready
    ///
    /// - Returns: Swings confirmed by this frame, usually none
    mutating func add(_ frame: PoseFrame) -> [DetectedSwing] {
        history.append(frame)
        history.removeAll { frame.time - $0.time > DetectorConst.historyLength }

        var confirmed: [DetectedSwing] = []
        var stillWaiting: [ImpactEvent] = []

        for impact in pendingImpacts {
            if frame.time < impact.time + DetectorConst.confirmDelay {
                stillWaiting.append(impact)
            }

            else if let swing = evaluate(impact) {
                confirmed.append(swing)
                lastSwingTime = impact.time
            }
        }

        pendingImpacts = stillWaiting.filter { frame.time - $0.time < DetectorConst.staleImpact }
        return confirmed
    }

    /// Clears all history, e.g. after the camera restarts
    mutating func reset() {
        history.removeAll()
        pendingImpacts.removeAll()
        lastSwingTime = -Double.infinity
    }

    // MARK: - Evaluation

    /// Checks one impact against the pose history around it
    private func evaluate(_ impact: ImpactEvent) -> DetectedSwing? {
        guard impact.time - lastSwingTime >= DetectorConst.swingCooldown else { return nil }

        let t = impact.time

        // 1. The hands reached the top shortly before the sound
        let backswing = samples(from: t - DetectorConst.topWindow.upperBound, to: t - DetectorConst.topWindow.lowerBound)
        guard let top = backswing.max(by: { $0.height < $1.height }),
              top.height >= DetectorConst.topHeight
        else {
            return nil
        }

        // 2. The hands came down fast just before the sound
        let downswing = samples(from: t + DetectorConst.downswingWindow.lowerBound, to: t + DetectorConst.downswingWindow.upperBound)
        guard fastestDrop(in: downswing) >= DetectorConst.downswingSpeed
        else {
            return nil
        }

        // 3. The hands were back down by the sound
        let strike = samples(from: t + DetectorConst.impactWindow.lowerBound, to: t + DetectorConst.impactWindow.upperBound)
        guard let lowest = strike.min(by: { $0.height < $1.height }),
              lowest.height <= DetectorConst.impactHeight
        else {
            return nil
        }

        // 4. Address: the last moment the hands were low and still before the top
        let setup = samples(from: top.time - DetectorConst.addressLookback, to: top.time)
        let addressTime = lastStillLowTime(in: setup) ?? setup.first?.time ?? top.time

        return DetectedSwing(addressTime: addressTime, topTime: top.time, impactTime: t)
    }

    /// Fastest downward hand speed between consecutive samples, in torso lengths per second
    private func fastestDrop(in samples: [HandSample]) -> Double {
        let speeds = zip(samples, samples.dropFirst()).compactMap { previous, current -> Double? in
            let elapsed = current.time - previous.time
            guard elapsed > 0 else { return nil }
            return (previous.height - current.height) / elapsed
        }

        return speeds.max() ?? 0
    }

    /// Latest frame where the hands were low and had barely moved since the previous frame
    private func lastStillLowTime(in samples: [HandSample]) -> Double? {
        let pairs = zip(samples, samples.dropFirst())

        let still = pairs.filter { previous, current in
            let movement = hypot(current.x - previous.x, current.height - previous.height)
            return current.height <= DetectorConst.addressHeight && movement <= DetectorConst.stillMovement
        }

        return still.last?.1.time
    }

    // MARK: - Hand samples

    /// The hands' position in one frame, in torso lengths relative to the hips
    private struct HandSample {
        let time: Double

        /// Sideways offset from the hips
        let x: Double

        /// Height above the hips; 1.0 is roughly shoulder height
        let height: Double
    }

    /// Hand samples for every usable frame in a time range
    private func samples(from start: Double, to end: Double) -> [HandSample] {
        return history.compactMap { frame in
            guard frame.time >= start, frame.time <= end,
                  let hands = frame.hands,
                  let hips = frame.hips,
                  let torso = frame.torsoLength
            else {
                return nil
            }

            // Image y points down, so "above the hips" is hips.y minus hands.y
            return HandSample(time: frame.time,
                              x: (hands.x - hips.x) / torso,
                              height: (hips.y - hands.y) / torso)
        }
    }
}
