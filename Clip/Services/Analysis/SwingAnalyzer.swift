//
//  SwingAnalyzer.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import AVFoundation
import ImageIO

/// Everything learned from one pass over a swing clip
nonisolated struct SwingAnalysis: Sendable {
    /// The golfer's pose in every analysed frame, in clip time
    let poseFrames: [PoseFrame]

    /// Checkpoint times, in seconds from the start of the clip
    let positions: [SwingPosition: Double]
}

/// Runs once per saved swing, in the background: tracks the golfer through the clip and finds P1–P10
///
/// Only the part of the clip around the swing is analysed, at up to 120 fps, so the cost stays
/// at a few hundred pose requests per swing no matter how long the session runs.
///
/// - Note: Not main-actor isolated; call it from a background task
nonisolated struct SwingAnalyzer: Sendable {

    // MARK: - Constants

    private struct AnalyzerConst {
        /// Analysis starts this long before impact, to cover address
        static let secondsBeforeImpact: Double = 2.5

        /// Analysis ends this long after impact, to cover the finish
        static let secondsAfterImpact: Double = 1.5

        /// Highest rate frames are analysed at; 240 fps clips use every other frame
        static let maximumAnalysisRate: Double = 120
    }

    private let estimator = PoseEstimator()
    private let positionDetector = PositionDetector()

    // MARK: - Analysis

    /// Tracks the golfer through the swing and finds the checkpoints
    ///
    /// - Parameters:
    ///   - clipURL: The saved swing clip
    ///   - impactTime: Impact, in seconds from the start of the clip
    func analyse(clipURL: URL, impactTime: Double) async throws -> SwingAnalysis {
        let asset = AVURLAsset(url: clipURL)

        guard let track = try await asset.loadTracks(withMediaType: .video).first
        else {
            throw AnalyzerError.noVideo
        }

        let orientation = Self.orientation(for: try await track.load(.preferredTransform))
        let frameRate = Double(try await track.load(.nominalFrameRate))
        let stride = max(1, Int((frameRate / AnalyzerConst.maximumAnalysisRate).rounded()))

        let start = max(0, impactTime - AnalyzerConst.secondsBeforeImpact)
        let range = CMTimeRange(start: CMTime(seconds: start, preferredTimescale: 600),
                                end: CMTime(seconds: impactTime + AnalyzerConst.secondsAfterImpact, preferredTimescale: 600))

        let reader = try AVAssetReader(asset: asset)
        reader.timeRange = range

        // Full-range 420 is the camera's native format, so no conversion is needed
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        ])
        reader.add(output)
        reader.startReading()

        var frames: [PoseFrame] = []
        var index = 0

        while let sample = output.copyNextSampleBuffer() {
            defer { index += 1 }

            guard index % stride == 0, let pixels = CMSampleBufferGetImageBuffer(sample) else { continue }

            if let pose = await estimator.pose(in: pixels, orientation: orientation, at: sample.presentationTimeStamp.seconds) {
                frames.append(pose)
            }
        }

        if reader.status == .failed {
            throw reader.error ?? AnalyzerError.noVideo
        }

        let positions = positionDetector.positions(in: frames, impactTime: impactTime)
        return SwingAnalysis(poseFrames: frames, positions: positions)
    }

    // MARK: - Orientation

    /// Maps a track transform to the rotation Vision needs for an upright golfer
    ///
    /// - Note: Clips the app records store landscape frames with a 90° transform; Camera app videos are often already upright
    static func orientation(for transform: CGAffineTransform) -> CGImagePropertyOrientation {
        switch (transform.a, transform.b, transform.c, transform.d) {
        case (0, 1, -1, 0): return .right
        case (0, -1, 1, 0): return .left
        case (-1, 0, 0, -1): return .down
        default: return .up
        }
    }

    /// Reasons an analysis can fail
    enum AnalyzerError: Error {
        case noVideo
    }
}
