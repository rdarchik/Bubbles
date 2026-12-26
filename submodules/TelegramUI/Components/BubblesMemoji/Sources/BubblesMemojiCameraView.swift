import Foundation
import UIKit
import ARKit
import CoreVideo
import Accelerate
import SwiftSignalKit
import BubblesAvatarKit

/// ARKit's names for the face seen in a mirror, as a selfie shows it: left and right change places.
func bubblesMirroredBlendShapes(_ weights: [String: Double]) -> [String: Double] {
    var result: [String: Double] = [:]
    for (name, value) in weights {
        let mirrored: String
        if name.hasSuffix("_L") {
            mirrored = String(name.dropLast(2)) + "_R"
        } else if name.hasSuffix("_R") {
            mirrored = String(name.dropLast(2)) + "_L"
        } else if name.hasSuffix("Left") {
            mirrored = String(name.dropLast(4)) + "Right"
        } else if name.hasSuffix("Right") {
            mirrored = String(name.dropLast(5)) + "Left"
        } else {
            mirrored = name
        }
        result[mirrored] = value
    }
    return result
}

/// A character that repeats the user's face, and its frames for the recorder: in place of the front camera's picture, or
/// as a mask on the face in it.
/// ARKit owns the camera while it tracks, so nothing else may be capturing video then.
public final class BubblesMemojiCameraView: UIView, ARSessionDelegate {
    /// Whether this device can track a face. The simulator cannot: there a debug build moves the character by itself.
    public static var isSupported: Bool {
        #if targetEnvironment(simulator)
        return true
        #else
        return ARFaceTrackingConfiguration.isSupported
        #endif
    }

    private static let frameSide = 480
    private static let framesPerSecond = 30
    private static let backgroundRgb: (CGFloat, CGFloat, CGFloat) = (1.0, 1.0, 1.0)
    private static let loadQueue = DispatchQueue(label: "BubblesMemoji.Load", qos: .userInitiated)

    /// The character's picture for the recorder, `frameSide` square and NV12, mirrored left to right (the recorder
    /// mirrors what comes from the front). Called on a private queue.
    public var frameOutput: ((CVPixelBuffer) -> Void)?
    /// The character cannot be shown at all (AvatarKit changed); on the main thread.
    public var failed: (() -> Void)?

    /// Whether the character is worn as a mask over the camera's picture.
    public var isMask: Bool {
        didSet {
            if self.isMask != oldValue {
                self.updateIsMask()
            }
        }
    }
    /// The mask's picture, the camera's with the character on it. The character's own view stays under it, drawing.
    private let maskPictureView = UIImageView()
    private var model = BubblesMemojiModel.standard
    private var cameraPicture: CVPixelBuffer?
    private var firstCameraPictureTime: Double?
    /// The mask stays where the face was last seen for a moment, so that it does not blink.
    private var lastPlacement: (placement: BubblesMemojiMaskPlacement, time: Double)?
    private static let maskHoldDuration = 1.0

    private let store: BubblesMemojiStore
    private var avatarView: UIView?
    private var avatar: Any?
    private var character: BubblesMemojiCharacter?
    private var loadGeneration = 0

    private var session: ARSession?
    private var displayLink: CADisplayLink?
    private var isRunning = false
    private var isTracking = false
    private var startTime: Double = 0.0
    private var framesSinceShown = 0

    private let readyPromise = ValuePromise<Bool>(false, ignoreRepeated: true)
    /// Whether the character is on screen and its frames are coming.
    public var isReady: Signal<Bool, NoError> {
        return self.readyPromise.get()
    }

    private let frameQueue = DispatchQueue(label: "BubblesMemoji.Frames", qos: .userInitiated)
    private let frameConverter = BubblesMemojiFrameConverter(side: frameSide, background: backgroundRgb)
    private let isConverting = Atomic<Bool>(value: false)

    public init(isMask: Bool = false, store: BubblesMemojiStore = .shared) {
        self.isMask = isMask
        self.store = store
        super.init(frame: CGRect())
        self.isUserInteractionEnabled = false
        // The recorder's frames are not mirrored.
        self.maskPictureView.transform = CGAffineTransform(scaleX: -1.0, y: 1.0)
        self.addSubview(self.maskPictureView)
        self.updateIsMask()
    }

