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
    private(set) var lastRecognizedSwing: DetectedSwing?
    private(set) var isDetecting = false

    @ObservationIgnored let detectedClips: AsyncStream<CapturedClip>

    // MARK: - Internals

    @ObservationIgnored private let pipeline = CameraPipeline()
    @ObservationIgnored private let logger = Logger(subsystem: "Clip", category: "CaptureService")
    @ObservationIgnored private var recorder: RollingRecorder?
    @ObservationIgnored private var exposureController: ExposureController?
    @ObservationIgnored private var monitor: SwingMonitor?
    @ObservationIgnored private let clipContinuation: AsyncStream<CapturedClip>.Continuation

    /// Frame rate the camera is actually running at, which can be below the requested one (e.g. on the front camera)
    @ObservationIgnored private var appliedFrameRate = 0

    /// Swings recognized but still waiting for their follow-through to be recorded and exported
    @ObservationIgnored private var pendingSaves: [UUID: Task<Void, Never>] = [:]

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

    func startCamera(with settings: CaptureSettings) async {
        state = .configuring
        self.settings = settings

        do {
            appliedFrameRate = try await pipeline.configure(frameRate: settings.frameRate.rawValue,
                                                            position: settings.camera)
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

    func stopCamera() async {
        await stopDetecting()
        exposureController?.stop()
        exposureController = nil
        await pipeline.stopRunning()
        previewSession = nil
        state = .idle
    }

    func setFrameRate(_ frameRate: FrameRate) async {
        settings.frameRate = frameRate
        await reconfigure()
    }

    func setCamera(_ position: CameraPosition) async {
        settings.camera = position
        await reconfigure()
    }

    func startDetecting() {
        guard state == .running, !isDetecting else { return }

        beginDetecting(frameRate: appliedFrameRate)
        isDetecting = true
    }

    func stopDetecting() async {
        guard isDetecting else { return }

        // Stop looking for new swings, but keep recording until any swing already seen is saved
        monitor = nil
        golferStatus = .searching
        if let recorder {
            pipeline.setConsumers([recorder])
        }

        for save in pendingSaves.values {
            await save.value
        }
        pendingSaves = [:]

        pipeline.setConsumers([])
        recorder?.reset()
        recorder = nil
        monitor = nil
        golferStatus = .searching
        isDetecting = false
    }

    // MARK: - Helpers

    /// Applies `settings` to the running camera, restarting the buffer and detector if they were on
    ///
    /// - Note: Does nothing while the camera is off; the new settings apply on the next start
    private func reconfigure() async {
        guard state == .running else { return }

        let wasDetecting = isDetecting
        await stopDetecting()
        exposureController?.stop(restoreAuto: false)
        exposureController = nil

        do {
            appliedFrameRate = try await pipeline.configure(frameRate: settings.frameRate.rawValue,
                                                            position: settings.camera)
            beginExposure()

            if wasDetecting {
                startDetecting()
            }
        }

        catch {
            logger.error("Camera change failed: \(error.localizedDescription)")
            state = .failed(error.localizedDescription)
        }
    }

    /// Starts a fresh rolling buffer and swing monitor and connects both to the camera feed
    private func beginDetecting(frameRate: Int) {
        let newRecorder = RollingRecorder(frameRate: frameRate)

        let newMonitor = SwingMonitor(captureFrameRate: frameRate) { [weak self] swing, latestPoseTime in
            Task { @MainActor [weak self] in
                self?.recognized(swing, latestPoseTime: latestPoseTime)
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

    /// Announces a recognized swing and starts saving it, tracking the save so stopping can wait for it
    private func recognized(_ swing: DetectedSwing, latestPoseTime: Double) {
        guard isDetecting else { return }

        lastRecognizedSwing = swing

        let id = UUID()
        pendingSaves[id] = Task { [weak self] in
            await self?.saveDetectedSwing(swing, latestPoseTime: latestPoseTime)
            self?.pendingSaves[id] = nil
        }
    }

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
            var clip = try await recorder.export(from: start, to: end, frameRate: settings.frameRate)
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
