import Foundation
import UIKit
import Display

/// Bubbles: the "+" menu's icons, round badges in the look of the iOS apps they stand for, as Messages has them.
/// All are drawn here on a 100-point canvas and scaled to the size asked for.
/// The cases stand in the menu's default order; the raw values are saved with the user's own order.
enum BubblesAttachMenuIcon: String, CaseIterable {
    case camera
    case photos
    case stickers
    case drawing
    case imagePlayground
    case genmoji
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
            case .drawing:
                BubblesAttachMenuIcon.drawDrawing(context)
            case .imagePlayground:
                BubblesAttachMenuIcon.drawImagePlayground(context)
            case .genmoji:
                BubblesAttachMenuIcon.drawGenmoji(context)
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
            if case .stickers = self {
                // Not a badge: the sticker has its own outline.
                return
            }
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

    /// The Messages sticker: a round one, violet to blue, its top right corner peeled over.
    private static func drawStickers(_ context: CGContext) {
        let top = CGPoint(x: 35.0, y: 3.4)
        let right = CGPoint(x: 96.6, y: 65.0)
        let center = CGPoint(x: 50.0, y: 50.0)
        let radius: CGFloat = 48.96
        func addFold(to path: UIBezierPath) {
            path.addCurve(to: right, controlPoint1: CGPoint(x: 38.0, y: 33.0), controlPoint2: CGPoint(x: 63.0, y: 62.0))
        }
        func gradient(_ path: UIBezierPath, _ colors: [UInt32], _ start: CGPoint, _ end: CGPoint) {
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map { UIColor(rgb: $0).cgColor } as CFArray, locations: nil) else {
                return
            }
            context.saveGState()
            context.addPath(path.cgPath)
            context.clip()
            context.drawLinearGradient(gradient, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            context.restoreGState()
        }
        let sheet = UIBezierPath()
        sheet.move(to: top)
        addFold(to: sheet)
        sheet.addArc(withCenter: center, radius: radius, startAngle: atan2(right.y - center.y, right.x - center.x), endAngle: atan2(top.y - center.y, top.x - center.x), clockwise: true)
        sheet.close()
        gradient(sheet, [0xc79df0, 0xa79cf0, 0x68a4f0, 0x6fb4f4], CGPoint(x: 30.0, y: 8.0), CGPoint(x: 58.0, y: 98.0))
        let peel = UIBezierPath()
        peel.move(to: top)
        addFold(to: peel)
        peel.close()
        gradient(peel, [0xf1dcfb, 0xcfa6f2, 0xe9dcfb], top, right)
        context.setStrokeColor(UIColor(white: 1.0, alpha: 0.75).cgColor)
        context.setLineWidth(1.8)
        context.setLineJoin(.round)
        context.addPath(sheet.cgPath)
        context.addPath(peel.cgPath)
        context.strokePath()
    }

