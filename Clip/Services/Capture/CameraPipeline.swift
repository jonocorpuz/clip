//
//  CameraPipeline.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import AVFoundation
import os

/// Owns the `AVCaptureSession` and routes camera frames to every registered consumer
///
/// All session work happens on `sessionQueue`; frames and audio arrive on one `outputQueue`.
///
/// - Note: Not main-actor isolated. `CaptureService` is the only caller
nonisolated final class CameraPipeline: NSObject, @unchecked Sendable,
    AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureAudioDataOutputSampleBufferDelegate {

    // MARK: - Types

    /// Reasons the camera cannot be configured
    enum PipelineError: LocalizedError {
        case noCamera
        case noFormat
        case cannotAddIO

        var errorDescription: String? {
            switch self {
            case .noCamera: return "No camera is available."
            case .noFormat: return "The camera has no 1080p format."
            case .cannotAddIO: return "The camera could not be connected."
            }
        }
    }

    // MARK: - Constants

    private struct PipelineConst {
        static let width: Int32 = 1920
        static let height: Int32 = 1080
    }

    // MARK: - Properties

    let session = AVCaptureSession()
    private(set) var device: AVCaptureDevice?
    private var videoInput: AVCaptureDeviceInput?

    private let sessionQueue = DispatchQueue(label: "clip.session")
    private let outputQueue = DispatchQueue(label: "clip.output")
    private let logger = Logger(subsystem: "Clip", category: "CameraPipeline")
    private let videoOutput = AVCaptureVideoDataOutput()
    private let audioOutput = AVCaptureAudioDataOutput()
    private var isWired = false

    /// Only read and written on `outputQueue`
    /// Receivers of the live feed; only touched on `outputQueue`
    private var consumers: [SampleBufferConsumer] = []

    // MARK: - Configuration

    /// Wires the outputs on first use, switches to the camera at `position`, then selects its 1080p format for `frameRate`
    ///
    /// - Returns: The frame rate actually applied, which is lower than requested if the camera cannot do it
    func configure(frameRate: Int, position: CameraPosition) async throws -> Int {
        return try await onSessionQueue { [self] in
            session.beginConfiguration()
            defer { session.commitConfiguration() }

            if isWired == false {
                try wireOutputs()
            }

            if device?.position != position.devicePosition {
                try useCamera(at: position)
            }

            guard let device
            else {
                throw PipelineError.noCamera
            }

            return try applyFormat(on: device, frameRate: frameRate)
        }
    }

    /// Starts the session; returns once it is running
    func startRunning() async {
        await onSessionQueue { [self] in
            if session.isRunning == false {
                session.startRunning()
            }
        }
    }

    /// Stops the session
    func stopRunning() async {
        await onSessionQueue { [self] in
            if session.isRunning {
                session.stopRunning()
            }
        }
    }

    /// Replaces everything that receives frames; an empty list discards them
    func setConsumers(_ newConsumers: [SampleBufferConsumer]) {
        outputQueue.async { [self] in
            consumers = newConsumers
        }
    }

    /// Adds the microphone and both data outputs; runs once per pipeline
    private func wireOutputs() throws {
        session.sessionPreset = .inputPriority

        if let microphone = AVCaptureDevice.default(for: .audio),
           let micInput = try? AVCaptureDeviceInput(device: microphone),
           session.canAddInput(micInput) {
            session.addInput(micInput)
        }

        videoOutput.alwaysDiscardsLateVideoFrames = false
        videoOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange
        ]
        videoOutput.setSampleBufferDelegate(self, queue: outputQueue)
        audioOutput.setSampleBufferDelegate(self, queue: outputQueue)

        guard session.canAddOutput(videoOutput), session.canAddOutput(audioOutput)
        else {
            throw PipelineError.cannotAddIO
        }
        session.addOutput(videoOutput)
        session.addOutput(audioOutput)
        isWired = true
    }

    /// Replaces the video input with the wide camera at `position`
    ///
    /// - Note: Call inside a configuration block on the session queue
    private func useCamera(at position: CameraPosition) throws {
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position.devicePosition)
        else {
            throw PipelineError.noCamera
        }

        let cameraInput = try AVCaptureDeviceInput(device: camera)

        if let current = videoInput {
            session.removeInput(current)
        }

        guard session.canAddInput(cameraInput)
        else {
            // Put the old camera back rather than leave the session with none
            if let current = videoInput {
                session.addInput(current)
            }
            throw PipelineError.cannotAddIO
        }

        session.addInput(cameraInput)
        videoInput = cameraInput
        device = camera

        // A new input means a new connection, so its options are set again each time
        if let connection = videoOutput.connection(with: .video) {
            // Stabilisation adds latency and crops the frame, and the camera is on a tripod anyway
            connection.preferredVideoStabilizationMode = .off

            // Frames stay unmirrored so every consumer sees the same sensor orientation for either camera
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = false
        }
    }

    // MARK: - Format selection

    /// Picks and applies the best 1080p format, then pins the frame duration
    private func applyFormat(on device: AVCaptureDevice, frameRate: Int) throws -> Int {
        let formats = device.formats.filter { format in
            let size = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
            return size.width == PipelineConst.width && size.height == PipelineConst.height
        }

        guard formats.isEmpty == false
        else {
            throw PipelineError.noFormat
        }

        func maxRate(_ format: AVCaptureDevice.Format) -> Double {
            return format.videoSupportedFrameRateRanges.map(\.maxFrameRate).max() ?? 0
        }

        // Binned formats trade sharpness for sensitivity; prefer full-resolution readout
        func score(_ format: AVCaptureDevice.Format) -> Int {
            let subtype = CMFormatDescriptionGetMediaSubType(format.formatDescription)
            var value = 0
            if format.isVideoBinned == false { value += 2 }
            if subtype == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange { value += 1 }
            return value
        }

        let capable = formats.filter { maxRate($0) >= Double(frameRate) }
        let chosen: AVCaptureDevice.Format
        let appliedRate: Int

        if let best = capable.max(by: { score($0) < score($1) }) {
            chosen = best
            appliedRate = frameRate
        }

        else {
            guard let fastest = formats.max(by: { maxRate($0) < maxRate($1) })
            else {
                throw PipelineError.noFormat
            }

            chosen = fastest
            appliedRate = Int(maxRate(chosen))
            logger.notice("Requested \(frameRate) fps unavailable, using \(appliedRate)")
        }

        try device.lockForConfiguration()
        defer { device.unlockForConfiguration() }

        device.activeFormat = chosen
        let duration = CMTime(value: 1, timescale: CMTimeScale(appliedRate))
        device.activeVideoMinFrameDuration = duration
        device.activeVideoMaxFrameDuration = duration

        if chosen.isVideoHDRSupported {
            device.automaticallyAdjustsVideoHDREnabled = false
            device.isVideoHDREnabled = false
        }

        return appliedRate
    }

    // MARK: - Queue bridging

    private func onSessionQueue<T>(_ work: @escaping () throws -> T) async throws -> T {
        return try await withCheckedThrowingContinuation { continuation in
            sessionQueue.async {
                continuation.resume(with: Result { try work() })
            }
        }
    }

    private func onSessionQueue(_ work: @escaping () -> Void) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            sessionQueue.async {
                work()
                continuation.resume()
            }
        }
    }

    // MARK: - Sample buffer delegates

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        if output === videoOutput {
            consumers.forEach { $0.consumeVideo(sampleBuffer) }
        }

        else {
            consumers.forEach { $0.consumeAudio(sampleBuffer) }
        }
    }
}

// MARK: - AVFoundation mapping

nonisolated private extension CameraPosition {
    var devicePosition: AVCaptureDevice.Position {
        switch self {
        case .back: return .back
        case .front: return .front
        }
    }
}
