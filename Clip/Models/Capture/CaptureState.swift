//
//  CaptureState.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import Foundation

/// Lifecycle of the camera pipeline
nonisolated enum CaptureState: Equatable {
    case idle
    case configuring
    case running
    case failed(String)
}