    /// Draws `content` at once, with a soft shadow under it; the shadow's sizes are the canvas's.
    private static func shadowed(_ context: CGContext, offset: CGFloat, blur: CGFloat, color: UIColor, _ content: () -> Void) {
        // Shadows ignore the context's scale.
        let scale = abs(context.userSpaceToDeviceSpaceTransform.a)
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0.0, height: offset * scale), blur: blur * scale, color: color.cgColor)
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        content()
        context.endTransparencyLayer()
        context.restoreGState()
    }

    /// Messages' Drawing: a black brush line on white, thinner towards its end.
    private static func drawDrawing(_ context: CGContext) {
        self.fill(context, self.canvas, 0xffffff, 0xf1f1f3)
        let points: [(CGFloat, CGFloat)] = [
            (17.0, 55.5),
            (27.0, 46.0), (42.0, 31.0), (51.0, 24.5),
            (58.0, 19.5), (66.0, 23.0), (61.0, 32.0),
            (55.0, 43.0), (45.0, 54.0), (39.0, 65.0),
            (36.0, 72.0), (41.0, 75.0), (48.0, 70.0),
            (55.0, 64.0), (62.0, 55.0), (69.0, 52.0),
            (75.0, 49.5), (78.0, 54.0), (74.0, 60.0),
            (70.0, 66.0), (67.0, 70.0), (68.0, 74.0),
            (69.0, 78.0), (74.0, 76.0), (78.0, 71.5)
        ]
        let brush = UIBezierPath()
        let segments = (points.count - 1) / 3
        let steps = 60
        for segment in 0 ..< segments {
            let p = points[(segment * 3) ... (segment * 3 + 3)].map { $0 }
            for step in 0 ... steps {
                let t = CGFloat(step) / CGFloat(steps)
                let u = 1.0 - t
                let (a, b, c, d) = (u * u * u, 3.0 * u * u * t, 3.0 * u * t * t, t * t * t)
                let progress = (CGFloat(segment) + t) / CGFloat(segments)
                brush.append(self.circle(a * p[0].0 + b * p[1].0 + c * p[2].0 + d * p[3].0, a * p[0].1 + b * p[1].1 + c * p[2].1 + d * p[3].1, 4.5 - 2.6 * progress))
            }
        }
        self.shadowed(context, offset: 2.0, blur: 4.0, color: UIColor(white: 0.0, alpha: 0.25)) {
            self.fillPath(context, brush, 0x000000, 0x3a3a3c)
        }
    }

    /// Image Playground: a night landscape in a soap bubble, a small bubble at its side, on black.
    private static func drawImagePlayground(_ context: CGContext) {
        self.fill(context, self.canvas, 0x2b2b2b, 0x0a0a0a)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        func rim(_ path: UIBezierPath, width: CGFloat, alpha: CGFloat) {
            guard let gradient = CGGradient(colorsSpace: colorSpace, colors: ([0xf0a070, 0xd8c8e8, 0x5a78ff, 0xe8f2ff] as [UInt32]).map { UIColor(rgb: $0, alpha: alpha).cgColor } as CFArray, locations: [0.0, 0.4, 0.75, 1.0]) else {
                return
            }
            context.saveGState()
            context.addPath(path.cgPath)
            context.setLineWidth(width)
            context.replacePathWithStrokedPath()
            context.clip()
            context.drawLinearGradient(gradient, start: CGPoint(x: path.bounds.midX - 6.0, y: path.bounds.minY), end: CGPoint(x: path.bounds.midX + 6.0, y: path.bounds.maxY), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            context.restoreGState()
        }
        let bubble = UIBezierPath(ovalIn: CGRect(x: 18.0, y: 17.5, width: 67.0, height: 60.5))
        context.saveGState()
        context.addPath(bubble.cgPath)
        context.clip()
        self.fill(context, bubble.bounds, 0x37334a, 0x3c3c5c)
        self.shadowed(context, offset: 0.0, blur: 6.0, color: UIColor(white: 1.0, alpha: 0.8)) {
            context.setFillColor(UIColor.white.cgColor)
            context.addPath(self.circle(46.0, 36.0, 5.4).cgPath)
            context.fillPath()
        }
        let right = UIBezierPath()
        right.move(to: CGPoint(x: 42.0, y: 80.0))
        right.addCurve(to: CGPoint(x: 66.0, y: 41.0), controlPoint1: CGPoint(x: 52.0, y: 56.0), controlPoint2: CGPoint(x: 60.0, y: 41.0))
        right.addCurve(to: CGPoint(x: 88.0, y: 56.0), controlPoint1: CGPoint(x: 72.0, y: 41.0), controlPoint2: CGPoint(x: 78.0, y: 54.0))
        right.addLine(to: CGPoint(x: 88.0, y: 80.0))
        right.close()
        self.fillPath(context, right, 0xa9a5ae, 0x5b5b86)
        let left = UIBezierPath()
        left.move(to: CGPoint(x: 14.0, y: 66.0))
        left.addCurve(to: CGPoint(x: 38.0, y: 48.5), controlPoint1: CGPoint(x: 26.0, y: 58.0), controlPoint2: CGPoint(x: 32.0, y: 48.5))
        left.addCurve(to: CGPoint(x: 64.0, y: 80.0), controlPoint1: CGPoint(x: 45.0, y: 48.5), controlPoint2: CGPoint(x: 52.0, y: 66.0))
        left.addLine(to: CGPoint(x: 14.0, y: 80.0))
        left.close()
        self.fillPath(context, left, 0x9c98a4, 0x66668c)
        // The blue light in the bubble's lower right.
        if let glow = CGGradient(colorsSpace: colorSpace, colors: [UIColor(rgb: 0x3d5cff, alpha: 0.0).cgColor, UIColor(rgb: 0x3d5cff, alpha: 0.0).cgColor, UIColor(rgb: 0x4a68ff, alpha: 0.95).cgColor] as CFArray, locations: [0.0, 0.6, 1.0]) {
            context.drawRadialGradient(glow, startCenter: CGPoint(x: 44.0, y: 38.0), startRadius: 0.0, endCenter: CGPoint(x: 44.0, y: 38.0), endRadius: 42.0, options: [.drawsAfterEndLocation])
        }
        rim(bubble, width: 9.0, alpha: 0.3)
        rim(bubble, width: 3.6, alpha: 1.0)
        context.restoreGState()

        let small = self.circle(28.4, 71.0, 11.0)
        context.setFillColor(UIColor(rgb: 0x5a5fc0, alpha: 0.45).cgColor)
        context.addPath(small.cgPath)
        context.fillPath()
        rim(small, width: 1.8, alpha: 0.9)
    }

    /// Genmoji: a laughing face with a plus, navy going to warm and teal below, a rainbow glow under it.
    private static func drawGenmoji(_ context: CGContext) {
        self.fill(context, self.canvas, 0xffffff, 0xf4f4f6)
        let center = CGPoint(x: 50.0, y: 50.7)
        for (x, color) in [(38.0, 0xff9a62), (50.0, 0x8fd8c8), (62.0, 0x7fa8ff)] as [(CGFloat, UInt32)] {
            guard let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor(rgb: color, alpha: 0.5).cgColor, UIColor(rgb: color, alpha: 0.0).cgColor] as CFArray, locations: [0.0, 1.0]) else {
                continue
            }
            context.drawRadialGradient(glow, startCenter: CGPoint(x: x, y: 65.0), startRadius: 0.0, endCenter: CGPoint(x: x, y: 65.0), endRadius: 20.0, options: [])
        }
        // The face stays white over the glow.
        context.setFillColor(UIColor(rgb: 0xfdfdfe).cgColor)
        context.addPath(self.circle(center.x, center.y, 23.5).cgPath)
        context.fillPath()

        let shape = CGMutablePath()
        func add(_ path: UIBezierPath, stroke width: CGFloat) {
            shape.addPath(path.cgPath.copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 1.0))
        }
        // Open at the top right, where the plus stands.
        shape.addPath(UIBezierPath(arcCenter: center, radius: 24.0, startAngle: -.pi * 0.07, endAngle: -.pi * 0.39, clockwise: true).cgPath.copy(strokingWithWidth: 4.6, lineCap: .butt, lineJoin: .round, miterLimit: 1.0))
        let plus = UIBezierPath()
        plus.move(to: CGPoint(x: 63.8, y: 30.7))
        plus.addLine(to: CGPoint(x: 80.2, y: 30.7))
        add(plus, stroke: 4.2)
        let plusVertical = UIBezierPath()
        plusVertical.move(to: CGPoint(x: 72.0, y: 22.5))
        plusVertical.addLine(to: CGPoint(x: 72.0, y: 38.9))
        add(plusVertical, stroke: 4.2)
        shape.addPath(self.circle(42.3, 45.0, 3.3).cgPath)
        shape.addPath(self.circle(57.7, 45.0, 3.3).cgPath)
        let mouth = UIBezierPath()
        mouth.move(to: CGPoint(x: 35.0, y: 54.5))
        mouth.addQuadCurve(to: CGPoint(x: 65.0, y: 54.5), controlPoint: CGPoint(x: 50.0, y: 57.5))
        mouth.addCurve(to: CGPoint(x: 50.0, y: 69.0), controlPoint1: CGPoint(x: 64.0, y: 63.0), controlPoint2: CGPoint(x: 58.0, y: 69.0))
        mouth.addCurve(to: CGPoint(x: 35.0, y: 54.5), controlPoint1: CGPoint(x: 42.0, y: 69.0), controlPoint2: CGPoint(x: 36.0, y: 63.0))
        mouth.close()
        add(mouth, stroke: 2.6)
        // Under the teeth.
        let inside = UIBezierPath()
        inside.move(to: CGPoint(x: 37.5, y: 61.5))
        inside.addQuadCurve(to: CGPoint(x: 62.5, y: 61.5), controlPoint: CGPoint(x: 50.0, y: 64.0))
        inside.addQuadCurve(to: CGPoint(x: 50.0, y: 69.0), controlPoint: CGPoint(x: 58.0, y: 69.0))
        inside.addQuadCurve(to: CGPoint(x: 37.5, y: 61.5), controlPoint: CGPoint(x: 42.0, y: 69.0))
        inside.close()
        shape.addPath(inside.cgPath)

        guard let ink = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: ([0x14223f, 0x1b2a47, 0x7d8583, 0x93a09a] as [UInt32]).map { UIColor(rgb: $0).cgColor } as CFArray, locations: [0.0, 0.45, 0.85, 1.0]) else {
            return
        }
        context.saveGState()
        context.addPath(shape)
        context.clip()
        context.drawLinearGradient(ink, start: CGPoint(x: 50.0, y: 24.0), end: CGPoint(x: 50.0, y: 77.0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        context.restoreGState()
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
