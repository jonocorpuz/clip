//
//  Session.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import Foundation

/// One trip to the range: a named stretch of recording and the swings kept from it
///
/// The session is the root of Clip's data. It owns its swings, and each swing owns its clip,
/// club and checkpoints. A future `Profile` attaches above it without changing this type.
///
/// - Note: Persisted as `session.json` in the session's own folder
nonisolated struct Session: Identifiable, Codable, Hashable {
    let id: UUID

    /// What the golfer calls this session; defaults to the weekday and time of day
    var name: String

    let startedAt: Date
    var endedAt: Date?

    /// How the camera was set up when the session started
    var settings: CaptureSettings

    /// Kept swings, oldest first
    var swings: [Swing]

    init(id: UUID = UUID(),
         name: String? = nil,
         startedAt: Date = Date(),
         endedAt: Date? = nil,
         settings: CaptureSettings = CaptureSettings(),
         swings: [Swing] = []) {

        self.id = id
        self.name = name ?? Self.defaultName(for: startedAt)
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.settings = settings
        self.swings = swings
    }

    // MARK: - Derived

    /// Length of the session in seconds
    ///
    /// - Note: Measured to now while the session is still recording
    var duration: Double {
        return (endedAt ?? Date()).timeIntervalSince(startedAt)
    }

    var isActive: Bool {
        return endedAt == nil
    }

    // MARK: - Naming

    /// A readable default name, e.g. "Saturday Morning Session"
    static func defaultName(for date: Date) -> String {
        let weekday = date.formatted(.dateTime.weekday(.wide))
        return "\(weekday) \(TimeOfDay(date).label) Session"
    }

    /// Broad part of the day a session started in
    private enum TimeOfDay: String {
        case morning, afternoon, evening

        init(_ date: Date) {
            switch Calendar.current.component(.hour, from: date) {
            case 5..<12: self = .morning
            case 12..<17: self = .afternoon
            default: self = .evening
            }
        }

        var label: String {
            return rawValue.capitalized
        }
    }

    // MARK: - Codable

    private enum CodingKeys: String, CodingKey {
        case id, name, startedAt, endedAt, settings, swings
    }

    /// Decodes a session, giving sessions saved before naming existed their default name
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let startedAt = try container.decode(Date.self, forKey: .startedAt)

        self.init(id: try container.decode(UUID.self, forKey: .id),
                  name: try container.decodeIfPresent(String.self, forKey: .name),
                  startedAt: startedAt,
                  endedAt: try container.decodeIfPresent(Date.self, forKey: .endedAt),
                  settings: try container.decode(CaptureSettings.self, forKey: .settings),
                  swings: try container.decode([Swing].self, forKey: .swings))
    }
}