    private func updateIsMask() {
        let (red, green, blue) = BubblesMemojiCameraView.backgroundRgb
        // Until the mask has a picture, what is under this view shows.
        self.backgroundColor = self.isMask ? .clear : UIColor(red: red, green: green, blue: blue, alpha: 1.0)
        self.maskPictureView.isHidden = !self.isMask
        self.maskPictureView.image = nil
        self.avatarView?.alpha = self.isMask ? 0.0 : 1.0
        self.cameraPicture = nil
        self.firstCameraPictureTime = nil
        self.lastPlacement = nil
        #if targetEnvironment(simulator)
        self.simulatorPicture?.view.isHidden = self.isMask
        #endif
    }

    required init?(coder: NSCoder) {
        preconditionFailure()
    }

    deinit {
        self.displayLink?.invalidate()
        self.session?.pause()
    }

    override public func layoutSubviews() {
        super.layoutSubviews()
        self.avatarView?.frame = self.bounds
        self.maskPictureView.bounds = CGRect(origin: CGPoint(), size: self.bounds.size)
        self.maskPictureView.center = CGPoint(x: self.bounds.midX, y: self.bounds.midY)
    }

    /// Shows the character and sends its frames. The face is followed once `startTracking` says the camera is free.
    public func start() {
        guard !self.isRunning else {
            return
        }
        self.isRunning = true
        self.startTime = CACurrentMediaTime()
        self.framesSinceShown = 0

        let link = CADisplayLink(target: BubblesMemojiDisplayLinkTarget(self), selector: #selector(BubblesMemojiDisplayLinkTarget.tick))
        link.preferredFramesPerSecond = BubblesMemojiCameraView.framesPerSecond
        link.add(to: .main, forMode: .common)
        self.displayLink = link

        if self.avatar == nil {
            self.show(self.store.selected)
        }
    }

    public func startTracking() {
        guard self.isRunning, !self.isTracking else {
            return
        }
        self.isTracking = true
        guard ARFaceTrackingConfiguration.isSupported else {
            return
        }
        let session = self.session ?? ARSession()
        session.delegate = self
        self.session = session
        let configuration = ARFaceTrackingConfiguration()
        configuration.isLightEstimationEnabled = false
        session.run(configuration)
    }

    /// Lets the camera go.
    public func stop() {
        self.isRunning = false
        self.isTracking = false
        self.session?.pause()
        self.displayLink?.invalidate()
        self.displayLink = nil
        self.cameraPicture = nil
        self.firstCameraPictureTime = nil
        self.lastPlacement = nil
        self.readyPromise.set(false)
    }

    public func show(_ character: BubblesMemojiCharacter) {
        guard self.character != character || self.avatar == nil else {
            return
        }
        self.character = character
        self.loadGeneration += 1
        let generation = self.loadGeneration
        var data: Data?
        if case let .own(id) = character {
            data = self.store.data(id)
        }
        // The frameworks and a character take a noticeable while to load.
        BubblesMemojiCameraView.loadQueue.async { [weak self] in
            var avatar: Any?
            switch character {
            case let .animoji(name):
                avatar = BubblesAvatarKit.animojiNamed(name)
            case .own:
                avatar = data.flatMap { BubblesAvatarKit.memoji(with: $0) }
            }
            DispatchQueue.main.async {
                guard let self, self.loadGeneration == generation else {
                    return
                }
                self.setAvatar(avatar)
            }
        }
    }

    private func setAvatar(_ avatar: Any?) {
        if self.avatarView == nil, let view = BubblesAvatarKit.makeView() {
            view.backgroundColor = .clear
            view.isUserInteractionEnabled = false
            view.frame = self.bounds
            view.alpha = self.isMask ? 0.0 : 1.0
            self.insertSubview(view, belowSubview: self.maskPictureView)
            self.avatarView = view
        }
        guard let avatar, let avatarView = self.avatarView, BubblesAvatarKit.showAvatar(avatar, in: avatarView) else {
            if self.avatar == nil {
                self.character = nil
                self.failed?()
            }
            return
        }
        self.avatar = avatar
        self.framesSinceShown = 0
        self.model = BubblesMemojiCameraView.model(avatar: avatar, view: avatarView)
    }

    private static func model(avatar: Any, view: UIView) -> BubblesMemojiModel {
        var model = BubblesMemojiModel.standard
        var transform = simd_float4x4()
        var fieldOfView: Float = 0.0
        if BubblesAvatarKit.camera(of: view, transform: &transform, fieldOfView: &fieldOfView) {
            model.cameraTransform = transform
            model.fieldOfView = fieldOfView
        }
        var headMin = SIMD3<Float>()
        var headMax = SIMD3<Float>()
        var neck = SIMD3<Float>()
        if BubblesAvatarKit.head(ofAvatar: avatar, min: &headMin, max: &headMax, neck: &neck) {
            model.headMin = headMin
            model.headMax = headMax
            model.neck = neck
        }
        return model
    }

    public func session(_ session: ARSession, didUpdate frame: ARFrame) {
        guard self.isRunning, let avatar = self.avatar else {
            return
        }
        if self.isMask {
            self.cameraPicture = frame.capturedImage
        }
        guard let face = frame.anchors.lazy.compactMap({ $0 as? ARFaceAnchor }).first, face.isTracked else {
            return
        }
        var weights: [String: Double] = [:]
        for (location, value) in face.blendShapes {
            weights[location.rawValue] = value.doubleValue
        }
        // ARKit's picture is mirrored, and the face's turn is the one seen in it; the shapes are named by the face's own sides.
        var head = simd_quatf(simd_mul(frame.camera.viewMatrix(for: .portrait), face.transform))
        if self.isMask {
            let intrinsics = frame.camera.intrinsics
            let place = BubblesMemojiFace(
                faceToCamera: simd_mul(frame.camera.transform.inverse, face.transform),
                focalLength: SIMD2<Float>(intrinsics.columns.0.x, intrinsics.columns.1.y),
                principalPoint: SIMD2<Float>(intrinsics.columns.2.x, intrinsics.columns.2.y),
                pictureSize: SIMD2<Float>(Float(frame.camera.imageResolution.width), Float(frame.camera.imageResolution.height))
            )
            if let result = bubblesMemojiMaskPlacement(face: place, model: self.model) {
                head = result.head
                self.lastPlacement = (result.placement, CACurrentMediaTime())
            }
        }
        let _ = BubblesAvatarKit.pose(avatar, weights: bubblesMirroredBlendShapes(weights).mapValues { NSNumber(value: $0) }, head: head)
    }

    public func sessionInterruptionEnded(_ session: ARSession) {
        if self.isTracking {
            session.run(ARFaceTrackingConfiguration(), options: [.resetTracking, .removeExistingAnchors])
        }
    }

    fileprivate func tick() {
        guard self.isRunning, let avatar = self.avatar, let avatarView = self.avatarView else {
            return
        }
        #if targetEnvironment(simulator)
        let time = CACurrentMediaTime() - self.startTime
        let _ = BubblesAvatarKit.pose(avatar, weights: ["jawOpen": NSNumber(value: max(0.0, sin(time * 4.0)) * 0.8)], head: simd_quatf(angle: Float(0.5 * sin(time)), axis: SIMD3<Float>(0.0, 1.0, 0.0)))
        #else
        let _ = avatar
        #endif

        self.framesSinceShown += 1
        if self.isMask {
            self.tickMask(avatarView: avatarView)
            return
        }
        if self.framesSinceShown == 3 {
            self.readyPromise.set(true)
        }
        // A frame the previous one still holds up is left out.
        guard let frameOutput = self.frameOutput, !self.isConverting.swap(true) else {
            return
        }
        #if targetEnvironment(simulator)
        let snapshot: UIImage? = self.simulatorSnapshot(time: time)
        #else
        let snapshot = BubblesAvatarKit.snapshot(of: avatarView, side: CGFloat(BubblesMemojiCameraView.frameSide))
        #endif
        guard let image = snapshot else {
            let _ = self.isConverting.swap(false)
            return
        }
        if self.framesSinceShown > BubblesMemojiCameraView.framesPerSecond, case let .own(id)? = self.character, self.store.thumbnail(id) == nil {
            self.store.setThumbnail(BubblesMemojiCameraView.makeThumbnail(image), id: id)
        }
        self.frameQueue.async { [frameConverter, isConverting] in
            if let cgImage = image.cgImage, let pixelBuffer = frameConverter?.convert(cgImage) {
                frameOutput(pixelBuffer)
            }
            let _ = isConverting.swap(false)
        }
    }

    private func tickMask(avatarView: UIView) {
        let time = CACurrentMediaTime()
        #if targetEnvironment(simulator)
        let simulated = BubblesMemojiSimulatorCamera.frame(time: time - self.startTime)
        self.cameraPicture = simulated.picture
        self.lastPlacement = bubblesMemojiMaskPlacement(face: simulated.face, model: self.model).map { ($0.placement, time) }
        #endif
        guard let picture = self.cameraPicture, !self.isConverting.swap(true) else {
            return
        }
        self.cameraPicture = nil
        let firstPictureTime = self.firstCameraPictureTime ?? time
        self.firstCameraPictureTime = firstPictureTime

        var mask: (image: CGImage, placement: BubblesMemojiMaskPlacement)?
        if let lastPlacement = self.lastPlacement, time - lastPlacement.time < BubblesMemojiCameraView.maskHoldDuration {
            #if targetEnvironment(simulator)
            let snapshot = self.simulatorMaskSnapshot()
            #else
            let snapshot = BubblesAvatarKit.snapshot(of: avatarView, side: CGFloat(BubblesMemojiCameraView.frameSide))
            #endif
            if let image = snapshot?.cgImage {
                mask = (image, lastPlacement.placement)
            }
        }
        let frameOutput = self.frameOutput
        // A recording starts with the mask on, unless there is no face to put it on.
        let isReady = mask != nil || time - firstPictureTime > 1.0
        self.frameQueue.async { [weak self, frameConverter, isConverting] in
            let result = frameConverter?.convert(camera: picture, mask: mask)
            if let result {
                frameOutput?(result.frame)
            }
            let _ = isConverting.swap(false)
            DispatchQueue.main.async {
                guard let self, self.isRunning, self.isMask, let result else {
                    return
                }
                self.maskPictureView.image = UIImage(cgImage: result.preview)
                if isReady {
                    self.readyPromise.set(true)
                }
            }
        }
    }

    #if targetEnvironment(simulator)
    /// The character's still picture where the renderer would draw it.
    private func simulatorMaskSnapshot() -> UIImage? {
        guard case let .animoji(name)? = self.character, let image = BubblesAvatarKit.thumbnail(forAnimojiNamed: name) else {
            return nil
        }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        return UIGraphicsImageRenderer(size: CGSize(width: 480.0, height: 480.0), format: format).image { _ in
            image.draw(in: CGRect(x: 44.0, y: 16.0, width: 392.0, height: 392.0))
        }
    }

    private var simulatorPicture: (character: BubblesMemojiCharacter, view: UIImageView)?

    /// AvatarKit draws nothing in the simulator: the character's still picture stands in, moving from side to side.
    private func simulatorSnapshot(time: Double) -> UIImage? {
        guard let character = self.character else {
            return nil
        }
        if self.simulatorPicture?.character != character {
            self.simulatorPicture?.view.removeFromSuperview()
            var image: UIImage?
            if case let .animoji(name) = character {
                image = BubblesAvatarKit.thumbnail(forAnimojiNamed: name)
            }
            let view = UIImageView(image: image)
            self.addSubview(view)
            self.simulatorPicture = (character, view)
        }
        guard let view = self.simulatorPicture?.view else {
            return nil
        }
        let place = CGRect(x: 0.25 + 0.15 * sin(time), y: 0.2, width: 0.5, height: 0.5)
        func scaled(_ side: CGFloat) -> CGRect {
            return CGRect(x: place.minX * side, y: place.minY * side, width: place.width * side, height: place.height * side)
        }
        view.frame = scaled(self.bounds.width)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        let side = CGFloat(BubblesMemojiCameraView.frameSide)
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            view.image?.draw(in: scaled(side))
        }
    }
    #endif

