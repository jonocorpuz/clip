//
//  RealSwingTests.swift
//  ClipTests
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import Foundation
import Testing
@testable import Clip

/// Replays a real down-the-line range swing through the detectors
///
/// The fixture was exported by Swing Lab (`--fixture`) from a 60 fps iPhone video: the poses the live
/// tracker would have seen, the full-rate poses around the swing, and every sound the listener flagged.
/// Expected times were checked by eye against the video frames.
@Suite("Real range swing")
struct RealSwingTests {

    /// The impact sound, located in the audio waveform
    private let trueImpact = 7.315

    /// Allowed error when matching a checkpoint to the frame chosen by eye, in seconds (~2 frames at 60 fps)
    private let tolerance = 0.035

    @Test("Exactly one swing is confirmed, at the real impact")
    func detectsTheSwing() throws {
        let fixture = try SwingFixture.load("range-swing-dtl")

        var detector = SwingDetector()
        var pending = fixture.impacts.sorted { $0.time < $1.time }
        var swings: [DetectedSwing] = []

        for pose in fixture.livePoses {
            while let next = pending.first, next.time <= pose.time {
                detector.add(next)
                pending.removeFirst()
            }

            swings += detector.add(pose)
        }

        let swing = try #require(swings.first)
        #expect(swings.count == 1, "Other sounds in the clip must not become swings")
        #expect(abs(swing.impactTime - trueImpact) < 0.01)
    }

    @Test("P1–P10 land on the frames checked by eye")
    func findsThePositions() throws {
        let fixture = try SwingFixture.load("range-swing-dtl")
        let impact = try #require(fixture.impacts.first { abs($0.time - trueImpact) < 0.05 }).time

        let positions = PositionDetector().positions(in: fixture.swingPoses, impactTime: impact)

        let expected: [SwingPosition: Double] = [
            .p2: 6.17, .p3: 6.37, .p4: 6.77, .p5: 7.19, .p6: 7.24,
            .p7: 7.32, .p8: 7.37, .p9: 7.46, .p10: 7.75
        ]

        for (position, time) in expected {
            let found = try #require(positions[position], "\(position.label) not found")
            #expect(abs(found - time) <= tolerance, "\(position.label) at \(found), expected \(time)")
        }

        // Address can be any still frame before the takeaway, which starts at ~6.0 s
        let address = try #require(positions[.p1])
        #expect(address < 6.05)
    }

    @Test("Checkpoints come in swing order")
    func positionsAreOrdered() throws {
        let fixture = try SwingFixture.load("range-swing-dtl")
        let positions = PositionDetector().positions(in: fixture.swingPoses, impactTime: trueImpact)

        let times = SwingPosition.allCases.compactMap { positions[$0] }
        #expect(times.count == SwingPosition.allCases.count)
        #expect(times == times.sorted())
    }
}

/// A recorded swing exported by Swing Lab
struct SwingFixture: Decodable {
    let frameRate: Double
    let impacts: [ImpactEvent]
    let livePoses: [PoseFrame]
    let swingPoses: [PoseFrame]

    /// Loads `Fixtures/<name>.json` from the test bundle
    static func load(_ name: String) throws -> SwingFixture {
        let url = try #require(Bundle(for: BundleToken.self).url(forResource: name, withExtension: "json"))
        return try JSONDecoder().decode(SwingFixture.self, from: Data(contentsOf: url))
    }

    /// Anchors `Bundle(for:)` to the test bundle
    private final class BundleToken {}
}
