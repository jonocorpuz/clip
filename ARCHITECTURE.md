# Clip: Architecture

Clip runs on an iPhone on a tripod at a driving-range bay, filming down-the-line. It records continuously,
detects each swing, keeps only that swing's clip, and marks P1–P10 on it. Each swing appears in the in-app
gallery a few seconds after the shot. It works for right- and left-handed golfers.

**Planned later:** a skeleton overlay on the golfer, comparison against tour-pro swings, and a camera-setup assistant.
The architecture below is shaped so those features plug in without reworking anything.

---

## 1. Core Idea: Pose Is the Backbone

Every feature, now and later, runs on the same thing: **a time series of body joints**. So body pose is
computed once, stored in one golfer-relative format, and shared by everything that needs it.

```mermaid
flowchart LR
    Cam["CaptureService"] -->|"~15 fps, downscaled"| Live["Live pose\n(kept in memory only)"]
    Cam -->|audio| Impact["ImpactListener"]
    Cam --> Ring["RollingRecorder"]

    Live --> Detector["SwingDetector"]
    Impact --> Detector
    Live --> Assistant["CameraAssistant (later)"]

    Detector -->|"swing window"| Ring
    Ring -->|"clip.mov"| ClipPose["Clip pose pass\nevery frame of ~3 s"]
    ClipPose --> Track[("PoseTrack\nsaved with the swing")]

    Track --> Positions["PositionDetector\nP1–P10"]
    Track --> Skeleton["SkeletonOverlay (later)"]
    Track --> Compare["ProComparison (later)"]
```

There are two pose passes, each kept as cheap as possible:

| Pass | When | Rate | Used by | Kept? |
| :--- | :--- | :--- | :--- | :--- |
| Live | While recording | ~15 fps, small frames | Swing detection, camera assistant | No |
| Clip | Once per swing, in the background | Every frame of ~3 s (~360 at 120 fps) | Positions, skeleton, comparison | Yes, as `PoseTrack` (~100 KB) |

Pose comes from Apple Vision's body-pose request, which runs on the Neural Engine and needs no model of our own.
A 3D pose request (with LiDAR depth on Pro phones) can replace it later behind the same `PoseProvider` protocol.

### 1.1 Golfer-relative coordinates
Raw joint positions depend on where the camera stands and on handedness. Before anything else uses them,
`PoseNormalizer` converts each frame:

- **Origin:** mid-hip at address (P1).
- **Scale:** torso length (mid-shoulder to mid-hip) = 1.0, so distance from the camera doesn't matter.
- **Handedness:** detected at address from which way the golfer faces. Left-handed tracks are mirrored, so all
  downstream logic is written once, for a right-hander.

This one step is what makes left-handed support, pro comparison and swing-to-swing comparison possible.

---

## 2. Capture

- **Frame rate:** user setting of **60 / 120 / 240 fps**, default **120**, at 1080p HEVC.
- **Shutter priority:** custom exposure with the shortest shutter the light allows. The target is
  1/2000 s, with a floor of 1/1000 s; ISO floats to make up the difference. When ISO hits its limit, the UI warns
  "too dark for a sharp club" instead of quietly lengthening the shutter. Shutter speed is independent of frame rate.
- Focus and exposure lock once the golfer is at address, so they don't drift mid-swing.
- Video and audio share the session clock, so the impact time from audio maps exactly onto video frames.

`RollingRecorder` writes ~2 s segment files and keeps only the last ~10 s. A confirmed swing keeps
`[impact − 3 s, impact + 2 s]` as one clip and deletes the rest. Nothing else is stored.

---

## 3. Swing Detection (live)

`SwingDetector` is a small state machine fed by two cheap signals:

```mermaid
stateDiagram-v2
    [*] --> Idle
    Idle --> Address: primary golfer still, hands low
    Address --> Backswing: hands rise
    Backswing --> Downswing: hands reverse at top
    Downswing --> Confirmed: impact sound within window
    Downswing --> PracticeSwing: hands pass address zone, no sound
    Confirmed --> Idle: save clip
    PracticeSwing --> Idle: save only if setting on
```

- **Primary golfer:** the largest body near the centre of the frame at address. Neighbours who walk
  through the edge of the frame are ignored.
- **Impact sound:** a sharp transient in the mic signal. On its own it never triggers a save, because at a range
  most impact sounds belong to someone else. It only confirms a downswing that is already in progress.

---

## 4. Position Detection (per swing, background)

`PositionDetector` reads the normalized `PoseTrack`, plus the impact time, and returns a timestamp for
each of P1–P10. It stores **timestamps, not images**; stills are pulled from the clip when shown.

| Position | Description | v1 source (pose + audio) | v2 source (event model) |
| :--- | :--- | :--- | :--- |
| P1 | Address | Last still frame before the hands move | same |
| P2 | Shaft parallel, backswing | Hands pass hip height going back | Event model |
| P3 | Lead arm parallel, backswing | Lead-arm angle ≈ horizontal | Event model |
| P4 | Top | Hands at their highest, direction reverses | same |
| P5 | Lead arm parallel, downswing | Lead-arm angle ≈ horizontal | Event model |
| P6 | Shaft parallel, downswing | Hands pass hip height coming down | Event model + interpolation |
| P7 | Impact | Audio transient (exact) | same |
| P8 | Shaft parallel, follow-through | Hands pass hip height going through | Event model |
| P9 | Trail arm parallel | Trail-arm angle ≈ horizontal | interpolation |
| P10 | Finish | Motion settles | same |

