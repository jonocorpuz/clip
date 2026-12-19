//
//  SessionTests.swift
//  ClipTests
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import Foundation
import Testing
@testable import Clip

@Suite("Session")
struct SessionTests {

    /// Saturday 19 December 2026 at the given hour, in the current calendar
    private func saturday(hour: Int) throws -> Date {
        let components = DateComponents(year: 2026, month: 12, day: 19, hour: hour)
        return try #require(Calendar.current.date(from: components))
    }

    @Test("New sessions are named after the weekday and time of day", arguments: [
        (8, "Morning"), (14, "Afternoon"), (19, "Evening")
    ])
    func defaultName(hour: Int, part: String) throws {
        let date = try saturday(hour: hour)
        let session = Session(startedAt: date)

        let weekday = date.formatted(.dateTime.weekday(.wide))
        #expect(session.name == "\(weekday) \(part) Session")
    }

    @Test("A chosen name is kept")
    func customName() {
        #expect(Session(name: "Wedge Ladder").name == "Wedge Ladder")
    }

    @Test("Sessions saved before naming existed load with a default name")
    func decodesLegacySession() throws {
        let legacy = """
        {
          "id": "7D1B5E0A-1C6B-4E3A-9B0E-2A4C1F3D5E6F",
          "startedAt": "2026-12-19T08:30:00Z",
          "settings": { "frameRate": 120, "targetShutter": 0.0005, "slowestShutter": 0.001 },
          "swings": []
        }
        """

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let session = try decoder.decode(Session.self, from: Data(legacy.utf8))

        #expect(session.name == Session.defaultName(for: session.startedAt))
        #expect(session.isActive)
    }

    @Test("Sessions round-trip through JSON with their swings and clubs")
    func roundTrip() throws {
        let swing = Swing(clipFileName: "swing.mov", recordedAt: Date(timeIntervalSince1970: 0),
                          duration: 5, frameRate: .fps120, club: .sevenIron,
                          impactTime: 3, positions: [.p7: 3])
        let session = Session(name: "Range", startedAt: Date(timeIntervalSince1970: 0), swings: [swing])

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let decoded = try decoder.decode(Session.self, from: encoder.encode(session))
        #expect(decoded == session)
        #expect(decoded.swings.first?.club == .sevenIron)
    }
}
