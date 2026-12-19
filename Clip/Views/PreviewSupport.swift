//
//  PreviewSupport.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import AVFoundation
import Foundation
import Observation

/// Camera stand-in for previews: no hardware, fixed exposure readings
@MainActor
@Observable
final class MockCapture: CaptureControlling {
    var state: CaptureState = .running
    var settings = CaptureSettings()
    var exposure = ExposureReading(shutter: 1.0 / 2000.0, iso: 400, isLowLight: false)
    var previewSession: AVCaptureSession? { return nil }
    var golferStatus = GolferStatus.found
    var lastRecognizedSwing: DetectedSwing?
    let detectedClips = AsyncStream<CapturedClip> { $0.finish() }

    func requestPermissions() async -> Bool { return true }

    private(set) var isDetecting = false

    func startCamera(with settings: CaptureSettings) async {
        self.settings = settings
        state = .running
    }

    func stopCamera() async {
        isDetecting = false
        state = .idle
    }

    func setFrameRate(_ frameRate: FrameRate) async {
        settings.frameRate = frameRate
    }

    func setCamera(_ position: CameraPosition) async {
        settings.camera = position
    }

    func startDetecting() {
        isDetecting = true
    }

    func stopDetecting() async {
        isDetecting = false
    }
}

/// In-memory library for previews, seeded with sample sessions
@MainActor
final class MockLibrary: SessionStoring {
    /// Two finished sessions and one still recording
    static let sampleSessions: [Session] = {
        let now = Date()

        func swing(minutesAgo: Double, club: Club? = .sevenIron, positions: [SwingPosition: Double] = [:]) -> Swing {
            return Swing(clipFileName: "\(UUID().uuidString).mov",
                         recordedAt: now.addingTimeInterval(-minutesAgo * 60),
                         duration: 5,
                         frameRate: .fps120,
                         club: club,
                         impactTime: 2.4,
                         positions: positions)
        }

        let full: [SwingPosition: Double] = [.p1: 0.4, .p2: 0.9, .p3: 1.3, .p4: 1.7, .p5: 2.0,
                                             .p6: 2.2, .p7: 2.4, .p8: 2.6, .p9: 2.9, .p10: 3.4]

        let active = Session(name: "Wedge Ladder",
                             startedAt: now.addingTimeInterval(-1123),
                             swings: [swing(minutesAgo: 10, club: .pitchingWedge), swing(minutesAgo: 4, club: .sandWedge)])

        let earlier = Session(name: "Driver Work",
                              startedAt: now.addingTimeInterval(-86_400 * 2),
                              endedAt: now.addingTimeInterval(-86_400 * 2 + 2400),
                              swings: [swing(minutesAgo: 2900, club: .driver, positions: full),
                                       swing(minutesAgo: 2890, club: .driver),
                                       swing(minutesAgo: 2880, club: .driver, positions: full)])

        let oldest = Session(name: "Sunday Range",
                             startedAt: now.addingTimeInterval(-86_400 * 9),
                             endedAt: now.addingTimeInterval(-86_400 * 9 + 1500),
                             settings: CaptureSettings(frameRate: .fps240),
                             swings: [swing(minutesAgo: 12_900)])

        return [active, earlier, oldest]
    }()

    func loadSessions() throws -> [Session] { return Self.sampleSessions }
    func save(_ session: Session) throws {}

    func importClip(_ clip: CapturedClip, into sessionID: UUID) throws -> Swing {
        return Swing(clipFileName: "mock.mov",
                     recordedAt: clip.recordedAt,
                     duration: clip.duration,
                     frameRate: clip.frameRate)
    }

    func clipURL(for swing: Swing, in sessionID: UUID) -> URL {
        return URL(fileURLWithPath: "/dev/null")
    }

    func savePoseTrack(_ frames: [PoseFrame], for swing: Swing, in sessionID: UUID) throws -> String {
        return "mock-pose.json"
    }

    func delete(_ sessionID: UUID) throws {}
}

extension SessionStore {
    /// Store backed by mocks, for `#Preview`
    static var preview: SessionStore {
        return SessionStore(capture: MockCapture(), library: MockLibrary())
    }
}
