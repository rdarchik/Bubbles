import Foundation
import UIKit
import Display
import TelegramCore

public enum MessageBubbleImageNeighbors {
    case none
    case top(side: Bool)
    case bottom
    case both
    case side
    case extracted
}

public func messageSingleBubbleLikeImage(fillColor: UIColor, strokeColor: UIColor) -> UIImage {
    let diameter: CGFloat = 36.0
    return generateImage(CGSize(width: 36.0, height: diameter), contextGenerator: { size, context in
        context.clear(CGRect(origin: CGPoint(), size: size))
        
        let lineWidth: CGFloat = 0.5
        
        context.setFillColor(strokeColor.cgColor)
        context.fillEllipse(in: CGRect(origin: CGPoint(), size: size))
        context.setFillColor(fillColor.cgColor)
        context.fillEllipse(in: CGRect(origin: CGPoint(x: lineWidth, y: lineWidth), size: CGSize(width: size.width - lineWidth * 2.0, height: size.height - lineWidth * 2.0)))
    })!.stretchableImage(withLeftCapWidth: Int(diameter / 2.0), topCapHeight: Int(diameter / 2.0))
}

private let minRadiusForFullTailCorner: CGFloat = 14.0

/// Bubbles: a bubble with the Messages tail at its bottom right, in the image's coordinates: the body is a `diameter`
/// square, the tail comes out of its right edge 11 pt above the bottom, sweeps down to a tip 4 pt past it and curls
/// back into the bottom edge 16 pt in.
private func bubblesMessagesTailPath(diameter d: CGFloat, topLeftRadius: CGFloat, topRightRadius: CGFloat, bottomLeftRadius: CGFloat) -> CGPath {
    let path = CGMutablePath()
    path.move(to: CGPoint(x: 0.0, y: topLeftRadius))
    path.addArc(tangent1End: CGPoint(x: 0.0, y: 0.0), tangent2End: CGPoint(x: topLeftRadius, y: 0.0), radius: topLeftRadius)
    path.addLine(to: CGPoint(x: d - topRightRadius, y: 0.0))
    path.addArc(tangent1End: CGPoint(x: d, y: 0.0), tangent2End: CGPoint(x: d, y: topRightRadius), radius: topRightRadius)
    path.addLine(to: CGPoint(x: d, y: d - 11.0))
    path.addCurve(to: CGPoint(x: d + 4.0, y: d), control1: CGPoint(x: d, y: d - 1.0), control2: CGPoint(x: d + 4.0, y: d))
    path.addCurve(to: CGPoint(x: d - 7.0, y: d - 4.0), control1: CGPoint(x: d, y: d + 0.5), control2: CGPoint(x: d - 4.0, y: d - 1.0))
    path.addCurve(to: CGPoint(x: d - 16.0, y: d), control1: CGPoint(x: d - 12.0, y: d), control2: CGPoint(x: d - 16.0, y: d))
    path.addLine(to: CGPoint(x: bottomLeftRadius, y: d))
    path.addArc(tangent1End: CGPoint(x: 0.0, y: d), tangent2End: CGPoint(x: 0.0, y: d - bottomLeftRadius), radius: bottomLeftRadius)
    path.closeSubpath()
    return path
}

/// Bubbles: how far the tail of the chat's bubbles hangs below the bubble, as in Messages. The bubble images of the chat
/// (`PrincipalThemeEssentialGraphics`) keep this much room under the body, with a tail or without one, and the nodes that
/// draw them (`ChatMessageBackground`) are that much taller than the bubble.
public let bubblesTailDrop: CGFloat = 7.0

/// The body of an image with that room is this wide: the left corner, a column to stretch and the tail's foot side by side.
/// A narrower bubble would squeeze them.
public let bubblesTailedBodyMinWidth: CGFloat = 42.0

