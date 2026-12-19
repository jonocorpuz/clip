//
//  ClipWidgetsBundle.swift
//  ClipWidgets
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import SwiftUI
import WidgetKit

/// Entry point for Clip's widget extension, which hosts the recording Live Activity
@main
struct ClipWidgetsBundle: WidgetBundle {
    var body: some Widget {
        RecordingLiveActivity()
    }
}
