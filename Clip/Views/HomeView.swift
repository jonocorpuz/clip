//
//  HomeView.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import SwiftUI

/// Root screen: header, session cards and the floating record pill
struct HomeView: View {
    let store: SessionStore

    @State private var showRecord = false
    @State private var showSettings = false
    @State private var renamingSession: Session?
    @State private var draftName = ""

    private struct Const {
        static let radius: CGFloat = 28
        static let logoSize: CGFloat = 30
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                Color.clipBackground.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        header

                        if let message = store.errorMessage {
                            errorBanner(message)
                        }

                        if store.sessions.isEmpty {
                            emptyState
                        }

                        else {
                            sessionList
                        }
                    }
                    .padding(.horizontal)
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: UUID.self) { sessionID in
                SessionDetailView(store: store, sessionID: sessionID)
            }
            .safeAreaInset(edge: .bottom) { pill }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(store: store)
                .presentationDetents([.medium, .large])
        }
        .fullScreenCover(isPresented: $showRecord) {
            RecordView(store: store)
        }
        .alert("Rename session", isPresented: isRenaming) {
            TextField("Name", text: $draftName)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                if let session = renamingSession {
                    store.renameSession(session.id, to: draftName)
                }
            }
        }
        .onChange(of: store.isRecording) { _, isRecording in
            showRecord = isRecording
        }
    }

    /// Bridges the optional session being renamed to the alert's presentation flag
    private var isRenaming: Binding<Bool> {
        return Binding(
            get: { renamingSession != nil },
            set: { if !$0 { renamingSession = nil } }
        )
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                ClipLogo(size: Const.logoSize)

                Spacer()

                Button { showSettings = true } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Color.clipCoral)
                        .frame(width: 44, height: 44)
                        .background(Color.clipInk, in: Circle())
                }
                .accessibilityLabel("Settings")
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(greeting)
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .foregroundStyle(Color.clipSubtle)
                Text("Ready to record your session.")
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.clipInk)
                Text(summary)
                    .font(.system(.footnote, design: .monospaced))
                    .foregroundStyle(Color.clipSubtle)
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())

        switch hour {
        case 5..<12: return "Good morning"
        case 12..<17: return "Good afternoon"
        default: return "Good evening"
        }
    }

    private var summary: String {
        let swings = store.sessions.reduce(0) { $0 + $1.swings.count }
        return "\(store.sessions.count) sessions · \(swings) swings"
    }

    // MARK: - Content

    private var sessionList: some View {
        LazyVStack(spacing: 16) {
            ForEach(store.sessions) { session in
                NavigationLink(value: session.id) {
                    SessionCard(session: session)
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button {
                        draftName = session.name
                        renamingSession = session
                    } label: {
                        Label("Rename", systemImage: "pencil")
                    }

                    Button(role: .destructive) {
                        store.deleteSession(session)
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                    .disabled(session.isActive)
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "figure.golf")
                .font(.system(size: 40))
                .foregroundStyle(Color.clipCoral)
            Text("No sessions yet")
                .font(.system(.title3, design: .rounded, weight: .bold))
                .foregroundStyle(Color.clipInk)
            Text("Set your phone on a tripod and tap Start session.")
                .font(.system(.subheadline, design: .rounded))
                .foregroundStyle(Color.clipSubtle)
                .multilineTextAlignment(.center)
        }
        .padding(32)
        .frame(maxWidth: .infinity)
        .background(Color.clipCard, in: RoundedRectangle(cornerRadius: Const.radius, style: .continuous))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Color.clipCoral)
            Text(message)
                .font(.system(.footnote, design: .rounded, weight: .medium))
                .foregroundStyle(Color.clipInk)
            Spacer()
            Button { store.errorMessage = nil } label: {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Color.clipSubtle)
            }
            .accessibilityLabel("Dismiss")
        }
        .padding(14)
        .background(Color.clipCard, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    // MARK: - Record Pill

    private var pill: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            RecordPill(isRecording: store.isRecording,
                       elapsed: store.activeSession?.duration ?? 0) {
                if store.isRecording {
                    showRecord = true
                }

                else {
                    Task { await store.startSession() }
                }
            }
        }
        .padding(.horizontal)
        .padding(.bottom, 8)
    }
}

#Preview {
    HomeView(store: .preview)
}
