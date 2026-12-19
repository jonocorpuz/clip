//
//  CaptureControlling.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import AVFoundation

/// Everything the app needs from the camera pipeline
///
/// Views and `SessionStore` depend on this protocol rather than on `CaptureService`, so previews
/// can run on a mock with no camera.
///
/// - Note: Implementations are `@Observable` and main-actor isolated; heavy work happens on their own queues
@MainActor
protocol CaptureControlling: AnyObject {
    var state: CaptureState { get }
    var settings: CaptureSettings { get }
    var exposure: ExposureReading { get }

    /// Session to attach to a preview layer
    ///
    /// - Note: `nil` until configured, and always `nil` in mocks
    var previewSession: AVCaptureSession? { get }

    /// Whether a golfer is currently being tracked
    var golferStatus: GolferStatus { get }

    /// The most recent swing the detector confirmed, set the moment it's recognized
    ///
    /// - Note: Changes about two seconds before the swing's clip is saved, so the UI can react to the shot itself
    var lastRecognizedSwing: DetectedSwing? { get }

    /// Clips of swings detected automatically, delivered as each one finishes exporting
    ///
    /// - Note: One stream for the lifetime of the service; iterate it once
    var detectedClips: AsyncStream<CapturedClip> { get }

    /// Asks for camera and microphone access
    ///
    /// - Returns: `true` only if both were granted
    func requestPermissions() async -> Bool

    /// Configures the camera with `settings`, starts the session and begins filling the rolling buffer
    func start(with settings: CaptureSettings) async

    /// Stops the session and deletes the rolling buffer
    func stop() async

    /// Switches frame rate while running; the rolling buffer restarts
    func setFrameRate(_ frameRate: FrameRate) async
}