/// Bubbles: a bubble with the tail of Messages (iOS 26 and later), traced from its screenshot at 3x: the bottom right corner
/// runs 52 degrees round, turns into a neck inside the bubble's right edge, and the tail comes out of the bottom edge, 6.8 pt
/// down to a round tip that leans back out. Top left origin, the body is `size`.
func bubblesHangingTailPath(size: CGSize, topLeftRadius: CGFloat, topRightRadius: CGFloat, bottomLeftRadius: CGFloat, bottomRightRadius r: CGFloat) -> CGPath {
    let w = size.width
    let h = size.height
    let angle: CGFloat = 52.0 * .pi / 180.0
    // The offsets below are from the bottom right corner of a bubble with 20 pt corners; the tail keeps its place at the
    // end of the arc, wherever a smaller corner ends it.
    let shift = (20.0 - r) * (1.0 - cos(angle))
    func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        return CGPoint(x: w + shift + x, y: h + y)
    }
    let path = CGMutablePath()
    path.move(to: CGPoint(x: 0.0, y: topLeftRadius))
    path.addArc(tangent1End: CGPoint(x: 0.0, y: 0.0), tangent2End: CGPoint(x: topLeftRadius, y: 0.0), radius: topLeftRadius)
    path.addLine(to: CGPoint(x: w - topRightRadius, y: 0.0))
    path.addArc(tangent1End: CGPoint(x: w, y: 0.0), tangent2End: CGPoint(x: w, y: topRightRadius), radius: topRightRadius)
    path.addLine(to: CGPoint(x: w, y: h - r))
    path.addArc(center: CGPoint(x: w - r, y: h - r), radius: r, startAngle: 0.0, endAngle: angle, clockwise: false)
    let arcEnd = path.currentPoint
    path.addCurve(to: point(-10.65, 0.0), control1: CGPoint(x: arcEnd.x - 1.7, y: arcEnd.y + 1.33), control2: point(-10.65, -2.2))
    path.addCurve(to: point(-8.55, 4.9), control1: point(-10.65, 2.2), control2: point(-9.6, 3.5))
    path.addCurve(to: point(-10.0, 6.75), control1: point(-7.8, 5.9), control2: point(-8.4, 7.1))
    path.addCurve(to: point(-18.7, 1.8), control1: point(-12.5, 6.05), control2: point(-16.0, 3.5))
    path.addCurve(to: point(-22.0, 0.0), control1: point(-20.4, 0.65), control2: point(-20.8, 0.0))
    path.addLine(to: CGPoint(x: bottomLeftRadius, y: h))
    path.addArc(tangent1End: CGPoint(x: 0.0, y: h), tangent2End: CGPoint(x: 0.0, y: h - bottomLeftRadius), radius: bottomLeftRadius)
    path.closeSubpath()
    return path
}

func mediaBubbleCornerImage(incoming: Bool, radius: CGFloat, inset: CGFloat) -> UIImage {
    let imageSize = CGSize(width: radius + 7.0, height: 8.0)
    let fixedMainDiameter: CGFloat = 33.0
    
    let formContext = DrawingContext(size: imageSize)!
    formContext.withFlippedContext { context in
        context.clear(CGRect(origin: CGPoint(), size: imageSize))
        context.translateBy(x: imageSize.width / 2.0, y: imageSize.height / 2.0)
        context.scaleBy(x: incoming ? -1.0 : 1.0, y: -1.0)
        context.translateBy(x: -imageSize.width / 2.0, y: -imageSize.height / 2.0)
        
        context.setFillColor(UIColor.black.cgColor)
        
        let bottomEllipse = CGRect(origin: CGPoint(x: 24.0, y: 16.0), size: CGSize(width: 27.0, height: 17.0)).insetBy(dx: inset, dy: inset).offsetBy(dx: inset, dy: inset)
        let topEllipse = CGRect(origin: CGPoint(x: 33.0, y: 14.0), size: CGSize(width: 23.0, height: 21.0)).insetBy(dx: -inset, dy: -inset).offsetBy(dx: inset, dy: inset)
        
        context.translateBy(x: -fixedMainDiameter + imageSize.width - 6.0, y: -fixedMainDiameter + imageSize.height)
        
        let topLeftRadius: CGFloat = 2.0
        let topRightRadius: CGFloat = 2.0
        let bottomLeftRadius: CGFloat = 2.0
        let bottomRightRadius: CGFloat = radius
        
        context.move(to: CGPoint(x: 0.0, y: topLeftRadius))
        context.addArc(tangent1End: CGPoint(x: 0.0, y: 0.0), tangent2End: CGPoint(x: topLeftRadius, y: 0.0), radius: topLeftRadius)
        context.addLine(to: CGPoint(x: fixedMainDiameter - topRightRadius, y: 0.0))
        context.addArc(tangent1End: CGPoint(x: fixedMainDiameter, y: 0.0), tangent2End: CGPoint(x: fixedMainDiameter, y: topRightRadius), radius: topRightRadius)
        context.addLine(to: CGPoint(x: fixedMainDiameter, y: fixedMainDiameter - bottomRightRadius))
        context.addArc(tangent1End: CGPoint(x: fixedMainDiameter, y: fixedMainDiameter), tangent2End: CGPoint(x: fixedMainDiameter - bottomRightRadius, y: fixedMainDiameter), radius: bottomRightRadius)
        context.addLine(to: CGPoint(x: bottomLeftRadius, y: fixedMainDiameter))
        context.addArc(tangent1End: CGPoint(x: 0.0, y: fixedMainDiameter), tangent2End: CGPoint(x: 0.0, y: fixedMainDiameter - bottomLeftRadius), radius: bottomLeftRadius)
        context.addLine(to: CGPoint(x: 0.0, y: topLeftRadius))
        context.fillPath()
        
        if radius >= minRadiusForFullTailCorner {
            context.move(to: CGPoint(x: bottomEllipse.minX, y: bottomEllipse.midY))
            context.addQuadCurve(to: CGPoint(x: bottomEllipse.midX, y: bottomEllipse.maxY), control: CGPoint(x: bottomEllipse.minX, y: bottomEllipse.maxY))
            context.addQuadCurve(to: CGPoint(x: bottomEllipse.maxX, y: bottomEllipse.midY), control: CGPoint(x: bottomEllipse.maxX, y: bottomEllipse.maxY))
            context.fillPath()
        } else {
            context.fill(CGRect(origin: CGPoint(x: bottomEllipse.minX - 5.0, y: bottomEllipse.midY), size: CGSize(width: bottomEllipse.width + 5.0, height: bottomEllipse.height / 2.0)))
        }
        context.fill(CGRect(origin: CGPoint(x: fixedMainDiameter / 2.0, y: floor(fixedMainDiameter / 2.0)), size: CGSize(width: fixedMainDiameter / 2.0, height: ceil(bottomEllipse.midY) - floor(fixedMainDiameter / 2.0))))
        context.setFillColor(UIColor.clear.cgColor)
        context.setBlendMode(.copy)
        context.fillEllipse(in: topEllipse)
    }
    
    return formContext.generateImage()!
}

