//
//  SwingDetectorTests.swift
//  ClipTests
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import Testing
@testable import Clip

/// Scenarios a driving-range session throws at the swing detector
@Suite("Swing detector")
struct SwingDetectorTests {

    private let impact = 2.5

    @Test("A real swing with an impact sound is confirmed")
    func realSwing() throws {
        let swings = SyntheticSwing.run(duration: 6, impacts: [impact]) { SyntheticSwing.handHeight(at: $0, impact: impact) }

        let swing = try #require(swings.first)
        #expect(swings.count == 1)
        #expect(swing.impactTime == impact)
        #expect(swing.topTime < impact)
        #expect(swing.addressTime < swing.topTime)
    }

    @Test("A neighbour's shot is ignored while the golfer stands still")
    func neighbourShot() {
        let swings = SyntheticSwing.run(duration: 6, impacts: [impact]) { _ in -0.3 }
        #expect(swings.isEmpty)
    }

    @Test("A practice swing with no impact sound is ignored")
    func practiceSwing() {
        let swings = SyntheticSwing.run(duration: 6, impacts: []) { SyntheticSwing.handHeight(at: $0, impact: impact) }
        #expect(swings.isEmpty)
    }

    @Test("Sounds that don't line up with the downswing are ignored", arguments: [
        1.8,  // during the backswing
        3.5   // a second after impact, hands already in the finish
    ])
    func misalignedSound(at soundTime: Double) {
        let swings = SyntheticSwing.run(duration: 6, impacts: [soundTime]) { SyntheticSwing.handHeight(at: $0, impact: impact) }
        #expect(swings.isEmpty)
    }

    @Test("Two sounds from one swing confirm it once")
    func doubleSound() {
        let swings = SyntheticSwing.run(duration: 6, impacts: [impact, impact + 0.05]) { SyntheticSwing.handHeight(at: $0, impact: impact) }
        #expect(swings.count == 1)
    }

    @Test("Back-to-back swings are both confirmed")
    func twoSwings() {
        let second = 6.5
        let swings = SyntheticSwing.run(duration: 9, impacts: [impact, second]) { time in
            SyntheticSwing.handHeight(at: time, impact: time < 4.5 ? impact : second)
        }

        #expect(swings.map(\.impactTime) == [impact, second])
    }

    @Test("Nothing is confirmed with nobody in frame")
    func noGolfer() {
        let swings = SyntheticSwing.run(duration: 6, impacts: [impact]) { _ in nil }
        #expect(swings.isEmpty)
    }

    @Test("Losing the hands to motion blur at impact still confirms the swing")
    func blurAtImpact() {
        let swings = SyntheticSwing.run(duration: 6, impacts: [impact]) { time in
            abs(time - impact) < 0.1 ? nil : SyntheticSwing.handHeight(at: time, impact: impact)
        }

        #expect(swings.count == 1)
    }

    @Test("Slowly lowering the club out of a held finish is not a swing")
    func loweringFromFinish() {
        // Swing first, hold the finish, then lower the club over a second while a sound happens
        let lowerStart = impact + 2.5
        let swings = SyntheticSwing.run(duration: 8, impacts: [lowerStart + 0.6]) { time in
            guard time >= lowerStart else { return SyntheticSwing.handHeight(at: time, impact: impact) }
            return max(-0.3, 1.3 - 1.6 * (time - lowerStart))
        }

        #expect(swings.isEmpty)
    }
}
