//
//  ImpactListenerTests.swift
//  ClipTests
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import AVFoundation
import Foundation
import Testing
@testable import Clip

/// Feeds synthetic microphone audio to the impact listener
@Suite("Impact listener")
struct ImpactListenerTests {

    private struct AudioConst {
        static let sampleRate = 48_000.0

        /// Samples per buffer, like the capture session delivers
        static let bufferLength = 1024
    }

    @Test("A sharp click is heard through loud low-frequency wind noise")
    func clickInWind() throws {
        let clickTime = 1.5

        // Wind: a loud 40 Hz rumble that's louder overall than the click itself
        var samples = (0..<Int(3 * AudioConst.sampleRate)).map { index in
            Float(0.3 * sin(2 * .pi * 40 * Double(index) / AudioConst.sampleRate))
        }
        addClick(to: &samples, at: clickTime, amplitude: 0.25)

        let impacts = try listen(to: samples)

        let impact = try #require(impacts.first)
        #expect(impacts.count == 1)
        #expect(abs(impact.time - clickTime) < 0.005)
    }

    @Test("A gradual swell of noise is not an impact")
    func slowSwell() throws {
        // A 2 kHz tone that fades in over a second: loud and bright, but it doesn't start sharply
        let samples = (0..<Int(3 * AudioConst.sampleRate)).map { index -> Float in
            let time = Double(index) / AudioConst.sampleRate
            let envelope = min(1, max(0, time - 1))
            return Float(0.4 * envelope * sin(2 * .pi * 2000 * time))
        }

        #expect(try listen(to: samples).isEmpty)
    }

    @Test("Near silence never triggers, however sharp the change")
    func quietTick() throws {
        var samples = [Float](repeating: 0, count: Int(2 * AudioConst.sampleRate))
        addClick(to: &samples, at: 1.0, amplitude: 0.01)

        #expect(try listen(to: samples).isEmpty)
    }

    // MARK: - Helpers

    /// A strike-like burst: a few milliseconds of decaying broadband noise
    private func addClick(to samples: inout [Float], at time: Double, amplitude: Float) {
        var generator = SystemRandomNumberGenerator()
        let start = Int(time * AudioConst.sampleRate)
        let length = Int(0.008 * AudioConst.sampleRate)

        for offset in 0..<length where start + offset < samples.count {
            let decay = Float(1 - Double(offset) / Double(length))
            samples[start + offset] += amplitude * decay * Float.random(in: -1...1, using: &generator)
        }
    }

    /// Plays samples through a listener in capture-sized buffers and collects what it hears
    private func listen(to samples: [Float]) throws -> [ImpactEvent] {
        let collector = ImpactCollector()
        let listener = ImpactListener { collector.append($0) }

        for start in stride(from: 0, to: samples.count, by: AudioConst.bufferLength) {
            let chunk = Array(samples[start..<min(start + AudioConst.bufferLength, samples.count)])
            listener.consumeAudio(try sampleBuffer(chunk, startingAt: Double(start) / AudioConst.sampleRate))
        }

        return collector.events
    }

    /// Wraps mono Float32 samples in a `CMSampleBuffer`, as the microphone would deliver them
    private func sampleBuffer(_ samples: [Float], startingAt time: Double) throws -> CMSampleBuffer {
        var format = AudioStreamBasicDescription(
            mSampleRate: AudioConst.sampleRate,
            mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
            mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4,
            mChannelsPerFrame: 1, mBitsPerChannel: 32, mReserved: 0
        )

        let description = try CMAudioFormatDescription(audioStreamBasicDescription: format)
        let byteCount = samples.count * MemoryLayout<Float>.size

        let block = try CMBlockBuffer(length: byteCount)
        try samples.withUnsafeBytes { try block.replaceDataBytes(with: $0) }

        return try CMSampleBuffer(
            dataBuffer: block,
            formatDescription: description,
            numSamples: samples.count,
            presentationTimeStamp: CMTime(seconds: time, preferredTimescale: CMTimeScale(AudioConst.sampleRate)),
            packetDescriptions: []
        )
    }
}

/// Collects impacts reported from the listener's callback
private final class ImpactCollector: @unchecked Sendable {
    private(set) var events: [ImpactEvent] = []

    func append(_ event: ImpactEvent) {
        events.append(event)
    }
}