public func messageBubbleImage(maxCornerRadius: CGFloat, minCornerRadius: CGFloat, incoming: Bool, fillColor: UIColor, strokeColor: UIColor, neighbors: MessageBubbleImageNeighbors, theme: PresentationThemeChat, wallpaper: TelegramWallpaper, knockout knockoutValue: Bool, mask: Bool = false, extendedEdges: Bool = false, onlyOutline: Bool = false, onlyShadow: Bool = false, alwaysFillColor: Bool = false, tail: Bool = true, hangingTail: Bool = false) -> UIImage {
    let bubbleColors = incoming ? theme.message.incoming : theme.message.outgoing
    return messageBubbleImage(maxCornerRadius: maxCornerRadius, minCornerRadius: minCornerRadius, incoming: incoming, fillColor: fillColor, strokeColor: strokeColor, neighbors: neighbors, shadow: bubbleColors.bubble.withWallpaper.shadow, wallpaper: wallpaper, knockout: knockoutValue, mask: mask, extendedEdges: extendedEdges, onlyOutline: onlyOutline, onlyShadow: onlyShadow, alwaysFillColor: alwaysFillColor, tail: tail, hangingTail: hangingTail)
}

public func messageBubbleArguments(maxCornerRadius: CGFloat, minCornerRadius: CGFloat, incoming: Bool, neighbors: MessageBubbleImageNeighbors) -> (topLeftRadius: CGFloat, topRightRadius: CGFloat, bottomLeftRadius: CGFloat, bottomRightRadius: CGFloat, drawTail: Bool) {
    var topLeftRadius: CGFloat
    var topRightRadius: CGFloat
    var bottomLeftRadius: CGFloat
    var bottomRightRadius: CGFloat
    var drawTail: Bool
    
    switch neighbors {
    case .none:
        topLeftRadius = maxCornerRadius
        topRightRadius = maxCornerRadius
        bottomLeftRadius = maxCornerRadius
        bottomRightRadius = maxCornerRadius
        drawTail = true
    case .both:
        topLeftRadius = maxCornerRadius
        topRightRadius = minCornerRadius
        bottomLeftRadius = maxCornerRadius
        bottomRightRadius = minCornerRadius
        drawTail = false
    case .bottom:
        topLeftRadius = maxCornerRadius
        topRightRadius = minCornerRadius
        bottomLeftRadius = maxCornerRadius
        bottomRightRadius = maxCornerRadius
        drawTail = true
    case .side:
        topLeftRadius = maxCornerRadius
        topRightRadius = maxCornerRadius
        bottomLeftRadius = minCornerRadius
        bottomRightRadius = minCornerRadius
        drawTail = false
    case let .top(side):
        topLeftRadius = maxCornerRadius
        topRightRadius = maxCornerRadius
        bottomLeftRadius = side ? minCornerRadius : maxCornerRadius
        bottomRightRadius = minCornerRadius
        drawTail = false
    case .extracted:
        topLeftRadius = maxCornerRadius
        topRightRadius = maxCornerRadius
        bottomLeftRadius = maxCornerRadius
        bottomRightRadius = maxCornerRadius
        drawTail = false
    }
    
    if incoming {
        var tmp = topRightRadius
        topRightRadius = topLeftRadius
        topLeftRadius = tmp
        
        tmp = bottomRightRadius
        bottomRightRadius = bottomLeftRadius
        bottomLeftRadius = tmp
    }
    
    return (topLeftRadius, topRightRadius, bottomLeftRadius, bottomRightRadius, drawTail)
}

