//
//  ContentView.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import SwiftUI

/// Root container for the app's screens
///
/// - Note: Home is the only top-level screen for now; onboarding and the camera assistant will branch from here
struct ContentView: View {
    let store: SessionStore

    var body: some View {
        HomeView(store: store)
    }
}

#Preview {
    ContentView(store: .preview)
}
