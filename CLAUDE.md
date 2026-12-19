# CLAUDE.md

Clip is a personal iOS app (SwiftUI, iOS 27, iPhone 18 Pro) that records golf practice from a tripod
and produces a gallery of swings, each with a clip and stills at the P1–P10 positions.
See `ARCHITECTURE.md` for the pipeline design.

---

## Working Rules

1. **Lightweight first.** Real-time work must be cheap (audio + low-rate pose). Heavier analysis runs
   once per detected swing, on a few seconds of frames, never on the whole session.
2. **Thin, verified slices.** Build one working end-to-end path before widening. Build the project
   (`xcodebuild` or the Xcode MCP tools) before calling anything done.
3. **Read before you write.** Another agent or the developer may have changed a file; re-read it first.
4. **Git (this is a portfolio project, so history is part of the product).**
   - Never commit to `main` directly. Work on `feature/<name>`, `bug/<name>` or `refactor/<name>`, and merge by PR.
   - Commit often: one logical change per commit, and the build passes at every commit.
   - Conventional prefixes, lowercase, imperative, short: `feat:`, `bug:`, `refactor:`, `doc:`, `test:`, `chore:`.
     Add a body when the *why* isn't obvious.
   - No `Co-Authored-By` trailers or AI attribution in commits or PRs.
   - PR descriptions have four sections: **Summary** (what and why), **Changes** (grouped by area),
     **Testing** (what was built or run, and what still needs a device), and **Next**.
5. **Secrets.** Never commit keys. Any secret config goes in a git-ignored `Secrets.swift`.
6. `Guage/` is a reference project for code style only. It is git-ignored; never edit it or build it.

---

## Code Style

Readability and modularity come before cleverness. Match the conventions below (modelled on `Guage/`).

### Structure

```text
Clip/
├── App/          # @main entry point and root ContentView
├── Models/       # Plain value types (structs/enums), Codable where persisted
├── Views/        # Full screens, one per file
├── Components/   # Small reusable views, ButtonStyles, Color+Extensions
├── Services/     # Camera, detection, storage: one responsibility per type
└── <Feature>/    # A multi-screen flow gets its own folder (e.g. Onboarding/)
Shared/           # Compiled into both the app and ClipWidgets (colour tokens, Live Activity attributes)
ClipWidgets/      # Widget extension: the recording Live Activity / Dynamic Island
ClipTests/        # Swift Testing unit tests and recorded swing fixtures
```

- One primary type per file; file named after it. Keep files short (~300 lines max) and split when they grow.
- **Domain models are first-class and composable.** `Models/` is grouped by domain (`Session/`, `Capture/`,
  `Pose/`, `Detection/`). Before adding data, decide which model owns it. `Session` is the root: it owns
  its swings, and each swing owns its club, checkpoints and pose track. Keep ownership one-way, so a future
  `Profile` can own sessions without reshaping them. See ARCHITECTURE.md §6.
- Views never talk to AVFoundation/Vision directly. They bind to a store; the store calls services.

### Documentation

Every type and every non-obvious property or function gets a `///` doc comment:

```swift
/// One-line summary of what this is
///
/// Longer explanation of behaviour, when needed.
///
/// - Note: Caveats, defaults, or units (e.g. "Matches Hex #292929", "Defaults to '.home'")
```

- Use `// MARK: - Section Name` to group related members in longer types.
- Inline `//` comments explain *why*, not *what*.
- Keep the Xcode file header (`//  FileName.swift`, `//  Clip`, `//  Created by ...`).

### Swift conventions

- `else` and `catch` go on their own line after the closing brace, separated by a blank line:

  ```swift
  if remaining <= threshold {
      return .red
  }

  else {
      return .menuGreenAccent
  }
  ```

- Computed properties for derived state, with explicit `return` when the body has more than one line.
- Group constants in a private nested struct (e.g. `private struct TimeConst { static let ... }`); no magic numbers.
- Enums with `String` raw values for user-facing categories.
- Services that wrap a single system resource are singletons (`static let shared`).
- State: `@Observable` stores, injected at the root and passed down explicitly (the modern
  equivalent of Guage's `ObservableObject` + `@StateObject`). Use Swift concurrency (`async`/`await`, actors)
  for camera and analysis work, not completion handlers.
- Logging uses `os.Logger` with a subsystem/category per service, not `print`.

### SwiftUI conventions

- Colours come from a `Color` extension with named tokens (`Color.menuBlack`, etc.), each documented with its hex.
- Reusable controls are small `View`s with `let` inputs and an `action: () -> Void` closure, or custom `ButtonStyle`s.
- Every view file ends with a `#Preview` that uses mock data.
- SF Symbols for icons.