public func messageBubbleImage(maxCornerRadius: CGFloat, minCornerRadius: CGFloat, incoming: Bool, fillColor: UIColor, strokeColor: UIColor, neighbors: MessageBubbleImageNeighbors, shadow: PresentationThemeBubbleShadow?, wallpaper: TelegramWallpaper, knockout knockoutValue: Bool, mask: Bool = false, extendedEdges: Bool = false, onlyOutline: Bool = false, onlyShadow: Bool = false, alwaysFillColor: Bool = false, tail: Bool = true, hangingTail: Bool = false) -> UIImage {
    // Bubbles: two corners have to fit into the image, or their arcs cross and meet the straight edges with a kink.
    // The image grows up to the height of a one-line bubble (`ChatMessageItemBubbleLayoutConstants.minimumSize`), which
    // then ends in a half circle; a larger radius is drawn as that half circle. Only the radius of the taller bubbles
    // (`PresentationChatBubbleCorners.bubblesCorners(height:)`) gets a larger image, which those are never smaller than.
    let tallRadius = PresentationChatBubbleCorners.bubblesTallRadius
    let maximumDiameter: CGFloat = maxCornerRadius == tallRadius && minCornerRadius == tallRadius ? tallRadius * 2.0 : 35.0
    let fixedMainDiameter = min(maximumDiameter, max(33.0, maxCornerRadius * 2.0, minCornerRadius * 2.0))
    let maxCornerRadius = min(maxCornerRadius, fixedMainDiameter / 2.0)
    let minCornerRadius = min(minCornerRadius, fixedMainDiameter / 2.0)
    
    let topLeftRadius: CGFloat
    let topRightRadius: CGFloat
    let bottomLeftRadius: CGFloat
    let bottomRightRadius: CGFloat
    var drawTail: Bool
    
    switch neighbors {
    case .none:
        topLeftRadius = maxCornerRadius
        topRightRadius = maxCornerRadius
        bottomLeftRadius = maxCornerRadius
        bottomRightRadius = maxCornerRadius
        drawTail = true
    case .both:
        topLeftRadius = maxCornerRadius
        topRightRadius = minCornerRadius
        bottomLeftRadius = maxCornerRadius
        bottomRightRadius = minCornerRadius
        drawTail = false
    case .bottom:
        topLeftRadius = maxCornerRadius
        topRightRadius = minCornerRadius
        bottomLeftRadius = maxCornerRadius
        bottomRightRadius = maxCornerRadius
        drawTail = true
    case .side:
        topLeftRadius = maxCornerRadius
        topRightRadius = maxCornerRadius
        bottomLeftRadius = minCornerRadius
        bottomRightRadius = minCornerRadius
        drawTail = false
    case let .top(side):
        topLeftRadius = maxCornerRadius
        topRightRadius = maxCornerRadius
        bottomLeftRadius = side ? minCornerRadius : maxCornerRadius
        bottomRightRadius = minCornerRadius
        drawTail = false
    case .extracted:
        topLeftRadius = maxCornerRadius
        topRightRadius = maxCornerRadius
        bottomLeftRadius = maxCornerRadius
        bottomRightRadius = maxCornerRadius
        drawTail = false
    }
    // `tail: false` (bubble mode off) keeps the neighbor corner shapes and the tail's reserved column, and draws no tail.
    if !tail {
        drawTail = false
    }
    
    // Bubbles: with `hangingTail` the image keeps `bubblesTailDrop` under the body for the tail of Messages, whether this
    // one has a tail or not, so that all of a bubble's images are laid out alike.
    let hasTailRoom: Bool
    switch neighbors {
    case .none, .bottom:
        hasTailRoom = true
    default:
        hasTailRoom = false
    }
    let bodySize = CGSize(width: hangingTail ? bubblesTailedBodyMinWidth : fixedMainDiameter, height: fixedMainDiameter)
    let tailDrop: CGFloat = hangingTail ? bubblesTailDrop : 0.0
    let innerSize = CGSize(width: bodySize.width + 6.0, height: bodySize.height + tailDrop)
    let strokeInset: CGFloat = 1.0
    let sourceRawSize = CGSize(width: innerSize.width + strokeInset * 2.0, height: innerSize.height + strokeInset * 2.0)
    let additionalInset: CGFloat = onlyShadow ? 10.0 : 1.0
    let imageSize = CGSize(width: sourceRawSize.width + additionalInset * 2.0, height: sourceRawSize.height + additionalInset * 2.0)
    // The column between the left corner and the tail's foot, or the body's middle.
    let stretchColumn: CGFloat = hangingTail ? 20.0 : round(fixedMainDiameter / 2.0)
    let outgoingStretchPoint: (x: Int, y: Int) = (Int(additionalInset + strokeInset + stretchColumn) - 1, Int(additionalInset + strokeInset + round(fixedMainDiameter / 2.0)))
    let incomingStretchPoint: (x: Int, y: Int) = (hangingTail ? Int(imageSize.width) - 1 - outgoingStretchPoint.x : Int(sourceRawSize.width) - outgoingStretchPoint.x + Int(additionalInset), outgoingStretchPoint.y)
    
    let knockout = knockoutValue && !mask
    
    let rawSize = imageSize
    // What a knocked-out image covers with the wallpaper's colour: not the empty room of a bubble without a tail, where the
    // next bubble of the run already stands.
    let coveredSize = CGSize(width: rawSize.width, height: hasTailRoom ? rawSize.height : rawSize.height - tailDrop)
    
    let tailPath: CGPath
    if hangingTail {
        tailPath = bubblesHangingTailPath(size: bodySize, topLeftRadius: topLeftRadius, topRightRadius: topRightRadius, bottomLeftRadius: bottomLeftRadius, bottomRightRadius: bottomRightRadius)
    } else {
        tailPath = bubblesMessagesTailPath(diameter: fixedMainDiameter, topLeftRadius: topLeftRadius, topRightRadius: topRightRadius, bottomLeftRadius: bottomLeftRadius)
    }
    
    let formContext = DrawingContext(size: imageSize)!
    formContext.withFlippedContext { context in
        context.clear(CGRect(origin: CGPoint(), size: rawSize))
        context.translateBy(x: additionalInset + strokeInset, y: additionalInset + strokeInset)
        
        context.setFillColor(UIColor.black.cgColor)
        
        if drawTail {
            // Bubbles: the Messages tail, one outline with the bubble.
            context.addPath(tailPath)
            context.fillPath()
        } else {
            context.move(to: CGPoint(x: 0.0, y: topLeftRadius))
            context.addArc(tangent1End: CGPoint(x: 0.0, y: 0.0), tangent2End: CGPoint(x: topLeftRadius, y: 0.0), radius: topLeftRadius)
            context.addLine(to: CGPoint(x: bodySize.width - topRightRadius, y: 0.0))
            context.addArc(tangent1End: CGPoint(x: bodySize.width, y: 0.0), tangent2End: CGPoint(x: bodySize.width, y: topRightRadius), radius: topRightRadius)
            context.addLine(to: CGPoint(x: bodySize.width, y: fixedMainDiameter - bottomRightRadius))
            context.addArc(tangent1End: CGPoint(x: bodySize.width, y: fixedMainDiameter), tangent2End: CGPoint(x: bodySize.width - bottomRightRadius, y: fixedMainDiameter), radius: bottomRightRadius)
            context.addLine(to: CGPoint(x: bottomLeftRadius, y: fixedMainDiameter))
            context.addArc(tangent1End: CGPoint(x: 0.0, y: fixedMainDiameter), tangent2End: CGPoint(x: 0.0, y: fixedMainDiameter - bottomLeftRadius), radius: bottomLeftRadius)
            context.addLine(to: CGPoint(x: 0.0, y: topLeftRadius))
            context.fillPath()
        }
    }
    let formImage = formContext.generateImage()!
    
    let outlineContext = DrawingContext(size: imageSize)!
    outlineContext.withFlippedContext { context in
        context.clear(CGRect(origin: CGPoint(), size: rawSize))
        context.translateBy(x: additionalInset + strokeInset, y: additionalInset + strokeInset)
        
        context.setStrokeColor(UIColor.black.cgColor)
        let borderWidth: CGFloat
        let borderOffset: CGFloat
        
        let innerExtension: CGFloat
        if knockout && !mask {
            innerExtension = 0.25
        } else {
            innerExtension = 0.25
        }
        
        if abs(UIScreenPixel - 0.5) < CGFloat.ulpOfOne {
            borderWidth = UIScreenPixel + innerExtension
            borderOffset = -innerExtension / 2.0 + UIScreenPixel / 2.0
        } else {
            borderWidth = UIScreenPixel + innerExtension
            borderOffset = -innerExtension / 2.0// + UIScreenPixel * 2.0 / 2.0
        }
        context.setLineWidth(borderWidth)
        
        if drawTail {
            context.addPath(tailPath)
            context.strokePath()
        } else {
            context.move(to: CGPoint(x: -borderOffset, y: topLeftRadius + borderOffset))
            context.addArc(tangent1End: CGPoint(x: -borderOffset, y: -borderOffset), tangent2End: CGPoint(x: topLeftRadius + borderOffset, y: -borderOffset), radius: topLeftRadius + borderOffset * 2.0)
            context.addLine(to: CGPoint(x: bodySize.width - topRightRadius - borderOffset, y: -borderOffset))
            context.addArc(tangent1End: CGPoint(x: bodySize.width + borderOffset, y: -borderOffset), tangent2End: CGPoint(x: bodySize.width + borderOffset, y: topRightRadius + borderOffset), radius: topRightRadius + borderOffset * 2.0)
            context.addLine(to: CGPoint(x: bodySize.width + borderOffset, y: fixedMainDiameter - bottomRightRadius - borderOffset))
            context.addArc(tangent1End: CGPoint(x: bodySize.width + borderOffset, y: fixedMainDiameter + borderOffset), tangent2End: CGPoint(x: bodySize.width - bottomRightRadius - borderOffset, y: fixedMainDiameter + borderOffset), radius: bottomRightRadius + borderOffset * 2.0)
            context.addLine(to: CGPoint(x: bottomLeftRadius + borderOffset, y: fixedMainDiameter + borderOffset))
            context.addArc(tangent1End: CGPoint(x: -borderOffset, y: fixedMainDiameter + borderOffset), tangent2End: CGPoint(x: -borderOffset, y: fixedMainDiameter - bottomLeftRadius - borderOffset), radius: bottomLeftRadius + borderOffset * 2.0)
            context.closePath()
            context.strokePath()
        }
    }
    let outlineImage = generateImage(outlineContext.size, contextGenerator: { size, context in
        context.setBlendMode(.copy)
        let image = outlineContext.generateImage()!
        context.draw(image.cgImage!, in: CGRect(origin: CGPoint(), size: size))
    })!
    
    let drawingContext = DrawingContext(size: imageSize)!
    drawingContext.withFlippedContext { context in
        if onlyShadow {
            context.clear(CGRect(origin: CGPoint(), size: rawSize))
            
            if let shadow = shadow {
                context.translateBy(x: rawSize.width / 2.0, y: rawSize.height / 2.0)
                context.scaleBy(x: incoming ? -1.0 : 1.0, y: -1.0)
                context.translateBy(x: -rawSize.width / 2.0, y: -rawSize.height / 2.0)
                
                context.setShadow(offset: CGSize(width: 0.0, height: -shadow.verticalOffset), blur: shadow.radius, color: shadow.color.cgColor)
                context.draw(formImage.cgImage!, in: CGRect(origin: CGPoint(), size: rawSize))
                
                context.setBlendMode(.copy)
                context.setFillColor(UIColor.clear.cgColor)
                context.clip(to: CGRect(origin: CGPoint(), size: rawSize), mask: formImage.cgImage!)
                context.fill(CGRect(origin: CGPoint(), size: rawSize))
            }
        } else {
            var drawWithClearColor = false
            
            if knockout {
                drawWithClearColor = !mask
                if case let .color(color) = wallpaper {
                    context.setFillColor(UIColor(rgb: UInt32(color)).cgColor)
                    context.clear(CGRect(origin: CGPoint(), size: rawSize))
                    // The context's y goes up here: the room is at the bottom of the image.
                    context.fill(CGRect(origin: CGPoint(x: 0.0, y: rawSize.height - coveredSize.height), size: coveredSize))
                } else {
                    context.clear(CGRect(origin: CGPoint(), size: rawSize))
                }
            } else {
                context.clear(CGRect(origin: CGPoint(), size: rawSize))
            }
            
            if drawWithClearColor {
                context.setBlendMode(.copy)
                context.setFillColor(UIColor.clear.cgColor)
            } else {
                context.setBlendMode(.normal)
                context.setFillColor(fillColor.cgColor)
            }
            
            context.saveGState()
            
            context.translateBy(x: rawSize.width / 2.0, y: rawSize.height / 2.0)
            context.scaleBy(x: incoming ? -1.0 : 1.0, y: -1.0)
            context.translateBy(x: -rawSize.width / 2.0, y: -rawSize.height / 2.0)
            
            if !onlyOutline {
                context.clip(to: CGRect(origin: CGPoint(), size: rawSize), mask: formImage.cgImage!)
                context.fill(CGRect(origin: CGPoint(), size: rawSize))
                
                if alwaysFillColor && drawWithClearColor {
                    context.setBlendMode(.normal)
                    context.setFillColor(fillColor.cgColor)
                    context.fill(CGRect(origin: CGPoint(), size: rawSize))
                }
            } else {
                context.setFillColor(strokeColor.cgColor)
                context.clip(to: CGRect(origin: CGPoint(), size: rawSize), mask: outlineImage.cgImage!)
                context.fill(CGRect(origin: CGPoint(), size: rawSize))
            }
            
            context.restoreGState()
        }
    }
    
    return drawingContext.generateImage()!.stretchableImage(withLeftCapWidth: incoming ? incomingStretchPoint.x : outgoingStretchPoint.x, topCapHeight: incoming ? incomingStretchPoint.y : outgoingStretchPoint.y)
}