    private static func makeThumbnail(_ image: UIImage) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        let size = CGSize(width: 145.0, height: 145.0)
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: CGPoint(), size: size))
        }
    }
}

/// `CADisplayLink` keeps its target.
private final class BubblesMemojiDisplayLinkTarget: NSObject {
    private weak var view: BubblesMemojiCameraView?

    init(_ view: BubblesMemojiCameraView) {
        self.view = view
    }

    @objc func tick() {
        self.view?.tick()
    }
}

/// Draws a picture over the background or the camera's frame, mirrored, and turns it into the NV12 the round video
/// recorder takes.
/// Used on one queue at a time.
final class BubblesMemojiFrameConverter {
    private let side: Int
    private let background: (CGFloat, CGFloat, CGFloat)
    private let bgraPool: CVPixelBufferPool
    private let outputPool: CVPixelBufferPool
    private var conversion: vImage_ARGBToYpCbCr
    private var cameraConversions: [String: vImage_YpCbCrToARGB] = [:]
    /// The camera's planes, scaled and then flipped; turned upright, they go back to the first two.
    private let scratch: [UnsafeMutableRawPointer]

    init?(side: Int, background: (CGFloat, CGFloat, CGFloat)) {
        func makePool(_ format: OSType) -> CVPixelBufferPool? {
            var pool: CVPixelBufferPool?
            let attributes: [String: Any] = [
                kCVPixelBufferPixelFormatTypeKey as String: format,
                kCVPixelBufferWidthKey as String: side,
                kCVPixelBufferHeightKey as String: side,
                kCVPixelBufferMetalCompatibilityKey as String: true,
                kCVPixelBufferIOSurfacePropertiesKey as String: [:] as NSDictionary
            ]
            CVPixelBufferPoolCreate(kCFAllocatorDefault, nil, attributes as CFDictionary, &pool)
            return pool
        }
        var conversion = vImage_ARGBToYpCbCr()
        var range = vImage_YpCbCrPixelRange(Yp_bias: 0, CbCr_bias: 128, YpRangeMax: 255, CbCrRangeMax: 255, YpMax: 255, YpMin: 0, CbCrMax: 255, CbCrMin: 0)
        guard vImageConvert_ARGBToYpCbCr_GenerateConversion(kvImage_ARGBToYpCbCrMatrix_ITU_R_709_2, &range, &conversion, kvImageARGB8888, kvImage420Yp8_CbCr8, vImage_Flags(kvImageNoFlags)) == kvImageNoError else {
            return nil
        }
        guard let bgraPool = makePool(kCVPixelFormatType_32BGRA), let outputPool = makePool(kCVPixelFormatType_420YpCbCr8BiPlanarFullRange) else {
            return nil
        }
        self.side = side
        self.background = background
        self.bgraPool = bgraPool
        self.outputPool = outputPool
        self.conversion = conversion
        self.scratch = [side * side, side * side / 2, side * side, side * side / 2].map { UnsafeMutableRawPointer.allocate(byteCount: $0, alignment: 64) }
    }

