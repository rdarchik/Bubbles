import Foundation
import UIKit
import Display

/// Bubbles: the "+" menu's icons, round badges in the look of the iOS apps they stand for, as Messages has them.
/// All are drawn here on a 100-point canvas and scaled to the size asked for.
enum BubblesAttachMenuIcon {
    case camera
    case photos
    case stickers
    case files
    case location
    case contact
    case poll
    case more

    func image(size: CGFloat) -> UIImage {
        return UIGraphicsImageRenderer(size: CGSize(width: size, height: size), format: .preferred()).image { rendererContext in
            let context = rendererContext.cgContext
            context.scaleBy(x: size / 100.0, y: size / 100.0)
            context.saveGState()
            context.addEllipse(in: CGRect(x: 0.0, y: 0.0, width: 100.0, height: 100.0))
            context.clip()
            switch self {
            case .camera:
                BubblesAttachMenuIcon.drawCamera(context)
            case .photos:
                BubblesAttachMenuIcon.drawPhotos(context)
            case .stickers:
                BubblesAttachMenuIcon.drawStickers(context)
            case .files:
                BubblesAttachMenuIcon.drawFiles(context)
            case .location:
                BubblesAttachMenuIcon.drawLocation(context)
            case .contact:
                BubblesAttachMenuIcon.drawContact(context)
            case .poll:
                BubblesAttachMenuIcon.drawPoll(context)
            case .more:
                BubblesAttachMenuIcon.drawMore(context)
            }
            context.restoreGState()
            // The thin rim iOS 26 icons have: light, with a hint of shade that keeps a white badge visible on white.
            context.setStrokeColor(UIColor(white: 0.0, alpha: 0.08).cgColor)
            context.setLineWidth(1.6)
            context.strokeEllipse(in: CGRect(x: 0.8, y: 0.8, width: 98.4, height: 98.4))
            context.setStrokeColor(UIColor(white: 1.0, alpha: 0.22).cgColor)
            context.setLineWidth(1.6)
            context.strokeEllipse(in: CGRect(x: 0.8, y: 0.8, width: 98.4, height: 98.4))
        }
    }