public enum MessageBubbleActionButtonPosition {
    case middle
    case bottomLeft
    case bottomRight
    case bottomSingle
}

public func messageBubbleActionButtonImage(color: UIColor, strokeColor: UIColor, position: MessageBubbleActionButtonPosition, bubbleCorners: PresentationChatBubbleCorners) -> UIImage {
    let largeRadius: CGFloat = bubbleCorners.mainRadius
    let smallRadius: CGFloat = (bubbleCorners.mergeBubbleCorners && largeRadius >= 10.0) ? bubbleCorners.auxiliaryRadius : bubbleCorners.mainRadius
    let size: CGSize
    if case .middle = position {
        size = CGSize(width: smallRadius + smallRadius, height: smallRadius + smallRadius)
    } else {
        size = CGSize(width: largeRadius + largeRadius, height: largeRadius + largeRadius)
    }
    return generateImage(size, contextGenerator: { size, context in
        context.clear(CGRect(origin: CGPoint(), size: size))
        context.translateBy(x: size.width / 2.0, y: size.height / 2.0)
        if case .bottomRight = position {
            context.scaleBy(x: -1.0, y: -1.0)
        } else {
            context.scaleBy(x: 1.0, y: -1.0)
        }
        context.translateBy(x: -size.width / 2.0, y: -size.height / 2.0)
        context.setBlendMode(.copy)
        var effectiveStrokeColor: UIColor?
        var strokeAlpha: CGFloat = 0.0
        strokeColor.getRed(nil, green: nil, blue: nil, alpha: &strokeAlpha)
        if !strokeAlpha.isZero {
            effectiveStrokeColor = strokeColor
        }
        context.setFillColor(color.cgColor)
        let lineWidth: CGFloat = 1.0
        let halfLineWidth = lineWidth / 2.0
        if let effectiveStrokeColor = effectiveStrokeColor {
            context.setStrokeColor(effectiveStrokeColor.cgColor)
            context.setLineWidth(lineWidth)
        }
        switch position {
            case .middle:
                context.fillEllipse(in: CGRect(origin: CGPoint(), size: size))
                if effectiveStrokeColor != nil {
                    context.setBlendMode(.normal)
                    context.strokeEllipse(in: CGRect(origin: CGPoint(x: halfLineWidth, y: halfLineWidth), size: CGSize(width: size.width - lineWidth, height: size.height - lineWidth)))
                    context.setBlendMode(.copy)
                }
            case .bottomLeft, .bottomRight:
                context.fillEllipse(in: CGRect(origin: CGPoint(), size: size))
                context.fillEllipse(in: CGRect(origin: CGPoint(), size: CGSize(width: smallRadius + smallRadius, height: smallRadius + smallRadius)))
                context.fillEllipse(in: CGRect(origin: CGPoint(x: size.width - smallRadius - smallRadius, y: 0.0), size: CGSize(width: smallRadius + smallRadius, height: smallRadius + smallRadius)))
                context.fill(CGRect(origin: CGPoint(x: smallRadius, y: 0.0), size: CGSize(width: size.width - smallRadius - smallRadius, height: smallRadius + smallRadius)))
                context.fillEllipse(in: CGRect(origin: CGPoint(), size: size))
                context.fillEllipse(in: CGRect(origin: CGPoint(), size: CGSize(width: smallRadius + smallRadius, height: smallRadius + smallRadius)))
                context.fillEllipse(in: CGRect(origin: CGPoint(x: size.width - smallRadius - smallRadius, y: 0.0), size: CGSize(width: smallRadius + smallRadius, height: smallRadius + smallRadius)))
                context.fill(CGRect(origin: CGPoint(x: smallRadius, y: 0.0), size: CGSize(width: size.width - smallRadius - smallRadius, height: smallRadius + smallRadius)))
                context.fill(CGRect(origin: CGPoint(x: 0.0, y: smallRadius), size: CGSize(width: size.width, height: size.height - largeRadius - smallRadius)))
                context.fillEllipse(in: CGRect(origin: CGPoint(x: size.width - smallRadius - smallRadius, y: size.height - smallRadius - smallRadius), size: CGSize(width: smallRadius + smallRadius, height: smallRadius + smallRadius)))
                context.fill(CGRect(origin: CGPoint(x: largeRadius, y: size.height - largeRadius - largeRadius), size: CGSize(width: size.width - smallRadius - largeRadius, height: largeRadius + largeRadius)))
                context.fill(CGRect(origin: CGPoint(x: size.width - smallRadius, y: size.height - largeRadius), size: CGSize(width: smallRadius, height: largeRadius - smallRadius)))
                if effectiveStrokeColor != nil {
                    context.setBlendMode(.normal)
                    context.beginPath()
                    context.move(to: CGPoint(x: halfLineWidth, y: smallRadius + halfLineWidth))
                    context.addArc(tangent1End: CGPoint(x: halfLineWidth, y: halfLineWidth), tangent2End: CGPoint(x: halfLineWidth + smallRadius, y: halfLineWidth), radius: smallRadius)
                    context.addLine(to: CGPoint(x: size.width - smallRadius, y: halfLineWidth))
                    context.addArc(tangent1End: CGPoint(x: size.width - halfLineWidth, y: halfLineWidth), tangent2End: CGPoint(x: size.width - halfLineWidth, y: halfLineWidth + smallRadius), radius: smallRadius)
                    context.addLine(to: CGPoint(x: size.width - halfLineWidth, y: size.height - halfLineWidth - smallRadius))
                    context.addArc(tangent1End: CGPoint(x: size.width - halfLineWidth, y: size.height - halfLineWidth), tangent2End: CGPoint(x: size.width - halfLineWidth - smallRadius, y: size.height - halfLineWidth), radius: smallRadius)
                    context.addLine(to: CGPoint(x: halfLineWidth + largeRadius, y: size.height - halfLineWidth))
                    context.addArc(tangent1End: CGPoint(x: halfLineWidth, y: size.height - halfLineWidth), tangent2End: CGPoint(x: halfLineWidth, y: size.height - halfLineWidth - largeRadius), radius: largeRadius)
                    
                    context.closePath()
                    context.strokePath()
                    context.setBlendMode(.copy)
                }
            case .bottomSingle:
                context.fillEllipse(in: CGRect(origin: CGPoint(), size: size))
                context.fillEllipse(in: CGRect(origin: CGPoint(), size: CGSize(width: smallRadius + smallRadius, height: smallRadius + smallRadius)))
                context.fillEllipse(in: CGRect(origin: CGPoint(x: size.width - smallRadius - smallRadius, y: 0.0), size: CGSize(width: smallRadius + smallRadius, height: smallRadius + smallRadius)))
                context.fill(CGRect(origin: CGPoint(x: smallRadius, y: 0.0), size: CGSize(width: size.width - smallRadius - smallRadius, height: smallRadius + smallRadius)))
                context.fill(CGRect(origin: CGPoint(x: 0.0, y: smallRadius), size: CGSize(width: size.width, height: size.height - largeRadius - smallRadius)))
            
                if effectiveStrokeColor != nil {
                    context.setBlendMode(.normal)
                    context.beginPath()
                    context.move(to: CGPoint(x: halfLineWidth, y: smallRadius + halfLineWidth))
                    context.addArc(tangent1End: CGPoint(x: halfLineWidth, y: halfLineWidth), tangent2End: CGPoint(x: halfLineWidth + smallRadius, y: halfLineWidth), radius: smallRadius)
                    context.addLine(to: CGPoint(x: size.width - smallRadius, y: halfLineWidth))
                    context.addArc(tangent1End: CGPoint(x: size.width - halfLineWidth, y: halfLineWidth), tangent2End: CGPoint(x: size.width - halfLineWidth, y: halfLineWidth + smallRadius), radius: smallRadius)
                    context.addLine(to: CGPoint(x: size.width - halfLineWidth, y: size.height - halfLineWidth - largeRadius))
                    context.addArc(tangent1End: CGPoint(x: size.width - halfLineWidth, y: size.height - halfLineWidth), tangent2End: CGPoint(x: size.width - halfLineWidth - largeRadius, y: size.height - halfLineWidth), radius: largeRadius)
                    context.addLine(to: CGPoint(x: halfLineWidth + largeRadius, y: size.height - halfLineWidth))
                    context.addArc(tangent1End: CGPoint(x: halfLineWidth, y: size.height - halfLineWidth), tangent2End: CGPoint(x: halfLineWidth, y: size.height - halfLineWidth - largeRadius), radius: largeRadius)
                    
                    context.closePath()
                    context.strokePath()
                    context.setBlendMode(.copy)
                }
        }
    })!.stretchableImage(withLeftCapWidth: Int(size.width / 2.0), topCapHeight: Int(size.height / 2.0))
}
