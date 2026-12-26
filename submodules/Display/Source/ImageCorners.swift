import Foundation
import UIKit
import CoreGraphics
import SwiftSignalKit

private enum Corner: Hashable {
    case TopLeft(CGFloat), TopRight(CGFloat), BottomLeft(CGFloat), BottomRight(CGFloat)
    
    var radius: CGFloat {
        switch self {
        case let .TopLeft(radius), let .TopRight(radius), let .BottomLeft(radius), let .BottomRight(radius):
            return radius
        }
    }
    
    /// The square the corner is cut in: whole points, so that a fractional radius (18.5) leaves no uncut strip at the edge.
    var side: CGFloat {
        return ceil(self.radius)
    }
}

private enum Tail: Hashable {
    case BottomLeft(Int)
    case BottomRight(Int)
    
    var radius: Int {
        switch self {
            case let .BottomLeft(radius):
                return radius
            case let .BottomRight(radius):
                return radius
        }
    }
}

private var cachedCorners = Atomic<[Corner: DrawingContext]>(value: [:])

private func cornerContext(_ corner: Corner) -> DrawingContext {
    let cached: DrawingContext? = cachedCorners.with {
        return $0[corner]
    }
    
    if let cached = cached {
        return cached
    } else {
        let side = corner.side
        let context = DrawingContext(size: CGSize(width: side, height: side), clear: true)!
        
        context.withContext { c in
            c.clear(CGRect(origin: CGPoint(), size: CGSize(width: side, height: side)))
            c.setFillColor(UIColor.black.cgColor)
            let origin: CGPoint
            switch corner {
            case .TopLeft:
                origin = CGPoint()
            case .TopRight:
                origin = CGPoint(x: -side, y: 0.0)
            case .BottomLeft:
                origin = CGPoint(x: 0.0, y: -side)
            case .BottomRight:
                origin = CGPoint(x: -side, y: -side)
            }
            c.addPath(CGPath(roundedRect: CGRect(origin: origin, size: CGSize(width: side * 2.0, height: side * 2.0)), cornerWidth: corner.radius, cornerHeight: corner.radius, transform: nil))
            c.fillPath()
        }
        
        let _ = cachedCorners.modify { current in
            var current = current
            current[corner] = context
            return current
        }
        
        return context
    }
}

