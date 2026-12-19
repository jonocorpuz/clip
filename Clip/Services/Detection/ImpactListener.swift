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
/// Three things separate a strike from range noise:
/// 1. **Pitch:** the signal is high-passed first. A strike is a bright click, while wind and
///    handling noise are mostly low rumble, so filtering makes the strike stand out ~100× instead of ~10×
/// 2. **Background:** each 5 ms window is compared with the *median* of the last half second, so a
///    brief gust or bump can't inflate the baseline the way an average would
/// 3. **Onset:** the window must jump sharply from the one before it
///
/// - Note: All state is touched only from the capture output queue, which is serial
nonisolated final class ImpactListener: SampleBufferConsumer, @unchecked Sendable {

    // MARK: - Constants

    private struct ImpactConst {
        /// Length of one analysis window, in seconds
        static let windowSeconds = 0.005

        /// Windows of history the background median is taken over (0.5 s)
        static let backgroundWindows = 100

        /// Windows of history needed before anything can be detected
        static let warmUpWindows = 20

        /// A window's high-passed level must be at least this many times the background median
        static let backgroundRatio: Float = 8

        /// Minimum unfiltered window RMS (full scale is 1), so near-silence can't trigger
        static let absoluteFloor: Float = 0.03

        /// The previous window must be quieter than this fraction of the current one (a sharp rise)
        static let riseFraction: Float = 0.5

        /// Seconds to ignore detections after an event
        static let debounceSeconds = 0.3
    }

    // MARK: - State

    private let onImpact: @Sendable (ImpactEvent) -> Void
    private let logger = Logger(subsystem: "Clip", category: "ImpactListener")

    /// Recent high-passed window levels, oldest first
    private var history: [Float] = []
    private var previousLevel: Float = 0
    private var lastSample: Float = 0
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
        let filtered = highPass(samples)
        let windowLength = max(1, Int(sampleRate * ImpactConst.windowSeconds))

        for windowStart in stride(from: 0, to: samples.count, by: windowLength) {
            let range = windowStart..<min(windowStart + windowLength, samples.count)
            let level = rms(filtered[range])
            let loudness = rms(samples[range])
            let windowTime = startTime + Double(windowStart) / sampleRate
            defer { previousLevel = level }

            // Ringing after a strike is not background, so it must not raise the baseline
            if windowTime - lastEventTime < ImpactConst.debounceSeconds {
                continue
            }

            let background = median(history)
            let isImpact = history.count >= ImpactConst.warmUpWindows
                && level >= background * ImpactConst.backgroundRatio
                && loudness >= ImpactConst.absoluteFloor
                && previousLevel < level * ImpactConst.riseFraction

            if isImpact {
                let peak = range.max { abs(samples[$0]) < abs(samples[$1]) } ?? windowStart
                let time = startTime + Double(peak) / sampleRate
                lastEventTime = time
                onImpact(ImpactEvent(time: time, strength: level / max(background, .leastNonzeroMagnitude)))
            }

            else {
                history.append(level)

                if history.count > ImpactConst.backgroundWindows {
                    history.removeFirst()
                }
            }
        }
    }

    /// First difference of the signal: a cheap high-pass that keeps clicks and drops rumble
    ///
    /// - Note: Carries the last sample across buffers so there's no false step at each boundary
    private func highPass(_ samples: [Float]) -> [Float] {
        var previous = lastSample
        let filtered = samples.map { sample -> Float in
            defer { previous = sample }
            return sample - previous
        }

        lastSample = samples.last ?? lastSample
        return filtered
    }

    private func rms(_ window: ArraySlice<Float>) -> Float {
        guard !window.isEmpty else { return 0 }
        return (window.reduce(0) { $0 + $1 * $1 } / Float(window.count)).squareRoot()
    }

    private func median(_ values: [Float]) -> Float {
        guard !values.isEmpty else { return 0 }
        return values.sorted()[values.count / 2]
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