    deinit {
        self.scratch.forEach { $0.deallocate() }
    }

    func convert(_ image: CGImage) -> CVPixelBuffer? {
        return self.convert(preview: false, draw: { context, rect, _ in
            context.setFillColor(red: self.background.0, green: self.background.1, blue: self.background.2, alpha: 1.0)
            context.fill(rect)
            context.translateBy(x: rect.width, y: 0.0)
            context.scaleBy(x: -1.0, y: 1.0)
            context.draw(image, in: rect)
            return true
        })?.frame
    }

    /// `camera` is NV12 on its side and mirrored, as ARKit gives the front camera's. The preview is the frame's picture.
    func convert(camera: CVPixelBuffer, mask: (image: CGImage, placement: BubblesMemojiMaskPlacement)?) -> (frame: CVPixelBuffer, preview: CGImage)? {
        guard let result = self.convert(preview: true, draw: { context, rect, buffer in
            guard self.drawCamera(camera, into: buffer) else {
                return false
            }
            if let mask {
                let side = rect.width
                let placement = mask.placement
                context.interpolationQuality = .medium
                context.translateBy(x: side, y: 0.0)
                context.scaleBy(x: -1.0, y: 1.0)
                context.translateBy(x: placement.center.x * side, y: (1.0 - placement.center.y) * side)
                context.rotate(by: placement.angle)
                context.scaleBy(x: placement.scale, y: placement.scale)
                context.translateBy(x: -placement.anchor.x * side, y: -(1.0 - placement.anchor.y) * side)
                context.draw(mask.image, in: rect)
            }
            return true
        }), let preview = result.preview else {
            return nil
        }
        return (result.frame, preview)
    }

