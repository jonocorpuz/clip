//
//  GolferStatus.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import Foundation

/// Whether the camera can currently see someone to track
nonisolated enum GolferStatus: Equatable, Sendable {
    case searching
    case found
}
