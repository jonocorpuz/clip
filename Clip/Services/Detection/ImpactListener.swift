//
//  ImpactListener.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import AudioToolbox
import AVFoundation
import os

/// Listens to the microphone for the sharp "click" of a club striking a ball
///
/// The detector is energy based. Audio is split into short windows, and a window counts as an
/// impact when it is much louder than the slow-moving background and rises sharply from the
/// window before it.
///
/// - Note: All state is touched only from the capture output queue, which is serial
nonisolated final class ImpactListener: SampleBufferConsumer, @unchecked Sendable {

    // MARK: - Constants

    private struct ImpactConst {
        /// Length of one analysis window, in seconds
        static let windowSeconds = 0.005

        /// Time constant of the background level average, in seconds
        static let backgroundTimeConstant = 1.0

        /// A window must be at least this many times louder than the background
        static let backgroundRatio: Float = 8

        /// Minimum window RMS (full scale is 1), so quiet rooms do not trigger
        static let absoluteFloor: Float = 0.05

        /// The previous window must be quieter than this fraction of the current one (a sharp rise)
        static let riseFraction: Float = 0.5

        /// Seconds to ignore detections after an event
        static let debounceSeconds = 0.3
    }

    // MARK: - State

    private let onImpact: @Sendable (ImpactEvent) -> Void
    private let logger = Logger(subsystem: "Clip", category: "ImpactListener")

    /// Slow average of window RMS; zero until the first window seeds it
    private var background: Float = 0
    private var previousRMS: Float = 0
    private var lastEventTime = -Double.infinity

    // MARK: - Init

    /// - Parameter onImpact: Called on the capture output queue for each detected impact
    init(onImpact: @escaping @Sendable (ImpactEvent) -> Void) {
        self.onImpact = onImpact
    }

    // MARK: - SampleBufferConsumer

    func consumeVideo(_ sampleBuffer: CMSampleBuffer) {}

    func consumeAudio(_ sampleBuffer: CMSampleBuffer) {
        guard
            let format = sampleBuffer.formatDescription?.audioStreamBasicDescription,
            format.mSampleRate > 0
        else {
            return
        }

        let startTime = sampleBuffer.presentationTimeStamp.seconds

        do {
            try sampleBuffer.withAudioBufferList { list, _ in
                guard let buffer = list.first,
                      let samples = Self.channelZeroSamples(of: buffer, format: format)
                else {
                    return
                }

                analyse(samples, sampleRate: format.mSampleRate, startTime: startTime)
            }
        }

        catch {
            logger.error("Could not read audio buffer: \(error.localizedDescription)")
        }
    }

    // MARK: - Analysis

    /// Walks the samples one window at a time and reports any impact found
    private func analyse(_ samples: [Float], sampleRate: Double, startTime: Double) {
        let windowLength = max(1, Int(sampleRate * ImpactConst.windowSeconds))
        let smoothing = Float(ImpactConst.windowSeconds / ImpactConst.backgroundTimeConstant)

        for windowStart in stride(from: 0, to: samples.count, by: windowLength) {
            let window = samples[windowStart..<min(windowStart + windowLength, samples.count)]
            let rms = (window.reduce(0) { $0 + $1 * $1 } / Float(window.count)).squareRoot()
            let windowTime = startTime + Double(windowStart) / sampleRate
            defer { previousRMS = rms }

            // Seed the background from the first window so startup is not a false impact
            if background == 0 {
                background = rms
                continue
            }

            // Ringing after a strike is not background, so it must not raise the baseline
            if windowTime - lastEventTime < ImpactConst.debounceSeconds {
                continue
            }

            let isImpact = rms >= background * ImpactConst.backgroundRatio
                && rms >= ImpactConst.absoluteFloor
                && previousRMS < rms * ImpactConst.riseFraction

            if isImpact {
                let peak = window.indices.max { abs(samples[$0]) < abs(samples[$1]) } ?? windowStart
                let time = startTime + Double(peak) / sampleRate
                lastEventTime = time
                onImpact(ImpactEvent(time: time, strength: rms / background))
            }

            else {
                background += smoothing * (rms - background)
            }
        }
    }

    // MARK: - Sample Conversion

    /// Returns channel 0 of an LPCM buffer as Float samples in -1...1, or nil for other formats
    private static func channelZeroSamples(
        of buffer: AudioBuffer,
        format: AudioStreamBasicDescription
    ) -> [Float]? {
        guard format.mFormatID == kAudioFormatLinearPCM, let data = buffer.mData
        else {
            return nil
        }

        let isInterleaved = format.mFormatFlags & kAudioFormatFlagIsNonInterleaved == 0
        let stride = isInterleaved ? max(1, Int(format.mChannelsPerFrame)) : 1
        let isFloat = format.mFormatFlags & kAudioFormatFlagIsFloat != 0

        if isFloat && format.mBitsPerChannel == 32 {
            let count = Int(buffer.mDataByteSize) / MemoryLayout<Float>.size / stride
            let pointer = data.assumingMemoryBound(to: Float.self)
            return (0..<count).map { pointer[$0 * stride] }
        }

        if !isFloat && format.mBitsPerChannel == 16 {
            let count = Int(buffer.mDataByteSize) / MemoryLayout<Int16>.size / stride
            let pointer = data.assumingMemoryBound(to: Int16.self)
            return (0..<count).map { Float(pointer[$0 * stride]) / Float(Int16.max) }
        }

        return nil
    }
}
