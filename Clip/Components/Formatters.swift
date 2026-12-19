//
//  Formatters.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import Foundation

extension Double {
    /// Seconds formatted as a clock, e.g. "00:18:43"
    ///
    /// - Note: Hours, minutes and seconds, always two digits each
    var clockLabel: String {
        let total = max(0, Int(self))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
    }
}

extension Date {
    private struct FormatConst {
        static let dotted: DateFormatter = {
            let formatter = DateFormatter()
            formatter.dateFormat = "dd.MM.yyyy"
            return formatter
        }()
    }

    /// Date formatted with dots, e.g. "14.10.2026"
    var dottedLabel: String {
        return FormatConst.dotted.string(from: self)
    }

    /// Time of day in the user's locale, e.g. "2:41 PM"
    var timeLabel: String {
        return formatted(date: .omitted, time: .shortened)
    }
}
