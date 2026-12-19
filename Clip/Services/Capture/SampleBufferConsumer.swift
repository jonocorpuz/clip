//
//  SampleBufferConsumer.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import CoreMedia

/// Anything that wants the live camera and microphone feed
///
/// `CameraPipeline` hands every buffer to each registered consumer on its output queue.
/// Consumers must return quickly; anything slow belongs on their own queue.
///
/// - Note: Called on the capture output queue, never the main actor
nonisolated protocol SampleBufferConsumer: AnyObject, Sendable {
    func consumeVideo(_ sampleBuffer: CMSampleBuffer)
    func consumeAudio(_ sampleBuffer: CMSampleBuffer)
}