    /// The middle square of the camera's frame, turned upright and no longer mirrored, into the BGRA `target`.
    private func drawCamera(_ camera: CVPixelBuffer, into target: vImage_Buffer) -> Bool {
        let format = CVPixelBufferGetPixelFormatType(camera)
        guard format == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange || format == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange else {
            return false
        }
        CVPixelBufferLockBaseAddress(camera, .readOnly)
        defer {
            CVPixelBufferUnlockBaseAddress(camera, .readOnly)
        }
        let width = CVPixelBufferGetWidth(camera)
        let height = CVPixelBufferGetHeight(camera)
        let cropSide = min(width, height) & ~1
        let cropX = ((width - cropSide) / 2) & ~1
        let cropY = ((height - cropSide) / 2) & ~1
        guard let lumaBase = CVPixelBufferGetBaseAddressOfPlane(camera, 0), let chromaBase = CVPixelBufferGetBaseAddressOfPlane(camera, 1) else {
            return false
        }
        let lumaBytes = CVPixelBufferGetBytesPerRowOfPlane(camera, 0)
        let chromaBytes = CVPixelBufferGetBytesPerRowOfPlane(camera, 1)
        var luma = vImage_Buffer(data: lumaBase + cropY * lumaBytes + cropX, height: vImagePixelCount(cropSide), width: vImagePixelCount(cropSide), rowBytes: lumaBytes)
        var chroma = vImage_Buffer(data: chromaBase + cropY / 2 * chromaBytes + cropX, height: vImagePixelCount(cropSide / 2), width: vImagePixelCount(cropSide / 2), rowBytes: chromaBytes)

        let side = self.side
        var buffers: [vImage_Buffer] = []
        for (index, planeSide) in [side, side / 2, side, side / 2].enumerated() {
            buffers.append(vImage_Buffer(data: self.scratch[index], height: vImagePixelCount(planeSide), width: vImagePixelCount(planeSide), rowBytes: side))
        }
        let flags = vImage_Flags(kvImageNoFlags)
        guard vImageScale_Planar8(&luma, &buffers[0], nil, flags) == kvImageNoError,
              vImageScale_CbCr8(&chroma, &buffers[1], nil, flags) == kvImageNoError,
              vImageVerticalReflect_Planar8(&buffers[0], &buffers[2], flags) == kvImageNoError,
              vImageVerticalReflect_Planar16U(&buffers[1], &buffers[3], flags) == kvImageNoError,
              vImageRotate90_Planar8(&buffers[2], &buffers[0], UInt8(kRotate90DegreesClockwise), 0, flags) == kvImageNoError,
              vImageRotate90_Planar16U(&buffers[3], &buffers[1], UInt8(kRotate90DegreesClockwise), 0, flags) == kvImageNoError else {
            return false
        }

        let matrixName = CVBufferCopyAttachment(camera, kCVImageBufferYCbCrMatrixKey, nil) as? String
        let is709 = matrixName == kCVImageBufferYCbCrMatrix_ITU_R_709_2 as String
        let isFullRange = format == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        let conversionKey = "\(is709) \(isFullRange)"
        if self.cameraConversions[conversionKey] == nil {
            var range = isFullRange
                ? vImage_YpCbCrPixelRange(Yp_bias: 0, CbCr_bias: 128, YpRangeMax: 255, CbCrRangeMax: 255, YpMax: 255, YpMin: 0, CbCrMax: 255, CbCrMin: 0)
                : vImage_YpCbCrPixelRange(Yp_bias: 16, CbCr_bias: 128, YpRangeMax: 235, CbCrRangeMax: 240, YpMax: 235, YpMin: 16, CbCrMax: 240, CbCrMin: 16)
            var conversion = vImage_YpCbCrToARGB()
            guard vImageConvert_YpCbCrToARGB_GenerateConversion(is709 ? kvImage_YpCbCrToARGBMatrix_ITU_R_709_2 : kvImage_YpCbCrToARGBMatrix_ITU_R_601_4, &range, &conversion, kvImage420Yp8_CbCr8, kvImageARGB8888, flags) == kvImageNoError else {
                return false
            }
            self.cameraConversions[conversionKey] = conversion
        }
        guard var conversion = self.cameraConversions[conversionKey] else {
            return false
        }
        var target = target
        return vImageConvert_420Yp8_CbCr8ToARGB8888(&buffers[0], &buffers[1], &target, &conversion, [3, 2, 1, 0], 255, flags) == kvImageNoError
    }