public func addCorners(_ context: DrawingContext, arguments: TransformImageArguments) {
    let corners = arguments.corners
    let drawingRect = arguments.drawingRect
    if case let .Corner(radius) = corners.topLeft, radius > CGFloat.ulpOfOne {
        let corner = cornerContext(.TopLeft(radius))
        context.blt(corner, at: CGPoint(x: drawingRect.minX, y: drawingRect.minY))
    }
    
    if case let .Corner(radius) = corners.topRight, radius > CGFloat.ulpOfOne {
        let corner = cornerContext(.TopRight(radius))
        context.blt(corner, at: CGPoint(x: drawingRect.maxX - corner.size.width, y: drawingRect.minY))
    }
    
    switch corners.bottomLeft {
        case let .Corner(radius):
            if radius > CGFloat.ulpOfOne {
                let corner = cornerContext(.BottomLeft(radius))
                context.blt(corner, at: CGPoint(x: drawingRect.minX, y: drawingRect.maxY - corner.size.height))
            }
        case let .Tail(radius, image):
            if radius > CGFloat.ulpOfOne {
                let color = context.colorAt(CGPoint(x: drawingRect.minX, y: drawingRect.maxY - 1.0))
                context.withContext { c in
                    c.clear(CGRect(x: drawingRect.minX - 4.0, y: 0.0, width: 4.0, height: drawingRect.maxY - 6.0))
                    c.setFillColor(color.cgColor)
                    c.fill(CGRect(x: 0.0, y: drawingRect.maxY - 7.0, width: 4.0, height: 7.0))
                    c.setBlendMode(.destinationIn)
                    let cornerRect = CGRect(origin: CGPoint(x: drawingRect.minX - 6.0, y: drawingRect.maxY - image.size.height), size: image.size)
                    c.translateBy(x: cornerRect.midX, y: cornerRect.midY)
                    c.scaleBy(x: 1.0, y: -1.0)
                    c.translateBy(x: -cornerRect.midX, y: -cornerRect.midY)
                    c.draw(image.cgImage!, in: cornerRect)
                    c.translateBy(x: cornerRect.midX, y: cornerRect.midY)
                    c.scaleBy(x: 1.0, y: -1.0)
                    c.translateBy(x: -cornerRect.midX, y: -cornerRect.midY)
                }
            }
    }
    
    switch corners.bottomRight {
        case let .Corner(radius):
            if radius > CGFloat.ulpOfOne {
                let corner = cornerContext(.BottomRight(radius))
                context.blt(corner, at: CGPoint(x: drawingRect.maxX - corner.size.width, y: drawingRect.maxY - corner.size.height))
            }
        case let .Tail(radius, image):
            if radius > CGFloat.ulpOfOne {
                let color = context.colorAt(CGPoint(x: drawingRect.maxX - 1.0, y: drawingRect.maxY - 1.0))
                context.withContext { c in
                    c.clear(CGRect(x: drawingRect.maxX, y: 0.0, width: 4.0, height: drawingRect.maxY - image.size.height))
                    c.setFillColor(color.cgColor)
                    c.fill(CGRect(x: drawingRect.maxX, y: drawingRect.maxY - 7.0, width: 5.0, height: 7.0))
                    c.setBlendMode(.destinationIn)
                    let cornerRect = CGRect(origin: CGPoint(x: drawingRect.maxX - image.size.width + 6.0, y: drawingRect.maxY - image.size.height), size: image.size)
                    c.translateBy(x: cornerRect.midX, y: cornerRect.midY)
                    c.scaleBy(x: 1.0, y: -1.0)
                    c.translateBy(x: -cornerRect.midX, y: -cornerRect.midY)
                    c.draw(image.cgImage!, in: cornerRect)
                    c.translateBy(x: cornerRect.midX, y: cornerRect.midY)
                    c.scaleBy(x: 1.0, y: -1.0)
                    c.translateBy(x: -cornerRect.midX, y: -cornerRect.midY)
                }
            }
    }
}

/// A mask that stretches with its layer and keeps the corners as they are. They sit in whole points: with a fractional
/// radius (18.5) an image as high as the radius had no room for the corner, and the video was not cut at all.
public func generateCornersMaskLayer(corners: ImageCorners) -> CALayer? {
    let extendedEdges = corners.extendedEdges
    let left = ceil(max(corners.topLeft.radius, corners.bottomLeft.radius))
    let right = ceil(max(corners.topRight.radius, corners.bottomRight.radius))
    let top = ceil(max(corners.topLeft.radius, corners.topRight.radius))
    let bottom = ceil(max(corners.bottomLeft.radius, corners.bottomRight.radius))
    
    // One point between the corners is what stretches.
    let boundingSize = CGSize(width: left + right + 1.0, height: top + bottom + 1.0)
    let arguments = TransformImageArguments(corners: corners, imageSize: boundingSize, boundingSize: boundingSize, intrinsicInsets: UIEdgeInsets())
    let size = arguments.drawingSize
    guard let context = DrawingContext(size: size, clear: true) else {
        return nil
    }
    context.withContext { c in
        c.setFillColor(UIColor.black.cgColor)
        c.fill(arguments.drawingRect)
    }
    addCorners(context, arguments: arguments)
    guard let image = context.generateImage() else {
        return nil
    }
    
    let mask = CALayer()
    mask.contents = image.cgImage
    mask.contentsScale = image.scale
    mask.contentsCenter = CGRect(x: (extendedEdges.left + left) / size.width, y: top / size.height, width: 1.0 / size.width, height: 1.0 / size.height)
    return mask
}
