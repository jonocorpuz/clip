#!/bin/zsh
# Builds Swing Lab: the Mac command-line harness that runs Clip's detection code on recorded videos.
# Uses Swift 5 mode like the app target, and compiles the app's own model and detection sources alongside the harness, so results match the app.
set -euo pipefail
cd "$(dirname "$0")/../.."

APP=Clip
xcrun swiftc -swift-version 5 -O \
    -o Tools/SwingLab/output/swing-lab \
    $APP/Models/Pose/*.swift \
    $APP/Models/Detection/*.swift \
    $APP/Services/Capture/SampleBufferConsumer.swift \
    $APP/Services/Pose/PoseEstimator.swift \
    $APP/Services/Detection/ImpactListener.swift \
    $APP/Services/Detection/SwingDetector.swift \
    $APP/Services/Analysis/PositionDetector.swift \
    $APP/Services/Analysis/SwingAnalyzer.swift \
    $APP/Models/Session/SwingPosition.swift \
    Tools/SwingLab/*.swift

echo "Built Tools/SwingLab/output/swing-lab"
