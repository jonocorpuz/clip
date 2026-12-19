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

    /// True while swings are being detected and saved
    var isDetecting: Bool { get }

    // MARK: - Camera

    /// Configures the camera with `settings` and starts the preview; nothing is recorded yet
    func startCamera(with settings: CaptureSettings) async

    /// Stops detection if it's running, then the camera
    func stopCamera() async

    /// Switches frame rate while the camera is on; a running buffer restarts
    func setFrameRate(_ frameRate: FrameRate) async

    /// Switches between the back and front camera while the camera is on; a running buffer restarts
    func setCamera(_ position: CameraPosition) async

    // MARK: - Detection

    /// Starts the rolling buffer and swing detection on the running camera
    func startDetecting()

    /// Stops detection, finishes saving any swing already recognized, then deletes the rolling buffer
    ///
    /// - Note: The camera keeps running. Can take a couple of seconds if a swing was just hit
    func stopDetecting() async
}
