//
//  SkeletonRenderer.swift
//  SwingLab
//
//  Created by Jonathan Corpuz on 2026-12-19.
//

import AVFoundation
import CoreGraphics
import CoreText
import ImageIO
import UniformTypeIdentifiers

/// Draws frames from a video with the detected skeleton on top, tiled into one contact sheet
///
/// Used to check by eye that pose tracking actually follows the golfer.
struct SkeletonRenderer {

    fileprivate struct RenderConst {
        static let tileWidth = 240
        static let columns = 6
        static let jointRadius: CGFloat = 3
        static let boneWidth: CGFloat = 2
        static let labelHeight: CGFloat = 18
    }

    /// Bones drawn between joints, as pairs
    private static let bones: [(BodyJoint, BodyJoint)] = [
        (.leftShoulder, .rightShoulder), (.leftHip, .rightHip),
        (.leftShoulder, .leftHip), (.rightShoulder, .rightHip),
        (.leftShoulder, .leftElbow), (.leftElbow, .leftWrist),
        (.rightShoulder, .rightElbow), (.rightElbow, .rightWrist),
        (.leftHip, .leftKnee), (.leftKnee, .leftAnkle),
        (.rightHip, .rightKnee), (.rightKnee, .rightAnkle),
        (.neck, .nose)
    ]

    let asset: AVURLAsset

    /// Renders one tile per requested time and writes the sheet as a PNG
    ///
    /// - Parameters:
    ///   - tiles: Each tile's time, caption, and the pose to draw (if any)
    ///   - columns: Tiles per row
    func renderSheet(_ tiles: [(time: Double, caption: String, pose: PoseFrame?)], to url: URL, columns: Int = RenderConst.columns) async throws {
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero

        var images: [(CGImage, String, PoseFrame?)] = []

        for tile in tiles {
            let (image, _) = try await generator.image(at: CMTime(seconds: tile.time, preferredTimescale: 600))
            images.append((image, tile.caption, tile.pose))
        }

        guard let first = images.first?.0
        else {
            throw LabError.renderFailed
        }

        let tileWidth = RenderConst.tileWidth
        let tileHeight = tileWidth * first.height / first.width
        let rows = (images.count + columns - 1) / columns

        guard let context = CGContext(data: nil,
                                      width: tileWidth * columns,
                                      height: tileHeight * rows,
                                      bitsPerComponent: 8,
                                      bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else {
            throw LabError.renderFailed
        }

        for (index, (image, caption, pose)) in images.enumerated() {
            // CoreGraphics' origin is bottom-left, so rows are laid out from the top down
            let column = index % columns
            let row = rows - 1 - index / columns
            let rect = CGRect(x: column * tileWidth, y: row * tileHeight, width: tileWidth, height: tileHeight)

            context.draw(image, in: rect)

            if let pose {
                drawSkeleton(pose, in: rect, context: context)
            }

            drawCaption(caption, in: rect, context: context)
        }

        guard let sheet = context.makeImage(),
              let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
        else {
            throw LabError.renderFailed
        }

        CGImageDestinationAddImage(destination, sheet, nil)
        CGImageDestinationFinalize(destination)
    }

    // MARK: - Drawing

    private func drawSkeleton(_ pose: PoseFrame, in rect: CGRect, context: CGContext) {
        // PoseFrame's origin is top-left; flip into the tile's bottom-left space
        func point(_ joint: PoseJoint) -> CGPoint {
            return CGPoint(x: rect.minX + joint.x * rect.width, y: rect.maxY - joint.y * rect.height)
        }

        context.setLineWidth(RenderConst.boneWidth)
        context.setStrokeColor(CGColor(red: 0.93, green: 0.48, blue: 0.36, alpha: 1))

        for (from, to) in Self.bones {
            guard let a = pose.joint(from), let b = pose.joint(to) else { continue }
            context.move(to: point(a))
            context.addLine(to: point(b))
            context.strokePath()
        }

        for (name, _) in pose.joints {
            guard let joint = pose.joint(name) else { continue }
            let isWrist = name == .leftWrist || name == .rightWrist
            context.setFillColor(isWrist ? CGColor(red: 1, green: 0.9, blue: 0, alpha: 1) : CGColor(gray: 1, alpha: 1))

            let centre = point(joint)
            let radius = RenderConst.jointRadius * (isWrist ? 1.6 : 1)
            context.fillEllipse(in: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2))
        }
    }

    private func drawCaption(_ caption: String, in rect: CGRect, context: CGContext) {
        let band = CGRect(x: rect.minX, y: rect.maxY - RenderConst.labelHeight, width: rect.width, height: RenderConst.labelHeight)
        context.setFillColor(CGColor(gray: 0, alpha: 0.65))
        context.fill(band)

        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Menlo-Bold" as CFString, 12, nil),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 1, alpha: 1)
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: caption, attributes: attributes))

        context.textPosition = CGPoint(x: band.minX + 4, y: band.minY + 4)
        CTLineDraw(line, context)
    }
}
