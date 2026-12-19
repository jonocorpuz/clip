//
//  ClipApp.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import SwiftUI

/// App entry point
///
/// Builds the one `SessionStore` from the real camera and file-system services and hands it to the view tree.
@main
struct ClipApp: App {
    @State private var store = SessionStore(capture: CaptureService(), library: SessionLibrary())

    var body: some Scene {
        WindowGroup {
            ContentView(store: store)
        }
    }
}
