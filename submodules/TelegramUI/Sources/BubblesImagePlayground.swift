import Foundation
import UIKit
import ImageIO
import ObjectiveC
import Display
import TelegramPresentationData
import ImagePlayground

/// Bubbles: Apple's Image Playground from the "+" menu. A picture opens in the send preview; a Genmoji goes as a sticker,
/// since Telegram has no such emoji. Only on devices with Apple Intelligence turned on.
enum BubblesImagePlayground {
    /// For looking at the menu without Apple Intelligence (a simulator): BUBBLES_PLAYGROUND=1.
    private static var isForced: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.environment["BUBBLES_PLAYGROUND"] == "1"
        #else
        return false
        #endif
    }

    static var isAvailable: Bool {
        if #available(iOS 18.1, *) {
            return ImagePlaygroundViewController.isAvailable || self.isForced
        }
        return false
    }

    /// Other apps are given the Genmoji itself, with its transparent background, from iOS 27 on.
    static var isGenmojiAvailable: Bool {
        if #available(iOS 27.0, *) {
            return ImagePlaygroundViewController.isAvailable || self.isForced
        }
        return false
    }
}

@available(iOS 18.1, *)
private final class BubblesImagePlaygroundDelegate: NSObject, ImagePlaygroundViewController.Delegate {
    private let completion: (UIImage, Bool) -> Void

    /// The image and whether it is a Genmoji.
    init(completion: @escaping (UIImage, Bool) -> Void) {
        self.completion = completion
    }

    func imagePlaygroundViewController(_ imagePlaygroundViewController: ImagePlaygroundViewController, didCreateImageAt imageURL: URL) {
        // Read at once: the file is the sheet's and may go away with it.
        let image = (try? Data(contentsOf: imageURL)).flatMap(UIImage.init(data:))
        self.finish(imagePlaygroundViewController, image: image, isGenmoji: false)
    }

    func imagePlaygroundViewController(_ imagePlaygroundViewController: ImagePlaygroundViewController, didCreate adaptiveImageGlyph: NSAdaptiveImageGlyph) {
        self.finish(imagePlaygroundViewController, image: bubblesLargestImage(adaptiveImageGlyph.imageContent), isGenmoji: true)
    }

    func imagePlaygroundViewControllerDidCancel(_ imagePlaygroundViewController: ImagePlaygroundViewController) {
        imagePlaygroundViewController.dismiss(animated: true)
    }

    private func finish(_ controller: UIViewController, image: UIImage?, isGenmoji: Bool) {
        let completion = self.completion
        controller.dismiss(animated: true, completion: {
            if let image {
                completion(image, isGenmoji)
            }
        })
    }
}

/// A Genmoji's data holds the picture in several sizes.
private func bubblesLargestImage(_ data: Data) -> UIImage? {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
        return nil
    }
    let images = (0 ..< CGImageSourceGetCount(source)).compactMap { CGImageSourceCreateImageAtIndex(source, $0, nil) }
    return images.max(by: { $0.width < $1.width }).map { UIImage(cgImage: $0) }
}

private var bubblesImagePlaygroundDelegateKey: UInt8 = 0

extension ChatControllerImpl {
    func bubblesOpenImagePlayground(genmoji: Bool) {
        guard #available(iOS 18.1, *), BubblesImagePlayground.isAvailable else {
            return
        }
        self.chatDisplayNode.dismissInput()
        guard var top = self.view.window?.rootViewController else {
            return
        }
        while let presented = top.presentedViewController {
            top = presented
        }
        let controller = ImagePlaygroundViewController()
        if genmoji {
            guard #available(iOS 27.0, *) else {
                return
            }
            controller.allowedGenerationStyles = [.emoji]
            controller.selectedGenerationStyle = .emoji
        }
        let delegate = BubblesImagePlaygroundDelegate(completion: { [weak self] image, isGenmoji in
            guard let self else {
                return
            }
            if isGenmoji {
                self.enqueueStickerImage(image, isMemoji: false)
            } else {
                self.displayPasteMenu([.image(image.fixedOrientation())])
            }
        })
        controller.delegate = delegate
        // The controller holds its delegate weakly.
        objc_setAssociatedObject(controller, &bubblesImagePlaygroundDelegateKey, delegate, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        top.present(controller, animated: true)
    }
}
