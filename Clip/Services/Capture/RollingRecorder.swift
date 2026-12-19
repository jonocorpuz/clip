//
//  RollingRecorder.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import AVFoundation
import os

/// Records the camera feed as short rotating segment files and cuts clips out of them
///
/// Only the last few seconds are ever kept on disk. Each segment is its own movie file, so old
/// footage is dropped by deleting files and a clip is just the newest segments stitched together
/// without re-encoding.
///
/// - Note: Not main-actor isolated. All state is touched only on its own serial queue
nonisolated final class RollingRecorder: SampleBufferConsumer, @unchecked Sendable {

    // MARK: - Types

    /// Reasons a recording or export can fail
    enum RecorderError: Error {
        case noFootage
        case writerFailed(String)
        case exportFailed(String)
    }

    /// A finished segment file and the camera timestamps it covers
    private struct Segment {
        let url: URL
        let startPTS: CMTime
        let endPTS: CMTime
    }

    /// The writer currently receiving buffers
    private struct ActiveSegment {
        let writer: AVAssetWriter
        let videoInput: AVAssetWriterInput
        let audioInput: AVAssetWriterInput
        let url: URL
        let startPTS: CMTime
        var lastVideoPTS: CMTime
        var lastVideoDuration: CMTime
    }

    // MARK: - Constants

    private struct RecorderConst {
        static let segmentSeconds: Double = 2
        static let retainSeconds: Double = 12
        static let folderName = "RollingBuffer"
        static let width = 1920
        static let height = 1080
        static let bitsPerFrame = 250_000
        static let audioSampleRate = 44_100
        static let audioBitRate = 64_000
        static let timescale: CMTimeScale = 600
    }

    // MARK: - Properties

    private let queue = DispatchQueue(label: "clip.recorder")
    private let logger = Logger(subsystem: "Clip", category: "RollingRecorder")
    private let folder: URL
    private let frameRate: Int
    private let finishGroup = DispatchGroup()

    private var active: ActiveSegment?
    private var segments: [Segment] = []
    private var newestPTS: CMTime = .invalid
    private var newestWallClock = Date()
    private var exportsInFlight = 0

    // MARK: - Lifecycle

    /// - Parameter frameRate: Capture frame rate, used to size the video bitrate
    init(frameRate: Int) {
        self.frameRate = frameRate
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(RecorderConst.folderName)
        wipeFolder()
    }

    /// Cancels the writer in progress and deletes every segment
    func reset() {
        queue.async { [self] in
            if let current = active {
                current.writer.cancelWriting()
            }

            active = nil
            segments.removeAll()
            newestPTS = .invalid
            wipeFolder()
        }
    }

    // MARK: - Appending

    /// Feeds one video frame; rotates to a new segment file when the current one is old enough
    func consumeVideo(_ sampleBuffer: CMSampleBuffer) {
        // Sample buffers are immutable once delivered, so handing one to the queue is safe
        nonisolated(unsafe) let buffer = sampleBuffer
        queue.async { [self] in
            let pts = buffer.presentationTimeStamp
            newestPTS = pts
            newestWallClock = Date()

            if let current = active {
                let age = (pts - current.startPTS).seconds

                if age >= RecorderConst.segmentSeconds {
                    finish(endingAt: pts)
                }
            }

            if active == nil {
                startSegment(with: buffer)
            }

            write(video: buffer)
        }
    }

    /// Feeds one audio buffer to the current segment
    func consumeAudio(_ sampleBuffer: CMSampleBuffer) {
        nonisolated(unsafe) let buffer = sampleBuffer
        queue.async { [self] in
            guard let current = active,
                  current.writer.status == .writing,
                  current.audioInput.isReadyForMoreMediaData,
                  buffer.presentationTimeStamp >= current.startPTS
            else {
                return
            }

            current.audioInput.append(buffer)
        }
    }

    // MARK: - Export

    /// Which part of the buffer to cut into a clip
    enum ClipWindow {
        /// The newest footage, this many seconds long
        case lastSeconds(Double)

        /// An exact span on the capture clock, in seconds
        case range(start: Double, end: Double)
    }

    /// Everything an export needs to know about the buffer at one instant
    private struct BufferSnapshot {
        let segments: [Segment]
        let newestPTS: CMTime
        let newestWallClock: Date
    }

    /// Cuts part of the buffer into one new movie file, without re-encoding
    ///
    /// - Parameters:
    ///   - window: The footage to keep. Clamped to what the buffer still holds
    ///   - frameRate: Frame rate to record on the returned clip
    /// - Throws: `RecorderError.noFootage` if the buffer holds nothing in the window
    func export(_ window: ClipWindow, frameRate: FrameRate) async throws -> CapturedClip {
        let snapshot = await takeSnapshot()

        defer {
            queue.async { [self] in
                exportsInFlight -= 1
            }
        }

        guard let oldest = snapshot.segments.first, let newest = snapshot.segments.last
        else {
            throw RecorderError.noFootage
        }

        let (requestedStart, requestedEnd) = resolve(window, newestEnd: newest.endPTS)
        let start = max(requestedStart, oldest.startPTS)
        let end = min(requestedEnd, newest.endPTS)
        let wanted = snapshot.segments.filter { $0.endPTS > start && $0.startPTS < end }

        guard let first = wanted.first, end > start
        else {
            throw RecorderError.noFootage
        }

        let composition = try await stitch(wanted)

        // Segments are back to back, so composition time is capture time minus the first segment's start
        let trim = CMTimeRange(start: start - first.startPTS, end: end - first.startPTS)
        let outputURL = folder.deletingLastPathComponent().appendingPathComponent("Clip-\(UUID().uuidString).mov")

        guard let exporter = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetPassthrough)
        else {
            throw RecorderError.exportFailed("Could not create export session")
        }

        exporter.timeRange = trim

        do {
            try await exporter.export(to: outputURL, as: .mov)
        }

        catch {
            throw RecorderError.exportFailed(error.localizedDescription)
        }

        let secondsBeforeNewest = (snapshot.newestPTS - start).seconds

        return CapturedClip(
            fileURL: outputURL,
            duration: trim.duration.seconds,
            frameRate: frameRate,
            recordedAt: snapshot.newestWallClock.addingTimeInterval(-secondsBeforeNewest),
            startTime: start.seconds
        )
    }

    /// Turns a window into start and end times on the capture clock
    private func resolve(_ window: ClipWindow, newestEnd: CMTime) -> (CMTime, CMTime) {
        switch window {
        case .lastSeconds(let seconds):
            return (newestEnd - time(seconds), newestEnd)

        case .range(let start, let end):
            return (time(start), time(end))
        }
    }

    /// Joins segment files end to end into one composition
    private func stitch(_ segments: [Segment]) async throws -> AVMutableComposition {
        let composition = AVMutableComposition()

        guard let videoTrack = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
              let audioTrack = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        else {
            throw RecorderError.exportFailed("Could not create composition tracks")
        }

        var cursor = CMTime.zero

        for segment in segments {
            let asset = AVURLAsset(url: segment.url)

            guard let sourceVideo = try await asset.loadTracks(withMediaType: .video).first
            else {
                continue
            }

            let videoRange = try await sourceVideo.load(.timeRange)
            try videoTrack.insertTimeRange(videoRange, of: sourceVideo, at: cursor)

            if cursor == .zero {
                videoTrack.preferredTransform = try await sourceVideo.load(.preferredTransform)
            }

            if let sourceAudio = try await asset.loadTracks(withMediaType: .audio).first {
                let audioRange = try await sourceAudio.load(.timeRange)
                let clipped = CMTimeRange(start: audioRange.start, duration: min(audioRange.duration, videoRange.duration))
                try audioTrack.insertTimeRange(clipped, of: sourceAudio, at: cursor)
            }

            cursor = cursor + videoRange.duration
        }

        // No microphone means no audio; an empty track would make the export fail
        if audioTrack.segments.isEmpty {
            composition.removeTrack(audioTrack)
        }

        return composition
    }

    /// Finishes the in-progress segment, waits for every pending file, and describes the buffer
    ///
    /// Also pins the files so pruning cannot delete them mid-export.
    private func takeSnapshot() async -> BufferSnapshot {
        return await withCheckedContinuation { continuation in
            queue.async { [self] in
                exportsInFlight += 1
                finish(endingAt: nil)

                finishGroup.notify(queue: queue) { [self] in
                    continuation.resume(returning: BufferSnapshot(segments: segments,
                                                                  newestPTS: newestPTS,
                                                                  newestWallClock: newestWallClock))
                }
            }
        }
    }

    private func time(_ seconds: Double) -> CMTime {
        return CMTime(seconds: seconds, preferredTimescale: RecorderConst.timescale)
    }

    // MARK: - Segment management

    /// Opens a new segment writer and starts its session at `buffer`'s timestamp
    private func startSegment(with buffer: CMSampleBuffer) {
        let url = folder.appendingPathComponent("\(UUID().uuidString).mov")

        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let writer = try AVAssetWriter(outputURL: url, fileType: .mov)

            let videoSettings: [String: Any] = [
                AVVideoCodecKey: AVVideoCodecType.hevc,
                AVVideoWidthKey: RecorderConst.width,
                AVVideoHeightKey: RecorderConst.height,
                AVVideoCompressionPropertiesKey: [
                    AVVideoAverageBitRateKey: RecorderConst.bitsPerFrame * frameRate,
                    AVVideoExpectedSourceFrameRateKey: frameRate
                ]
            ]
            let videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
            videoInput.expectsMediaDataInRealTime = true
            // Sensor frames are landscape; rotate on playback instead of rotating pixel buffers
            videoInput.transform = CGAffineTransform(
                a: 0, b: 1, c: -1, d: 0,
                tx: CGFloat(RecorderConst.height), ty: 0
            )

            let audioSettings: [String: Any] = [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVNumberOfChannelsKey: 1,
                AVSampleRateKey: RecorderConst.audioSampleRate,
                AVEncoderBitRateKey: RecorderConst.audioBitRate
            ]
            let audioInput = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
            audioInput.expectsMediaDataInRealTime = true

            writer.add(videoInput)
            writer.add(audioInput)
            writer.startWriting()
            writer.startSession(atSourceTime: buffer.presentationTimeStamp)

            active = ActiveSegment(
                writer: writer,
                videoInput: videoInput,
                audioInput: audioInput,
                url: url,
                startPTS: buffer.presentationTimeStamp,
                lastVideoPTS: buffer.presentationTimeStamp,
                lastVideoDuration: .zero
            )
        }

        catch {
            logger.error("Could not start segment: \(error.localizedDescription)")
            active = nil
        }
    }

    private func write(video buffer: CMSampleBuffer) {
        guard var current = active
        else {
            return
        }

        guard current.writer.status == .writing
        else {
            logger.error("Writer failed: \(current.writer.error?.localizedDescription ?? "unknown")")
            current.writer.cancelWriting()
            try? FileManager.default.removeItem(at: current.url)
            active = nil
            return
        }

        guard current.videoInput.isReadyForMoreMediaData
        else {
            logger.debug("Dropped a video frame, encoder busy")
            return
        }

        current.videoInput.append(buffer)
        current.lastVideoPTS = buffer.presentationTimeStamp
        current.lastVideoDuration = buffer.duration.isValid ? buffer.duration : .zero
        active = current
    }

    /// Closes the active segment and records it once the file is complete
    ///
    /// - Parameter endTime: Where the segment ends. `nil` means just after its last frame
    private func finish(endingAt endTime: CMTime?) {
        guard let current = active
        else {
            return
        }

        active = nil
        let end = endTime ?? (current.lastVideoPTS + current.lastVideoDuration)

        guard current.writer.status == .writing, end > current.startPTS
        else {
            current.writer.cancelWriting()
            try? FileManager.default.removeItem(at: current.url)
            return
        }

        current.videoInput.markAsFinished()
        current.audioInput.markAsFinished()
        current.writer.endSession(atSourceTime: end)

        nonisolated(unsafe) let finished = current
        finishGroup.enter()
        current.writer.finishWriting { [self] in
            queue.async { [self] in
                defer { finishGroup.leave() }

                if finished.writer.status == .completed {
                    segments.append(Segment(url: finished.url, startPTS: finished.startPTS, endPTS: end))
                    prune()
                }

                else {
                    logger.error("Segment failed: \(finished.writer.error?.localizedDescription ?? "unknown")")
                    try? FileManager.default.removeItem(at: finished.url)
                }
            }
        }
    }

    /// Deletes segments that ended more than `retainSeconds` before the newest frame
    private func prune() {
        guard exportsInFlight == 0, newestPTS.isValid
        else {
            return
        }

        let cutoff = newestPTS - CMTime(seconds: RecorderConst.retainSeconds, preferredTimescale: RecorderConst.timescale)
        let stale = segments.filter { $0.endPTS < cutoff }

        for segment in stale {
            try? FileManager.default.removeItem(at: segment.url)
        }

        segments.removeAll { $0.endPTS < cutoff }
    }

    private func wipeFolder() {
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }
}
