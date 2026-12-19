//
//  SessionDetailView.swift
//  Clip
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import SwiftUI

/// One session: summary header and a grid of its swings
///
/// - Note: Looks the session up by ID so swings kept while recording appear immediately
struct SessionDetailView: View {
    let store: SessionStore
    let sessionID: UUID

    @State private var isRenaming = false
    @State private var draftName = ""

    private struct Const {
        static let radius: CGFloat = 28
        static let spacing: CGFloat = 14
    }

    private let columns = [GridItem(.flexible(), spacing: Const.spacing),
                           GridItem(.flexible(), spacing: Const.spacing)]

    var body: some View {
        if let session = store.session(with: sessionID) {
            content(for: session)
        }

        else {
            ContentUnavailableView("Session deleted", systemImage: "trash")
        }
    }

    private func content(for session: Session) -> some View {
        ScrollView {
            VStack(spacing: 20) {
                header(session)

                if session.swings.isEmpty {
                    Text("No swings kept in this session.")
                        .font(.system(.subheadline, design: .rounded))
                        .foregroundStyle(Color.clipSubtle)
                        .padding(.top, 40)
                }

                else {
                    grid(session)
                }
            }
            .padding()
        }
        .background(Color.clipBackground)
        .navigationTitle(session.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    draftName = session.name
                    isRenaming = true
                } label: {
                    Label("Rename", systemImage: "pencil")
                }
            }
        }
        .alert("Rename session", isPresented: $isRenaming) {
            TextField("Name", text: $draftName)
            Button("Cancel", role: .cancel) {}
            Button("Save") { store.renameSession(session.id, to: draftName) }
        }
    }

    // MARK: - Subviews

    private func header(_ session: Session) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("\(session.swings.count) \(session.swings.count == 1 ? "swing" : "swings")")
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .foregroundStyle(.white)

            HStack(spacing: 18) {
                stat("calendar", session.startedAt.dottedLabel)
                stat("clock", session.duration.clockLabel)
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [.clipCoral, .clipCoralSoft],
                           startPoint: .topLeading,
                           endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: Const.radius, style: .continuous)
        )
    }

    private func stat(_ symbol: String, _ text: String) -> some View {
        Label(text, systemImage: symbol)
            .font(.system(.caption, design: .monospaced, weight: .semibold))
            .foregroundStyle(.white.opacity(0.95))
    }

    private func grid(_ session: Session) -> some View {
        LazyVGrid(columns: columns, spacing: Const.spacing) {
            ForEach(session.swings) { swing in
                NavigationLink {
                    SwingDetailView(store: store, session: session, swing: swing)
                } label: {
                    SwingThumbnail(swing: swing, clipURL: store.clipURL(for: swing, in: session))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

#Preview {
    NavigationStack {
        SessionDetailView(store: .preview, sessionID: MockLibrary.sampleSessions[1].id)
    }
}
