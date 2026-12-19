//
//  Color+Extensions.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import SwiftUI

extension Color {
    /// Primary brand accent for headers, the record pill and highlights
    ///
    /// - Note: Matches Hex #EC7A5C
    static let clipCoral = Color(red: 236/255, green: 122/255, blue: 92/255)

    /// Lighter coral used as the fading end of header gradients
    ///
    /// - Note: Matches Hex #F6B9A6
    static let clipCoralSoft = Color(red: 246/255, green: 185/255, blue: 166/255)

    /// Near-black for text, icons and the stop button
    ///
    /// - Note: Use this instead of '.black'. Matches Hex #1D1D1F
    static let clipInk = Color(red: 29/255, green: 29/255, blue: 31/255)

    /// Pale blue-grey app background
    ///
    /// - Note: Matches Hex #DCE4E9
    static let clipMist = Color(red: 220/255, green: 228/255, blue: 233/255)

    /// Off-white card surface
    ///
    /// - Note: Matches Hex #F5F9FA
    static let clipCard = Color(red: 245/255, green: 249/255, blue: 250/255)

    /// Muted text for subtitles, dates and durations
    ///
    /// - Note: Matches Hex #6B7378
    static let clipSubtle = Color(red: 107/255, green: 115/255, blue: 120/255)

    /// Calm light grey used behind Home, session detail and settings
    ///
    /// - Note: Matches Hex #EEEFF1
    static let clipBackground = Color(red: 238/255, green: 239/255, blue: 241/255)
}
