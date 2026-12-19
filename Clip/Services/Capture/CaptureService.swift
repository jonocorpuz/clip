//
//  CaptureService.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import AVFoundation
import Observation
import os

/// The camera pipeline as the rest of the app sees it
///
/// Publishes state for the UI on the main actor and delegates the real work to `CameraPipeline`
/// (session and format), `ExposureController` (shutter priority) and `RollingRecorder`
/// (segment buffer and clip export).
@MainActor
@Observable
final class CaptureService: CaptureControlling {

    // MARK: - Published state

    private(set) var state: CaptureState = .idle
    private(set) var settings = CaptureSettings()
    private(set) var exposure = ExposureReading()
    private(set) var previewSession: AVCaptureSession?
    private(set) var golferStatus = GolferStatus.searching

    @ObservationIgnored let detectedClips: AsyncStream<CapturedClip>

    // MARK: - Internals

    @ObservationIgnored private let pipeline = CameraPipeline()
    @ObservationIgnored private let logger = Logger(subsystem: "Clip", category: "CaptureService")
    @ObservationIgnored private var recorder: RollingRecorder?
    @ObservationIgnored private var exposureController: ExposureController?
    @ObservationIgnored private var monitor: SwingMonitor?
    @ObservationIgnored private let clipContinuation: AsyncStream<CapturedClip>.Continuation

    private struct SwingClipConst {
        /// Footage kept before impact, covering address and the backswing
        static let secondsBeforeImpact: Double = 3

        /// Footage kept after impact, covering the follow-through and finish
        static let secondsAfterImpact: Double = 2

        /// Extra wait so the last frames are written before exporting
        static let exportMargin: Double = 0.25
    }

    init() {
        (detectedClips, clipContinuation) = AsyncStream.makeStream(of: CapturedClip.self)
    }

    // MARK: - CaptureControlling

    func requestPermissions() async -> Bool {
        let video = await AVCaptureDevice.requestAccess(for: .video)
        let audio = await AVCaptureDevice.requestAccess(for: .audio)
        return video && audio
    }

    func start(with settings: CaptureSettings) async {
        state = .configuring
        self.settings = settings

        do {
            let appliedRate = try await pipeline.configure(frameRate: settings.frameRate.rawValue)
            beginRecording(frameRate: appliedRate)
            await pipeline.startRunning()
            beginExposure()
            previewSession = pipeline.session
            state = .running
        }

        catch {
            logger.error("Start failed: \(error.localizedDescription)")
            state = .failed(error.localizedDescription)
        }
    }

    func stop() async {
        exposureController?.stop()
        exposureController = nil
        pipeline.setConsumers([])
        recorder?.reset()
        recorder = nil
        monitor = nil
        await pipeline.stopRunning()
        previewSession = nil
        golferStatus = .searching
        state = .idle
    }

    func setFrameRate(_ frameRate: FrameRate) async {
        guard state == .running
        else {
            return
        }

        settings.frameRate = frameRate
        exposureController?.stop(restoreAuto: false)
        exposureController = nil
        pipeline.setConsumers([])
        recorder?.reset()

        do {
            let appliedRate = try await pipeline.configure(frameRate: frameRate.rawValue)
            beginRecording(frameRate: appliedRate)
            beginExposure()
        }

        catch {
            logger.error("Frame rate change failed: \(error.localizedDescription)")
            state = .failed(error.localizedDescription)
        }
    }

    func keepRecent(seconds: Double) async throws -> CapturedClip {
        guard let recorder
        else {
            throw RollingRecorder.RecorderError.noFootage
        }

        return try await recorder.export(.lastSeconds(seconds), frameRate: settings.frameRate)
    }

    // MARK: - Helpers

    /// Starts a fresh rolling buffer and swing monitor and connects both to the camera feed
    private func beginRecording(frameRate: Int) {
        let newRecorder = RollingRecorder(frameRate: frameRate)

        let newMonitor = SwingMonitor(captureFrameRate: frameRate) { [weak self] swing, latestPoseTime in
            Task { @MainActor [weak self] in
                await self?.saveDetectedSwing(swing, latestPoseTime: latestPoseTime)
            }
        } onStatus: { [weak self] status in
            Task { @MainActor [weak self] in
                self?.golferStatus = status
            }
        }

        recorder = newRecorder
        monitor = newMonitor
        pipeline.setConsumers([newRecorder, newMonitor])
    }

    // MARK: - Automatic swings

    /// Waits for the follow-through to be recorded, then cuts the swing out of the buffer
    ///
    /// - Parameter latestPoseTime: Capture-clock time of the newest frame, used as "now"
    private func saveDetectedSwing(_ swing: DetectedSwing, latestPoseTime: Double) async {
        guard let recorder else { return }

        let start = swing.impactTime - SwingClipConst.secondsBeforeImpact
        let end = swing.impactTime + SwingClipConst.secondsAfterImpact
        let wait = end - latestPoseTime + SwingClipConst.exportMargin

        if wait > 0 {
            try? await Task.sleep(for: .seconds(wait))
        }

        do {
            var clip = try await recorder.export(.range(start: start, end: end), frameRate: settings.frameRate)
            clip.impactOffset = swing.impactTime - clip.startTime
            clipContinuation.yield(clip)
        }

        catch {
            logger.error("Saving detected swing failed: \(error.localizedDescription)")
        }
    }

    private func beginExposure() {
        guard let device = pipeline.device
        else {
            return
        }

        let controller = ExposureController(device: device, settings: settings) { [weak self] reading in
            Task { @MainActor [weak self] in
                self?.exposure = reading
            }
        }
        exposureController = controller
        controller.start()
    }
}