    private static func fill(_ context: CGContext, _ rect: CGRect, _ top: UInt32, _ bottom: UInt32) {
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(rgb: top).cgColor, UIColor(rgb: bottom).cgColor] as CFArray, locations: [0.0, 1.0]) else {
            return
        }
        context.drawLinearGradient(gradient, start: CGPoint(x: rect.midX, y: rect.minY), end: CGPoint(x: rect.midX, y: rect.maxY), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    private static func fillPath(_ context: CGContext, _ path: UIBezierPath, _ top: UInt32, _ bottom: UInt32) {
        context.saveGState()
        context.addPath(path.cgPath)
        context.clip()
        self.fill(context, path.bounds, top, bottom)
        context.restoreGState()
    }

    private static func circle(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> UIBezierPath {
        return UIBezierPath(ovalIn: CGRect(x: x - radius, y: y - radius, width: radius * 2.0, height: radius * 2.0))
    }

    private static let canvas = CGRect(x: 0.0, y: 0.0, width: 100.0, height: 100.0)

    /// The lens: a silver ring, a dark bezel and blue-black glass with a reflection above and one below, each going from
    /// blue to a warm pink around the lens.
    private static func drawCamera(_ context: CGContext) {
        self.fill(context, self.canvas, 0xdcdcdc, 0xbababa)
        self.fillPath(context, self.circle(50.0, 50.0, 37.5), 0x686868, 0x7c7c7c)
        self.fillPath(context, self.circle(50.0, 50.0, 34.5), 0x08080c, 0x0c0c12)
        self.fillPath(context, self.circle(50.0, 50.0, 33.0), 0x1c1c33, 0x24244a)
        self.fillPath(context, self.circle(50.0, 50.0, 30.5), 0x17182b, 0x1e1f3d)

        let glass: (CGFloat, CGFloat, CGFloat) = (17.0, 18.0, 32.0)
        let warm: (CGFloat, CGFloat, CGFloat) = (122.0, 88.0, 98.0)
        let violet: (CGFloat, CGFloat, CGFloat) = (178.0, 178.0, 240.0)
        let light: (CGFloat, CGFloat, CGFloat) = (205.0, 230.0, 255.0)
        let blue: (CGFloat, CGFloat, CGFloat) = (24.0, 96.0, 190.0)
        // From one side of the reflection to the other.
        let colors = [glass, warm, violet, light, light, (118.0, 176.0, 250.0), blue, glass]

        /// A slice of a ring, coloured around the lens and fading towards its middle.
        func reflection(angle: CGFloat, spread: CGFloat, inner: CGFloat, solid: CGFloat, outer: CGFloat) {
            context.saveGState()
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            let steps = 90
            for step in 0 ..< steps {
                let position = CGFloat(step) / CGFloat(steps - 1) * CGFloat(colors.count - 1)
                let index = min(colors.count - 2, Int(position))
                let part = position - CGFloat(index)
                func mix(_ from: CGFloat, _ to: CGFloat) -> CGFloat {
                    return (from + (to - from) * part) / 255.0
                }
                let from = colors[index]
                let to = colors[index + 1]
                context.setFillColor(UIColor(red: mix(from.0, to.0), green: mix(from.1, to.1), blue: mix(from.2, to.2), alpha: 1.0).cgColor)
                let start = angle - spread + spread * 2.0 * CGFloat(step) / CGFloat(steps)
                context.move(to: CGPoint(x: 50.0, y: 50.0))
                // Each slice runs under the next one, so that no seams show.
                context.addArc(center: CGPoint(x: 50.0, y: 50.0), radius: outer, startAngle: start, endAngle: start + spread * 2.0 / CGFloat(steps) * (step == steps - 1 ? 1.0 : 2.0), clockwise: false)
                context.closePath()
                context.fillPath()
            }
            context.setBlendMode(.destinationIn)
            if let mask = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(white: 0.0, alpha: 0.0).cgColor, UIColor(white: 0.0, alpha: 1.0).cgColor, UIColor(white: 0.0, alpha: 1.0).cgColor, UIColor(white: 0.0, alpha: 0.0).cgColor] as CFArray, locations: [inner / outer, solid / outer, 1.0 - 1.2 / outer, 1.0]) {
                context.drawRadialGradient(mask, startCenter: CGPoint(x: 50.0, y: 50.0), startRadius: 0.0, endCenter: CGPoint(x: 50.0, y: 50.0), endRadius: outer, options: [.drawsAfterEndLocation])
            }
            context.endTransparencyLayer()
            context.restoreGState()
        }
        self.fillPath(context, self.circle(50.0, 50.0, 23.0), 0x131424, 0x131424)
        reflection(angle: -.pi / 2.0, spread: 0.92, inner: 2.0, solid: 11.0, outer: 23.0)
        reflection(angle: .pi / 2.0, spread: 0.98, inner: 6.5, solid: 17.0, outer: 21.0)
        reflection(angle: .pi / 2.0, spread: 0.98, inner: 21.5, solid: 23.0, outer: 26.0)
        // The brightest spot of the upper one.
        if let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(rgb: 0xe6fbff).cgColor, UIColor(rgb: 0xe6fbff).withAlphaComponent(0.0).cgColor] as CFArray, locations: [0.0, 1.0]) {
            context.drawRadialGradient(glow, startCenter: CGPoint(x: 50.0, y: 38.0), startRadius: 0.0, endCenter: CGPoint(x: 50.0, y: 38.0), endRadius: 7.5, options: [])
        }
    }

    /// The Photos flower: eight overlapping petals on white.
    private static func drawPhotos(_ context: CGContext) {
        self.fill(context, self.canvas, 0xffffff, 0xf4f4f6)
        let colors: [UInt32] = [0xff9500, 0xffcc00, 0xa4d233, 0x34c759, 0x32ade6, 0x5a6fe0, 0xaf6bd8, 0xff4f6d]
        context.saveGState()
        context.setBlendMode(.multiply)
        for (index, color) in colors.enumerated() {
            context.saveGState()
            context.translateBy(x: 50.0, y: 50.0)
            context.rotate(by: CGFloat(index) * .pi / 4.0 - .pi / 2.0)
            context.setFillColor(UIColor(rgb: color, alpha: 0.86).cgColor)
            context.addPath(UIBezierPath(roundedRect: CGRect(x: 5.0, y: -10.5, width: 33.0, height: 21.0), cornerRadius: 10.5).cgPath)
            context.fillPath()
            context.restoreGState()
        }
        context.restoreGState()
    }

    /// A white sticker with a smile, its corner peeling off.
    private static func drawStickers(_ context: CGContext) {
        self.fill(context, self.canvas, 0xb58cff, 0x6d4dff)
        let sticker = UIBezierPath()
        sticker.move(to: CGPoint(x: 77.0, y: 54.0))
        sticker.addArc(withCenter: CGPoint(x: 50.0, y: 50.0), radius: 27.5, startAngle: 0.145, endAngle: .pi * 0.5 - 0.145, clockwise: false)
        sticker.addCurve(to: CGPoint(x: 77.0, y: 54.0), controlPoint1: CGPoint(x: 58.0, y: 62.0), controlPoint2: CGPoint(x: 62.0, y: 58.0))
        sticker.close()
        self.fillPath(context, sticker, 0xffffff, 0xf0eaff)
        let peel = UIBezierPath()
        peel.move(to: CGPoint(x: 77.0, y: 54.0))
        peel.addCurve(to: CGPoint(x: 54.0, y: 77.0), controlPoint1: CGPoint(x: 62.0, y: 58.0), controlPoint2: CGPoint(x: 58.0, y: 62.0))
        peel.addQuadCurve(to: CGPoint(x: 77.0, y: 54.0), controlPoint: CGPoint(x: 69.0, y: 69.0))
        peel.close()
        self.fillPath(context, peel, 0xe4d8ff, 0xc3aeff)
        context.setFillColor(UIColor(rgb: 0x6a48f0).cgColor)
        context.fillEllipse(in: CGRect(x: 37.0, y: 38.0, width: 7.0, height: 9.0))
        context.fillEllipse(in: CGRect(x: 55.0, y: 38.0, width: 7.0, height: 9.0))
        context.setStrokeColor(UIColor(rgb: 0x6a48f0).cgColor)
        context.setLineWidth(4.5)
        context.setLineCap(.round)
        context.addPath(UIBezierPath(arcCenter: CGPoint(x: 48.0, y: 50.0), radius: 12.0, startAngle: .pi * 0.2, endAngle: .pi * 0.8, clockwise: true).cgPath)
        context.strokePath()
    }

    /// The Files folder: blue on white.
    private static func drawFiles(_ context: CGContext) {
        self.fill(context, self.canvas, 0xffffff, 0xf1f2f6)
        let back = UIBezierPath()
        back.move(to: CGPoint(x: 22.0, y: 66.0))
        back.addLine(to: CGPoint(x: 22.0, y: 35.0))
        back.addQuadCurve(to: CGPoint(x: 28.0, y: 29.0), controlPoint: CGPoint(x: 22.0, y: 29.0))
        back.addLine(to: CGPoint(x: 41.0, y: 29.0))
        back.addQuadCurve(to: CGPoint(x: 47.0, y: 31.5), controlPoint: CGPoint(x: 44.5, y: 29.0))
        back.addLine(to: CGPoint(x: 50.0, y: 34.5))
        back.addLine(to: CGPoint(x: 72.0, y: 34.5))
        back.addQuadCurve(to: CGPoint(x: 78.0, y: 40.5), controlPoint: CGPoint(x: 78.0, y: 34.5))
        back.addLine(to: CGPoint(x: 78.0, y: 66.0))
        back.close()
        self.fillPath(context, back, 0x2f9bff, 0x1272e6)
        self.fillPath(context, UIBezierPath(roundedRect: CGRect(x: 22.0, y: 41.0, width: 56.0, height: 32.0), cornerRadius: 6.0), 0x6cc4ff, 0x1f8dff)
    }

    /// Find My: green rings around the blue dot.
    private static func drawLocation(_ context: CGContext) {
        self.fill(context, self.canvas, 0x8bea7c, 0x23b545)
        context.setFillColor(UIColor(white: 1.0, alpha: 0.26).cgColor)
        context.fillEllipse(in: CGRect(x: 14.0, y: 14.0, width: 72.0, height: 72.0))
        context.setFillColor(UIColor(white: 1.0, alpha: 0.42).cgColor)
        context.fillEllipse(in: CGRect(x: 26.0, y: 26.0, width: 48.0, height: 48.0))
        let beam = UIBezierPath()
        beam.move(to: CGPoint(x: 50.0, y: 50.0))
        beam.addArc(withCenter: CGPoint(x: 50.0, y: 50.0), radius: 36.0, startAngle: -.pi * 0.64, endAngle: -.pi * 0.36, clockwise: true)
        beam.close()
        context.setFillColor(UIColor(rgb: 0x0a7bff, alpha: 0.45).cgColor)
        context.addPath(beam.cgPath)
        context.fillPath()
        context.setFillColor(UIColor.white.cgColor)
        context.fillEllipse(in: CGRect(x: 35.0, y: 35.0, width: 30.0, height: 30.0))
        self.fillPath(context, self.circle(50.0, 50.0, 10.5), 0x3f9bff, 0x006bf5)
    }

    /// Contacts: a grey figure on a light page with the coloured index tabs at its edge.
    private static func drawContact(_ context: CGContext) {
        self.fill(context, self.canvas, 0xf7f7f9, 0xd9d9de)
        for (index, color) in ([0xff9f0a, 0x34c759, 0x0a84ff] as [UInt32]).enumerated() {
            context.setFillColor(UIColor(rgb: color).cgColor)
            context.addPath(UIBezierPath(roundedRect: CGRect(x: 86.0, y: 30.0 + CGFloat(index) * 14.5, width: 20.0, height: 11.0), cornerRadius: 3.0).cgPath)
            context.fillPath()
        }
        self.fillPath(context, self.circle(47.0, 39.0, 14.0), 0xa6a6ad, 0x85858c)
        let shoulders = UIBezierPath()
        shoulders.move(to: CGPoint(x: 20.0, y: 74.0))
        shoulders.addCurve(to: CGPoint(x: 47.0, y: 57.0), controlPoint1: CGPoint(x: 23.0, y: 62.0), controlPoint2: CGPoint(x: 35.0, y: 57.0))
        shoulders.addCurve(to: CGPoint(x: 74.0, y: 74.0), controlPoint1: CGPoint(x: 59.0, y: 57.0), controlPoint2: CGPoint(x: 71.0, y: 62.0))
        shoulders.addQuadCurve(to: CGPoint(x: 70.0, y: 79.0), controlPoint: CGPoint(x: 75.0, y: 79.0))
        shoulders.addLine(to: CGPoint(x: 24.0, y: 79.0))
        shoulders.addQuadCurve(to: CGPoint(x: 20.0, y: 74.0), controlPoint: CGPoint(x: 19.0, y: 79.0))
        shoulders.close()
        self.fillPath(context, shoulders, 0x97979e, 0x78787f)
    }

    /// Three results of a poll.
    private static func drawPoll(_ context: CGContext) {
        self.fill(context, self.canvas, 0xffc04a, 0xff8a00)
        for (index, length) in ([50.0, 32.0, 18.0] as [CGFloat]).enumerated() {
            let y = 30.0 + CGFloat(index) * 15.5
            context.setFillColor(UIColor(white: 1.0, alpha: 0.35).cgColor)
            context.addPath(UIBezierPath(roundedRect: CGRect(x: 25.0, y: y, width: 50.0, height: 9.0), cornerRadius: 4.5).cgPath)
            context.fillPath()
            context.setFillColor(UIColor.white.cgColor)
            context.addPath(UIBezierPath(roundedRect: CGRect(x: 25.0, y: y, width: length, height: 9.0), cornerRadius: 4.5).cgPath)
            context.fillPath()
        }
    }

    private static func drawMore(_ context: CGContext) {
        self.fill(context, self.canvas, 0x9a9aa0, 0x636368)
        context.setFillColor(UIColor.white.cgColor)
        for x in [30.0, 50.0, 70.0] as [CGFloat] {
            context.fillEllipse(in: CGRect(x: x - 5.5, y: 44.5, width: 11.0, height: 11.0))
        }
    }
}
