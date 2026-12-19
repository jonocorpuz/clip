# Swing Lab

A Mac command-line harness that runs Clip's detection pipeline on a recorded video. It compiles the app's own
`PoseEstimator`, `ImpactListener` and `SwingDetector`, so what it reports is what the app would do live.

```sh
Tools/SwingLab/build.sh
Tools/SwingLab/output/swing-lab path/to/swing.mov
```

It reports:

- **Pose coverage:** in how many frames a golfer was found
- **Impacts heard:** every transient the listener flagged, with its strength
- **Swings confirmed:** what the detector accepted, with address, top and impact times
- **Hand height trace:** hand height in torso lengths above the hips, every 0.1 s around the swing
- **Contact sheet:** `output/<video>-skeleton.png`, frames with the detected skeleton drawn on

`output/` is git-ignored, so videos and renders stay local.
