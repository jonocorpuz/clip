# Clip: Architecture

Clip runs on an iPhone on a tripod at a driving-range bay, filming down-the-line. It records continuously,
detects each swing, keeps only that swing's clip, and finds stills for P1–P10. Each swing appears in
the gallery a few seconds after the shot.

---

## 1. Design Constraints

| Constraint | Consequence |
| :--- | :--- |
| Lightweight | Only cheap work runs on every frame. Heavy analysis runs once per swing, on ~2 s of frames. |
| Driving range | The impact sound alone can't trigger a save, because neighbours' shots sound the same. The golfer in frame must confirm it. |
| Down-the-line view | The lead arm is hidden behind the body, so body pose alone can't find every P position. A learned event model handles it. |
| Swings only | No full-session file. A rolling buffer on disk; swing windows are kept and everything else is deleted. |
| Review between shots | Detection runs live; P-position analysis runs in the background, one swing at a time. |

---

## 2. Pipeline

```mermaid
flowchart LR
    Cam["CaptureService\n1080p 240fps + audio"] --> Ring["RollingRecorder\n~2 s segment files on disk"]
    Cam -->|"every ~16th frame, downscaled"| Pose["PoseTracker\nVision body pose ~15 fps"]
    Cam -->|audio| Onset["ImpactListener\ntransient detector"]
    Pose --> Detector["SwingDetector\nstate machine"]
    Onset --> Detector
    Detector -->|"swing window (t0...t1, impact time)"| Ring
    Ring -->|"clip.mov"| Analyzer["SwingAnalyzer\n(background, per swing)"]
    Analyzer --> Store["SessionStore\nswings + P1–P10 stills"]
    Store --> UI["Gallery UI"]
```

### 2.1 Capture: `CaptureService`
- `AVCaptureSession` with the back wide camera at 1080p, 240 fps, HEVC, plus the microphone.
- Exposure is biased towards a short shutter (≤ 1/1000 s outdoors) so the club isn't a blur. Focus and exposure lock once the golfer is set up.
- Video and audio share the session clock, so the impact time from audio lines up with video frames to well under 1 ms.

### 2.2 Rolling buffer: `RollingRecorder`
- `AVAssetWriter` writes short segments (~2 s) to a temp folder and keeps only the last ~10 s.
- When a swing is confirmed, it keeps the segments that cover `[impact − 3 s, impact + 2 s]`, exports them as one clip, and deletes the rest.
- Memory use stays flat. Disk use is ~5 MB per kept swing plus the small buffer.

### 2.3 Live swing detection: `SwingDetector`
Two cheap signals, both required:

1. **Impact candidate** (`ImpactListener`): a sharp broadband transient in the mic signal. This is cheap and very precise in time.
2. **Golfer confirmation** (`PoseTracker`): `VNDetectHumanBodyPoseRequest` on downscaled frames at ~15 fps.
   In the ~2 s before the impact candidate, the golfer's wrists must show a swing: still at address → rise above the
   shoulders → fall fast back through the address zone.

A transient with no matching motion is a neighbour's shot and gets ignored. Motion with no transient is a practice
swing; an optional setting can still keep those, using the lowest-hands moment as a guess at impact.

### 2.4 P-position analysis: `SwingAnalyzer`
This runs once per kept clip, in the background.

| Position | Description | Source |
| :--- | :--- | :--- |
| P1 | Address | Pose: last still frame before the hands move |
| P2 | Shaft parallel, backswing | Event model ("toe-up") |
| P3 | Lead arm parallel, backswing | Event model ("mid-backswing") |
| P4 | Top | Event model + pose (hands at their highest, direction reverses) |
| P5 | Lead arm parallel, downswing | Event model ("mid-downswing") |
| P6 | Shaft parallel, downswing | Interpolated P5 → P7 (refine later) |
| P7 | Impact | Audio transient (exact) |
| P8 | Shaft parallel, follow-through | Event model ("mid-follow-through") |
| P9 | Trail arm parallel, follow-through | Interpolated P8 → P10 (refine later) |
| P10 | Finish | Pose: motion settles |

**Event model.** A Core ML port of SwingNet from the GolfDB research dataset (MobileNetV2 + bidirectional LSTM,
8 swing events). It was trained on both face-on and down-the-line video, and it runs on ~64 small frames per
swing, which is trivial for the Neural Engine. GolfDB's licence is non-commercial, which is fine for a personal app.

**Fallback.** Until the model is ported, P1, P4, P7 and P10 come from pose and audio alone, and the
others are interpolated by time. That gives a working gallery from day one.

---

## 3. Code Layout

```text
Clip/
├── App/          ClipApp, ContentView
├── Models/       Swing, SwingPosition (P1–P10 enum), Session
├── Services/     CaptureService, RollingRecorder, ImpactListener, PoseTracker,
│                 SwingDetector, SwingAnalyzer, ClipLibrary (persistence)
├── Views/        RecordView, GalleryView, SwingDetailView
└── Components/   PositionStrip, Color+Extensions
```

---

## 4. Build Order (thin slices)

1. **Capture + rolling buffer.** Record at 240 fps into segments; a manual "keep last 5 s" button saves a clip.
2. **Impact listener.** Hitting a ball saves a clip automatically (no confirmation yet; test somewhere quiet).
3. **Pose confirmation.** Add `PoseTracker`, so a neighbour's shot no longer saves a clip.
4. **Gallery.** List of swings, clip playback, and the P1/P4/P7/P10 stills from the fallback.
5. **Event model.** Convert SwingNet to Core ML; fill in P2, P3, P5, P8; refine P6 and P9.

---

## 5. Open Questions

- Right- or left-handed, or should handedness be auto-detected from pose?
- Is 240 fps worth it under range lighting, or is 120 fps (brighter image, half the storage) enough?
- Should the gallery persist across sessions (Photos library or app storage)?