    private func convert(preview: Bool, draw: (CGContext, CGRect, vImage_Buffer) -> Bool) -> (frame: CVPixelBuffer, preview: CGImage?)? {
        var bgra: CVPixelBuffer?
        var output: CVPixelBuffer?
        CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, self.bgraPool, &bgra)
        CVPixelBufferPoolCreatePixelBuffer(kCFAllocatorDefault, self.outputPool, &output)
        guard let bgra, let output else {
            return nil
        }
        CVPixelBufferLockBaseAddress(bgra, [])
        let context = CGContext(
            data: CVPixelBufferGetBaseAddress(bgra),
            width: self.side,
            height: self.side,
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(bgra),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        )
        var source = vImage_Buffer(data: CVPixelBufferGetBaseAddress(bgra), height: vImagePixelCount(self.side), width: vImagePixelCount(self.side), rowBytes: CVPixelBufferGetBytesPerRow(bgra))
        var isDrawn = false
        if let context {
            isDrawn = draw(context, CGRect(x: 0.0, y: 0.0, width: CGFloat(self.side), height: CGFloat(self.side)), source)
        }
        CVPixelBufferLockBaseAddress(output, [])
        defer {
            CVPixelBufferUnlockBaseAddress(output, [])
            CVPixelBufferUnlockBaseAddress(bgra, [])
        }
        for (key, value) in [
            (kCVImageBufferColorPrimariesKey, kCVImageBufferColorPrimaries_ITU_R_709_2),
            (kCVImageBufferTransferFunctionKey, kCVImageBufferTransferFunction_ITU_R_709_2),
            (kCVImageBufferYCbCrMatrixKey, kCVImageBufferYCbCrMatrix_ITU_R_709_2)
        ] {
            CVBufferSetAttachment(output, key, value, .shouldPropagate)
        }
        guard isDrawn else {
            return nil
        }
        func plane(_ index: Int) -> vImage_Buffer {
            return vImage_Buffer(data: CVPixelBufferGetBaseAddressOfPlane(output, index), height: vImagePixelCount(CVPixelBufferGetHeightOfPlane(output, index)), width: vImagePixelCount(CVPixelBufferGetWidthOfPlane(output, index)), rowBytes: CVPixelBufferGetBytesPerRowOfPlane(output, index))
        }
        var luma = plane(0)
        var chroma = plane(1)
        // The bytes are B, G, R, A; vImage counts them as A, R, G, B.
        guard vImageConvert_ARGB8888To420Yp8_CbCr8(&source, &luma, &chroma, &self.conversion, [3, 2, 1, 0], vImage_Flags(kvImageNoFlags)) == kvImageNoError else {
            return nil
        }
        return (output, preview ? context?.makeImage() : nil)
    }
}
