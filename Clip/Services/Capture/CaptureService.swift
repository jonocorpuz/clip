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

    // MARK: - Internals

    @ObservationIgnored private let pipeline = CameraPipeline()
    @ObservationIgnored private let logger = Logger(subsystem: "Clip", category: "CaptureService")
    @ObservationIgnored private var recorder: RollingRecorder?
    @ObservationIgnored private var exposureController: ExposureController?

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
        pipeline.setRecorder(nil)
        recorder?.reset()
        recorder = nil
        await pipeline.stopRunning()
        previewSession = nil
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
        pipeline.setRecorder(nil)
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

        return try await recorder.exportRecent(seconds: seconds, frameRate: settings.frameRate)
    }

    // MARK: - Helpers

    private func beginRecording(frameRate: Int) {
        let newRecorder = RollingRecorder(frameRate: frameRate)
        recorder = newRecorder
        pipeline.setRecorder(newRecorder)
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
