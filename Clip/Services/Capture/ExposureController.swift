//
//  ExposureController.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import AVFoundation
import os

/// Shutter-priority exposure for a capture device
///
/// Holds the shutter as short as the settings allow and lets ISO absorb scene brightness, so
/// swing frames stay sharp. A slow feedback loop reads the metering offset and nudges ISO. When
/// ISO is maxed out in a dark scene, the shutter is lengthened step by step up to
/// `CaptureSettings.slowestShutter`, after which the scene is reported as low light.
///
/// - Note: Not main-actor isolated. All state is touched only on its own serial queue
nonisolated final class ExposureController: @unchecked Sendable {

    // MARK: - Constants

    private struct ExposureConst {
        static let loopInterval: TimeInterval = 0.5
        static let offsetDeadband: Float = 0.15
        static let darkOffset: Float = -0.5
        static let shutterStep: Double = 1.25
        static let timescale: Int32 = 1_000_000
    }

    // MARK: - Properties

    private let device: AVCaptureDevice
    private let settings: CaptureSettings
    private let queue = DispatchQueue(label: "clip.exposure")
    private let logger = Logger(subsystem: "Clip", category: "ExposureController")
    private let onReading: @Sendable (ExposureReading) -> Void

    private var timer: DispatchSourceTimer?
    private var shutter: Double = 0
    private var iso: Float = 0

    /// Longest shutter this run may use
    private let slowestAllowed: Double

    // MARK: - Lifecycle

    /// - Parameters:
    ///   - device: Camera whose `activeFormat` and frame rate are already configured
    ///   - settings: Target and slowest shutter
    ///   - onReading: Called on a private queue after every change
    init(device: AVCaptureDevice, settings: CaptureSettings, onReading: @escaping @Sendable (ExposureReading) -> Void) {
        self.device = device
        self.settings = settings
        self.onReading = onReading

        let frameDuration = device.activeVideoMinFrameDuration
        let frameLimit = frameDuration.seconds > 0 ? frameDuration.seconds : settings.slowestShutter
        slowestAllowed = max(min(settings.slowestShutter, frameLimit), settings.targetShutter)
    }

    /// Applies the starting exposure and begins the feedback loop
    func start() {
        queue.async { [self] in
            let minShutter = device.activeFormat.minExposureDuration.seconds
            shutter = min(max(settings.targetShutter, minShutter), slowestAllowed)
            iso = clampISO(device.iso)
            apply()
            report(lowLight: false)

            let source = DispatchSource.makeTimerSource(queue: queue)
            source.schedule(deadline: .now() + ExposureConst.loopInterval, repeating: ExposureConst.loopInterval)
            source.setEventHandler { [weak self] in self?.tick() }
            source.resume()
            timer = source
        }
    }

    /// Stops the loop
    ///
    /// - Parameter restoreAuto: Hand exposure back to the camera. Pass `false` when another controller takes over straight away
    func stop(restoreAuto: Bool = true) {
        queue.async { [self] in
            timer?.cancel()
            timer = nil

            guard restoreAuto
            else {
                return
            }

            do {
                try device.lockForConfiguration()
                device.exposureMode = .continuousAutoExposure
                device.unlockForConfiguration()
            }

            catch {
                logger.error("Could not restore auto exposure: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Feedback loop

    /// One feedback step: read the metering offset, adjust ISO, and lengthen the shutter if needed
    private func tick() {
        let offset = device.exposureTargetOffset
        let maxISO = device.activeFormat.maxISO
        var lowLight = false

        if abs(offset) < ExposureConst.offsetDeadband {
            return
        }

        let atMaxISO = iso >= maxISO - 0.5

        if atMaxISO && offset < ExposureConst.darkOffset {
            if shutter < slowestAllowed {
                shutter = min(shutter * ExposureConst.shutterStep, slowestAllowed)
            }

            else {
                lowLight = true
            }
        }

        // Light came back after the shutter was lengthened: win back shutter speed before lowering ISO
        else if offset > 0 && shutter > targetShutter {
            shutter = max(shutter / ExposureConst.shutterStep, targetShutter)
        }

        else {
            iso = clampISO(iso * Float(pow(2.0, Double(-offset))))
        }

        apply()
        report(lowLight: lowLight)
    }

    // MARK: - Helpers

    /// Shortest shutter worth using: the user's target, unless the format can't go that fast
    private var targetShutter: Double {
        return max(settings.targetShutter, device.activeFormat.minExposureDuration.seconds)
    }

    private func clampISO(_ value: Float) -> Float {
        return min(max(value, device.activeFormat.minISO), device.activeFormat.maxISO)
    }

    /// Pushes the current shutter and ISO to the device
    private func apply() {
        let format = device.activeFormat
        let clamped = min(max(shutter, format.minExposureDuration.seconds), format.maxExposureDuration.seconds)
        let duration = CMTime(seconds: clamped, preferredTimescale: ExposureConst.timescale)

        do {
            try device.lockForConfiguration()
            device.setExposureModeCustom(duration: duration, iso: iso, completionHandler: nil)
            device.unlockForConfiguration()
        }

        catch {
            logger.error("Could not set exposure: \(error.localizedDescription)")
        }
    }

    private func report(lowLight: Bool) {
        onReading(ExposureReading(shutter: shutter, iso: iso, isLowLight: lowLight))
    }
}
