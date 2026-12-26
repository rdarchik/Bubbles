import Foundation
import CoreGraphics
import CoreVideo
import simd

/// The renderer's side of a mask: its camera and the character's head, in the renderer's units.
struct BubblesMemojiModel {
    /// The renderer's own numbers, for a system that does not tell them.
    static let standard = BubblesMemojiModel(
        cameraTransform: simd_float4x4(simd_quatf(angle: -0.0695, axis: SIMD3<Float>(1.0, 0.0, 0.0)), position: SIMD3<Float>(0.0, 15.0, 59.59)),
        fieldOfView: 39.6,
        headMin: SIMD3<Float>(-16.0, -0.6, -12.5),
        headMax: SIMD3<Float>(16.0, 27.5, 15.0),
        neck: SIMD3<Float>(0.0, 5.0, 0.0)
    )

    var cameraTransform: simd_float4x4
    /// Vertical, in degrees.
    var fieldOfView: Float
    var headMin: SIMD3<Float>
    var headMax: SIMD3<Float>
    var neck: SIMD3<Float>

    /// The middle of the head without ears and horns. A shark's body hangs far above its neck.
    var headCenter: SIMD3<Float> {
        return SIMD3<Float>(0.0, self.headMin.y > 8.0 ? (self.headMin.y + self.headMax.y) / 2.0 : 13.5, 1.0)
    }

    /// How large a unit is on a person, in metres: a head of the usual size covers a person's with the hair, and a
    /// narrow one is enlarged some.
    var metresPerUnit: Float {
        let halfWidth = max(1.0, self.headMax.x)
        return 0.0115 * min(1.3, max(1.0, 12.0 / halfWidth))
    }
}

/// Where the face is in the camera's picture.
struct BubblesMemojiFace {
    /// From the face to the camera, whose x runs along the picture as it comes from the sensor, on its side.
    var faceToCamera: simd_float4x4
    /// The picture's focal length and principal point, in its pixels.
    var focalLength: SIMD2<Float>
    var principalPoint: SIMD2<Float>
    var pictureSize: SIMD2<Float>
}

/// How the character's picture lies over the camera's. Both are squares seen as in a mirror, with y down, and the numbers
/// are shares of their sides.
struct BubblesMemojiMaskPlacement: Equatable {
    /// The middle of the character's head in its own picture, and where that goes.
    var anchor: CGPoint
    var center: CGPoint
    var scale: CGFloat
    /// Counter-clockwise, in radians.
    var angle: CGFloat
}

private extension simd_float4x4 {
    init(_ rotation: simd_quatf, position: SIMD3<Float>) {
        self = simd_float4x4(rotation)
        self.columns.3 = SIMD4<Float>(position.x, position.y, position.z, 1.0)
    }
}

/// The head's turn as the character is to take it, and where its picture goes. The tilt to a shoulder is left to the
/// placement: turning the picture keeps the head on the face, while the character would swing it about its neck.
/// Nil for a face behind the camera.
func bubblesMemojiMaskPlacement(face: BubblesMemojiFace, model: BubblesMemojiModel) -> (head: simd_quatf, placement: BubblesMemojiMaskPlacement)? {
    // The middle of a person's head, from ARKit's origin behind the nose.
    let center = simd_mul(face.faceToCamera, SIMD4<Float>(0.0, 0.03, -0.03, 1.0))
    let distance = -center.z
    guard distance > 0.05 else {
        return nil
    }
    let pictureSide = min(face.pictureSize.x, face.pictureSize.y)
    let x = (face.principalPoint.x + face.focalLength.x * center.x / distance - (face.pictureSize.x - pictureSide) / 2.0) / pictureSide
    let y = (face.principalPoint.y - face.focalLength.y * center.y / distance - (face.pictureSize.y - pictureSide) / 2.0) / pictureSide

    // The phone is upright and the picture on its side; upright and mirrored, x and y change places.
    let turned = simd_quatf(face.faceToCamera)
    let upright = simd_quatf(angle: -.pi / 2.0, axis: SIMD3<Float>(0.0, 0.0, 1.0)) * turned
    let mirrored = simd_quatf(ix: upright.imag.x, iy: -upright.imag.y, iz: -upright.imag.z, r: upright.real)
    // Away from the middle the camera sees the face from the side, while the renderer looks straight at its character.
    let direction = simd_normalize(SIMD3<Float>(-center.y, -center.x, center.z))
    let seen = simd_quatf(from: direction, to: SIMD3<Float>(0.0, 0.0, -1.0)) * mirrored
    let up = seen.act(SIMD3<Float>(0.0, 1.0, 0.0))
    let angle = atan2(-up.x, up.y)
    let head = simd_quatf(angle: -angle, axis: SIMD3<Float>(0.0, 0.0, 1.0)) * seen

    let posedCenter = model.neck + head.act(model.headCenter - model.neck)
    let rendered = simd_mul(model.cameraTransform.inverse, SIMD4<Float>(posedCenter.x, posedCenter.y, posedCenter.z, 1.0))
    guard rendered.z < -1.0 else {
        return nil
    }
    // Shares of the character's picture, for a unit at the head's distance.
    let unit = 0.5 / tan(model.fieldOfView * .pi / 360.0) / -rendered.z
    let metre = face.focalLength.x / distance / pictureSide
    return (head, BubblesMemojiMaskPlacement(
        anchor: CGPoint(x: CGFloat(0.5 + rendered.x * unit), y: CGFloat(0.5 - rendered.y * unit)),
        center: CGPoint(x: CGFloat(y), y: CGFloat(x)),
        scale: CGFloat(metre * model.metresPerUnit / unit),
        angle: CGFloat(angle)
    ))
}
