//
//  Club.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import Foundation

/// The club a swing was hit with
///
/// - Note: String raw values are the full names, e.g. "7 Iron", and are what gets saved
nonisolated enum Club: String, CaseIterable, Codable, Identifiable, Sendable {
    case driver = "Driver"
    case threeWood = "3 Wood"
    case fiveWood = "5 Wood"
    case hybrid = "Hybrid"
    case fourIron = "4 Iron"
    case fiveIron = "5 Iron"
    case sixIron = "6 Iron"
    case sevenIron = "7 Iron"
    case eightIron = "8 Iron"
    case nineIron = "9 Iron"
    case pitchingWedge = "Pitching Wedge"
    case gapWedge = "Gap Wedge"
    case sandWedge = "Sand Wedge"
    case lobWedge = "Lob Wedge"

    var id: String { rawValue }

    /// Full name, e.g. "Pitching Wedge"
    var name: String {
        return rawValue
    }

    /// Compact label for chips and thumbnails, e.g. "7i", "PW"
    var shortLabel: String {
        switch self {
        case .driver: return "Dr"
        case .threeWood: return "3W"
        case .fiveWood: return "5W"
        case .hybrid: return "Hy"
        case .fourIron: return "4i"
        case .fiveIron: return "5i"
        case .sixIron: return "6i"
        case .sevenIron: return "7i"
        case .eightIron: return "8i"
        case .nineIron: return "9i"
        case .pitchingWedge: return "PW"
        case .gapWedge: return "GW"
        case .sandWedge: return "SW"
        case .lobWedge: return "LW"
        }
    }
}
