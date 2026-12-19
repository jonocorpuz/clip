//
//  SwingPosition.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import Foundation

/// The ten checkpoints of the P-system swing model
///
/// - Note: String raw values keep the JSON readable ("p1" ... "p10")
nonisolated enum SwingPosition: String, CaseIterable, Codable, CodingKeyRepresentable, Identifiable {
    case p1, p2, p3, p4, p5, p6, p7, p8, p9, p10

    var id: String { rawValue }

    /// Short label, e.g. "P4"
    var label: String {
        return rawValue.uppercased()
    }

    /// Name of the checkpoint, e.g. "Top"
    var title: String {
        switch self {
        case .p1: return "Address"
        case .p2: return "Shaft Parallel"
        case .p3: return "Lead Arm Parallel"
        case .p4: return "Top"
        case .p5: return "Lead Arm Parallel"
        case .p6: return "Shaft Parallel"
        case .p7: return "Impact"
        case .p8: return "Shaft Parallel"
        case .p9: return "Trail Arm Parallel"
        case .p10: return "Finish"
        }
    }
}
