//
//  VideoSource.swift
//  SwingLab
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import AVFoundation
import ImageIO

/// Reads a recorded swing video back as the app would have seen it live
///
/// Video frames come out as pixel buffers with their orientation, and audio as PCM sample
/// buffers, so the app's own `PoseEstimator` and `ImpactListener` can run on them unchanged.
struct VideoSource {
    let asset: AVURLAsset
    let frameRate: Double

    /// How to rotate stored frames so the golfer is upright
    let orientation: CGImagePropertyOrientation

    init(url: URL) async throws {
        asset = AVURLAsset(url: url)

        guard let track = try await asset.loadTracks(withMediaType: .video).first
        else {
            throw LabError.noVideo
        }

        frameRate = Double(try await track.load(.nominalFrameRate))
        orientation = SwingAnalyzer.orientation(for: try await track.load(.preferredTransform))
    }

    // MARK: - Reading

    /// Calls `body` with every video frame in order
    func forEachFrame(_ body: (CVPixelBuffer, Double) async -> Void) async throws {
        let track = try await asset.loadTracks(withMediaType: .video)[0]
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ])
        reader.add(output)
        reader.startReading()

        while let sample = output.copyNextSampleBuffer() {
            guard let pixels = CMSampleBufferGetImageBuffer(sample) else { continue }
            await body(pixels, sample.presentationTimeStamp.seconds)
        }
    }

    /// Calls `body` with every audio buffer in order, as 32-bit float PCM
    func forEachAudioBuffer(_ body: (CMSampleBuffer) -> Void) async throws {
        guard let track = try await asset.loadTracks(withMediaType: .audio).first
        else {
            return
        }

        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsNonInterleaved: false,
            AVLinearPCMIsBigEndianKey: false
        ])
        reader.add(output)
        reader.startReading()

        while let sample = output.copyNextSampleBuffer() {
            body(sample)
        }
    }
}

/// Things that can go wrong reading or rendering a video
enum LabError: Error {
    case noVideo
    case renderFailed
}
