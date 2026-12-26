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

/// A character that repeats the user's face, in place of the front camera's picture, and its frames for the recorder.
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
    private static let backgroundRgb: (CGFloat, CGFloat, CGFloat) = (0.02, 0.56, 1.0)
    private static let loadQueue = DispatchQueue(label: "BubblesMemoji.Load", qos: .userInitiated)

    /// The character's picture for the recorder, `frameSide` square and NV12, mirrored left to right (the recorder
    /// mirrors what comes from the front). Called on a private queue.
    public var frameOutput: ((CVPixelBuffer) -> Void)?
    /// The character cannot be shown at all (AvatarKit changed); on the main thread.
    public var failed: (() -> Void)?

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

    public init(store: BubblesMemojiStore = .shared) {
        self.store = store
        super.init(frame: CGRect())
        let (red, green, blue) = BubblesMemojiCameraView.backgroundRgb
        self.backgroundColor = UIColor(red: red, green: green, blue: blue, alpha: 1.0)
        self.isUserInteractionEnabled = false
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
            self.addSubview(view)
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
    }

    public func session(_ session: ARSession, didUpdate frame: ARFrame) {
        guard self.isRunning, let avatar = self.avatar, let face = frame.anchors.lazy.compactMap({ $0 as? ARFaceAnchor }).first, face.isTracked else {
            return
        }
        var weights: [String: Double] = [:]
        for (location, value) in face.blendShapes {
            weights[location.rawValue] = value.doubleValue
        }
        let head = simd_quatf(simd_mul(frame.camera.viewMatrix(for: .portrait), face.transform)).vector
        let _ = BubblesAvatarKit.pose(avatar, weights: bubblesMirroredBlendShapes(weights).mapValues { NSNumber(value: $0) }, head: simd_quatf(ix: head.x, iy: -head.y, iz: -head.z, r: head.w))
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

    #if targetEnvironment(simulator)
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

/// Draws a picture over the background, mirrored, and turns it into the NV12 the round video recorder takes.
/// Used on one queue at a time.
final class BubblesMemojiFrameConverter {
    private let side: Int
    private let background: (CGFloat, CGFloat, CGFloat)
    private let bgraPool: CVPixelBufferPool
    private let outputPool: CVPixelBufferPool
    private var conversion: vImage_ARGBToYpCbCr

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
    }

    func convert(_ image: CGImage) -> CVPixelBuffer? {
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
        if let context {
            let rect = CGRect(x: 0.0, y: 0.0, width: CGFloat(self.side), height: CGFloat(self.side))
            context.setFillColor(red: self.background.0, green: self.background.1, blue: self.background.2, alpha: 1.0)
            context.fill(rect)
            context.translateBy(x: rect.width, y: 0.0)
            context.scaleBy(x: -1.0, y: 1.0)
            context.draw(image, in: rect)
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
        guard context != nil else {
            return nil
        }
        func plane(_ index: Int) -> vImage_Buffer {
            return vImage_Buffer(data: CVPixelBufferGetBaseAddressOfPlane(output, index), height: vImagePixelCount(CVPixelBufferGetHeightOfPlane(output, index)), width: vImagePixelCount(CVPixelBufferGetWidthOfPlane(output, index)), rowBytes: CVPixelBufferGetBytesPerRowOfPlane(output, index))
        }
        var source = vImage_Buffer(data: CVPixelBufferGetBaseAddress(bgra), height: vImagePixelCount(self.side), width: vImagePixelCount(self.side), rowBytes: CVPixelBufferGetBytesPerRow(bgra))
        var luma = plane(0)
        var chroma = plane(1)
        // The bytes are B, G, R, A; vImage counts them as A, R, G, B.
        guard vImageConvert_ARGB8888To420Yp8_CbCr8(&source, &luma, &chroma, &self.conversion, [3, 2, 1, 0], vImage_Flags(kvImageNoFlags)) == kvImageNoError else {
            return nil
        }
        return output
    }
}