From down-the-line, the arm-angle rules are rough because the lead arm is partly hidden. v2 adds a Core ML port of
SwingNet (from the GolfDB research dataset, which includes down-the-line video; non-commercial licence, fine for
personal use). It runs on ~64 small frames per swing. Both versions sit behind a `PositionDetecting` protocol,
so the model can be swapped in without touching the rest of the app.

---

## 5. Later Features: How They Plug In

### 5.1 Skeleton overlay
Draws the stored `PoseTrack` over the clip as joints (nodes) and bones (edges), synced to playback time.
No new analysis is needed because the data already exists for every saved swing. Because tracks are normalized,
any two of your own swings can also be drawn on top of each other.

### 5.2 Pro comparison
- A pro reference is stored as a `PoseTrack` plus P1–P10 timestamps, not as video. You create references
  yourself from clips you have the right to use, by running them through the same clip pose pass.
- **Time alignment:** the two swings are matched position by position (P1↔P1 … P10↔P10), and time is stretched
  between those anchors. That way a slower tempo still lines up.
- **Space alignment:** both tracks are already in golfer-relative coordinates (same origin, scale and handedness),
  so the skeletons overlay directly.
- This is only valid when both swings were filmed from a similar angle, which is the job of the camera assistant.

### 5.3 Camera assistant
Runs on the **live** pose pass (already running) plus the phone's motion sensors, before the session starts:

| Check | Signal |
| :--- | :--- |
| Phone is level | Motion sensor roll and pitch |
| Camera height ≈ hand height | Motion sensor pitch + where the hands sit vertically in the frame |
| True down-the-line | At address, the shoulders and the hips should each nearly overlap horizontally |
| Distance | Golfer fills ~60–70% of the frame height, with room above for the top of the swing |
| Centred | Golfer in the middle third horizontally |

The result is saved as a `CameraSetup` with each swing, so pro comparison can warn when two setups differ too much.

---

## 6. Domain Model

The `Session` is the root of Clip's data: a named trip to the range that owns everything recorded in it.
Each model is its own type in its own file, and ownership runs one way, from parent to child.

```mermaid
classDiagram
    direction LR
    class Profile {
        <<planned>>
        id
        name
        handedness
    }
    class Session {
        id
        name
        startedAt
        endedAt
        settings: CaptureSettings
        swings: [Swing]
    }
    class Swing {
        id
        clipFileName
        recordedAt
        club: Club?
        impactTime
        positions: [SwingPosition: time]
        poseFileName
    }
    class PoseFrame {
        time
        joints: [BodyJoint: PoseJoint]
    }
    Profile "1" --> "*" Session : owns (planned)
    Session "1" *-- "*" Swing
    Swing "1" --> "1" PoseTrack : saved beside clip
    PoseTrack "1" *-- "*" PoseFrame
    Swing --> Club
    Swing --> SwingPosition
```

| Folder | Models |
| :--- | :--- |
| `Models/Session/` | `Session`, `Swing`, `Club`, `SwingPosition` |
| `Models/Capture/` | `CaptureSettings`, `FrameRate`, `CaptureState`, `ExposureReading`, `CapturedClip` |
| `Models/Pose/` | `PoseFrame`, `PoseJoint`, `BodyJoint` |
| `Models/Detection/` | `ImpactEvent`, `DetectedSwing`, `GolferStatus` |

**On disk:** `Documents/Sessions/<session id>/` holds `session.json` plus, for each swing, its clip
(`swing-<id>.mov`) and its pose track (`swing-<id>-pose.json`). Swings stay in the app, not the Photos library.

**Adding a Profile later:** profiles get their own folder and own their sessions by ID. `Session` doesn't
change, and existing sessions move under a default profile.

---

## 7. UI Direction

Inspired by a soft, card-based recorder layout:

- **Home:** a warm coral-gradient header ("Ready to record your session"), and below it a pale blue-grey
  background with large rounded white cards, one per session (date, swing count, duration).
- **Recording:** a floating pill docked at the bottom. A coral body shows the live session timer, a swing counter
  and an audio level meter; a dark square button on the right pauses or stops.
- **Swing detail:** the clip on top, with a horizontal P1–P10 strip of stills beneath it; tapping a position
  jumps the clip there.
- The palette lives in `Color+Extensions` as named tokens (coral, ink, mist, card).

---

## 8. Code Layout

```text
Clip/
├── App/          ClipApp, ContentView
├── Models/       Session/, Capture/, Pose/, Detection/ (one type per file, see section 6)
├── Services/
│   ├── Capture/  CaptureService, RollingRecorder, ExposureController
│   ├── Pose/     PoseProvider (protocol), VisionPoseProvider, PoseNormalizer
│   ├── Detection/ ImpactListener, SwingDetector
│   ├── Analysis/ PositionDetecting (protocol), HeuristicPositionDetector
│   └── Storage/  SessionLibrary
├── Views/        HomeView, RecordView, SwingDetailView, SettingsView
└── Components/   SessionCard, RecordPill, PositionStrip, Color+Extensions
```

---

## 9. Build Order (thin slices)

1. ✅ **Capture:** frame-rate toggle, shutter priority, rolling buffer, and a manual "keep last 5 s" button.
2. ✅ **Home + gallery shell:** session cards, the record pill, and saved clips playing back.
3. ◐ **Pose pipeline:** (estimator, per-swing analysis and saved pose tracks done; skeleton overlay pending) `VisionPoseProvider` + `PoseNormalizer`, run on saved clips, with a debug skeleton
   drawn over them. This is also the first version of the skeleton overlay.
4. ✅ **Live detection:** `ImpactListener` + `SwingDetector`, so swings save automatically.
5. ✅ **Positions v1:** `HeuristicPositionDetector` and the P1–P10 strip.
6. **Later:** event model (positions v2), camera assistant, pro comparison.
