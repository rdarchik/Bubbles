import Foundation
import UIKit
import Display
import AsyncDisplayKit
import TelegramCore
import SwiftSignalKit
import LegacyComponents
import TelegramPresentationData
import TelegramUIPreferences
import AccountContext
import AttachmentUI
import WallpaperGalleryScreen
import ThemeAccentColorScreen

/// Bubbles: soft four-colour gradients in the spirit of the Messages app's backgrounds (sky, water, dusk, lavender,
/// mint, peach), listed first; Telegram's own follow.
private func bubblesGradients(dark: Bool) -> [[UInt32]] {
    if dark {
        return [
            [0x0f2a4a, 0x1d4775, 0x0b1f38, 0x163a66],
            [0x0c3a3e, 0x135e66, 0x082a30, 0x0f4d5c],
            [0x3a1730, 0x5a2a3a, 0x2a1024, 0x4a1f3d],
            [0x241a4a, 0x3a2b70, 0x1a1338, 0x2e2360],
            [0x10302a, 0x1d4a3c, 0x0b231e, 0x163d33],
            [0x3a2618, 0x553a26, 0x2a1b11, 0x4a3020]
        ]
    } else {
        return [
            [0xbfe3ff, 0x8ec5ff, 0xdcefff, 0xa9d4ff],
            [0x9ee6e1, 0x6fc9e8, 0xc4f1ea, 0x86d8f0],
            [0xffc6a8, 0xff9fb0, 0xffe1b8, 0xf7b3d6],
            [0xd9c9ff, 0xb7c3ff, 0xf0d6ff, 0xc6b5f5],
            [0xc9f2d6, 0xa6e3c8, 0xe6f8d2, 0xb8ead9],
            [0xffe3c7, 0xffcfb3, 0xfff0d6, 0xf9d2c0]
        ]
    }
}

private func availableGradients(dark: Bool) -> [[UInt32]] {
    return (BubblesWinter.isSeason ? bubblesWinterGradients(dark: dark) : []) + bubblesGradients(dark: dark) + telegramGradients(dark: dark)
}

/// Bubbles: in season (`BubblesWinter`), before everything else: frost, northern lights, a winter dusk, fir and berries.
/// One that was set stays set after the season.
private func bubblesWinterGradients(dark: Bool) -> [[UInt32]] {
    if dark {
        return [
            [0x16324f, 0x2b5a80, 0x0d2036, 0x3f7396],
            [0x0b2b3a, 0x1c7a6b, 0x10203f, 0x3b3f8a],
            [0x1c2350, 0x5a3f7a, 0x121736, 0x7a4a6e],
            [0x0f3326, 0x1f5a40, 0x3d1620, 0x6a2230]
        ]
    } else {
        return [
            [0xd6ecfb, 0xa9d1ee, 0xf1f9ff, 0xbfdcf2],
            [0x9fe3d2, 0x8fc4f0, 0xc9f2e4, 0xb5b4f2],
            [0xb9c8f2, 0xf2c4d6, 0xdde4fb, 0xd3b9e8],
            [0x9fd0b4, 0xcfe8d6, 0xf0b3b3, 0xf8dcd6]
        ]
    }
}

private func telegramGradients(dark: Bool) -> [[UInt32]] {
    if dark {
        return [
            [0x1e3557, 0x151a36, 0x1c4352, 0x2a4541] as [UInt32],
            [0x1d223f, 0x1d1832, 0x1b2943, 0x141631] as [UInt32],
            [0x203439, 0x102028, 0x1d3c3a, 0x172635] as [UInt32],
            [0x1c2731, 0x1a1c25, 0x27303b, 0x1b1b21] as [UInt32],
            [0x3a1c3a, 0x24193c, 0x392e3e, 0x1a1632] as [UInt32],
            [0x2c211b, 0x44332a, 0x22191f, 0x3b2d36] as [UInt32],
            [0x1e3557, 0x182036, 0x1c4352, 0x16263a] as [UInt32],
            [0x111236, 0x14424f, 0x0b2334, 0x3b315d] as [UInt32],
            [0x2d4836, 0x172b19, 0x364331, 0x103231] as [UInt32]
        ]
    } else {
        return [
            [0xdbddbb, 0x6ba587, 0xd5d88d, 0x88b884] as [UInt32],
            [0x8dc0eb, 0xb9d1ea, 0xc6b1ef, 0xebd7ef] as [UInt32],
            [0x97beeb, 0xb1e9ea, 0xc6b1ef, 0xefb7dc] as [UInt32],
            [0x8adbf2, 0x888dec, 0xe39fea, 0x679ced] as [UInt32],
            [0xb0cdeb, 0x9fb0ea, 0xbbead5, 0xb2e3dd] as [UInt32],
            [0xdaeac8, 0xa2b4ff, 0xeccbff, 0xb9e2ff] as [UInt32],
            [0xdceb92, 0x8fe1d6, 0x67a3f2, 0x85d685] as [UInt32],
            [0xeaa36e, 0xf0e486, 0xf29ebf, 0xe8c06e] as [UInt32],
            [0xffc3b2, 0xe2c0ff, 0xffe7b2, 0xf8cece] as [UInt32]
        ]
    }
}

private func availableColors(dark: Bool) -> [UInt32] {
    if dark {
        return [
            0x1D2D3C,
            0x111B26,
            0x0B141E,
            0x1F361F,
            0x131F15,
            0x0E1710,
            0x2F2E27,
            0x2A261F,
            0x191817,
            0x432E30,
            0x2E1C1E,
            0x1F1314,
            0x432E3C,
            0x2E1C28,
            0x1F131B,
            0x3C2E43,
            0x291C2E,
            0x1D1221,
            0x312E43,
            0x1E1C2E,
            0x141221,
            0x2F3F3F,
            0x212D30,
            0x141E20,
            0x272524,
            0x191716,
            0x000000
        ]
    } else {
        return [
            0xD3DFEA,
            0xA5C5DB,
            0x6F99C8,
            0xD2E3A9,
            0xA4D48E,
            0x7DBB6E,
            0xE6DDAE,
            0xD5BE91,
            0xCBA479,
            0xEBC0B9,
            0xE0A79D,
            0xC97870,
            0xEBB9C8,
            0xE09DB7,
            0xD27593,
            0xDAC2ED,
            0xD3A5E7,
            0xB587D2,
            0xC2C2ED,
            0xA5A5E7,
            0x7F7FD0,
            0xC2E2ED,
            0xA5D6E7,
            0x7FBAD0,
            0xD6C2B9,
            0x9C8882,
            0x000000
        ]
    }
}

public final class ThemeColorsGridController: ViewController, AttachmentContainable {
    public enum Mode {
        case `default`
        case peer(EnginePeer)

        var galleryMode: WallpaperGalleryController.Mode {
            switch self {
            case .default:
                return .default
            case let .peer(peer):
                return .peer(peer, false)
            }
        }

        var colorPickerMode: ThemeAccentColorController.ResultMode {
            switch self {
            case .default:
                return .default
            case let .peer(peer):
                return .peer(peer)
            }
        }
    }

    private var controllerNode: ThemeColorsGridControllerNode {
        return self.displayNode as! ThemeColorsGridControllerNode
    }

    private let _ready = Promise<Bool>()
    public override var ready: Promise<Bool> {
        return self._ready
    }

    private let context: AccountContext
    let mode: Mode

    private var presentationData: PresentationData
    private var presentationDataDisposable: Disposable?

    private var validLayout: ContainerViewLayout?

    private var previousContentOffset: GridNodeVisibleContentOffset?

    fileprivate var mainButtonState: AttachmentMainButtonState?

    var pushController: (ViewController) -> Void = { _ in }
    var dismissControllers: (() -> Void)?
    var openGallery: (() -> Void)?

    public init(context: AccountContext, mode: Mode = .default, canDelete: Bool = false) {
        self.context = context
        self.mode = mode
        self.presentationData = context.sharedContext.currentPresentationData.with { $0 }

        super.init(navigationBarPresentationData: NavigationBarPresentationData(presentationData: self.presentationData))

        self.statusBar.statusBarStyle = self.presentationData.theme.rootController.statusBarStyle.style

        self.scrollToTop = { [weak self] in
            if let strongSelf = self {
                strongSelf.controllerNode.scrollToTop()
            }
        }

        self.presentationDataDisposable = (context.sharedContext.presentationData
        |> deliverOnMainQueue).start(next: { [weak self] presentationData in
            if let strongSelf = self {
                let previousTheme = strongSelf.presentationData.theme
                let previousStrings = strongSelf.presentationData.strings

                strongSelf.presentationData = presentationData

                if previousTheme !== presentationData.theme || previousStrings !== presentationData.strings {
                    strongSelf.updateThemeAndStrings()
                }
            }
        })

        if case .peer = mode {
            self.title = self.presentationData.strings.Conversation_Theme_ChooseColorTitle
            self.navigationItem.leftBarButtonItem = UIBarButtonItem(title: "___close", style: .plain, target: self, action: #selector(self.cancelPressed))
            self.navigationItem.rightBarButtonItem = UIBarButtonItem(title: self.presentationData.strings.Conversation_Theme_SetCustomColor, style: .plain, target: self, action: #selector(self.customPressed))
        } else {
            self.title = self.presentationData.strings.WallpaperColors_Title
        }

        self.pushController = { [weak self] controller in
            self?.push(controller)
        }

        self.mainButtonState = AttachmentMainButtonState(text: self.presentationData.strings.Conversation_Theme_SetPhotoWallpaper, font: .regular, background: .color(.clear), textColor: self.presentationData.theme.actionSheet.controlAccentColor, isVisible: true, progress: .none, isEnabled: true, hasShimmer: false)
    }

    required public init(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        self.presentationDataDisposable?.dispose()
    }

    @objc private func cancelPressed() {
        self.dismiss()
    }

    @objc private func customPressed() {
        self.presentColorPicker()
    }

    private func updateThemeAndStrings() {
        self.title = self.presentationData.strings.WallpaperColors_Title
        self.statusBar.statusBarStyle = self.presentationData.theme.rootController.statusBarStyle.style
        self.navigationBar?.updatePresentationData(NavigationBarPresentationData(presentationData: self.presentationData), transition: .immediate)

        if self.isNodeLoaded {
            self.controllerNode.updatePresentationData(self.presentationData)
        }
    }

    private func presentColorPicker() {
        let _ = (self.context.sharedContext.accountManager.sharedData(keys: [ApplicationSpecificSharedDataKeys.presentationThemeSettings])
        |> take(1)
        |> deliverOnMainQueue).start(next: { [weak self] sharedData in
            guard let strongSelf = self else {
                return
            }
            let settings = sharedData.entries[ApplicationSpecificSharedDataKeys.presentationThemeSettings]?.get(PresentationThemeSettings.self) ?? PresentationThemeSettings.defaultSettings

            let autoNightModeTriggered = strongSelf.presentationData.autoNightModeTriggered
            let themeReference: PresentationThemeReference
            if autoNightModeTriggered {
                themeReference = settings.automaticThemeSwitchSetting.theme
            } else {
                themeReference = settings.theme
            }

            let controller = ThemeAccentColorController(context: strongSelf.context, mode: .background(themeReference: themeReference), resultMode: strongSelf.mode.colorPickerMode)
            controller.completion = { [weak self, weak controller] in
                if let strongSelf = self {
                    if let dismissControllers = strongSelf.dismissControllers {
                        dismissControllers()
                        controller?.dismiss(animated: true)
                    } else if let navigationController = strongSelf.navigationController as? NavigationController {
                        var controllers = navigationController.viewControllers
                        controllers = controllers.filter { controller in
                            if controller is ThemeColorsGridController {
                                return false
                            }
                            return true
                        }
                        navigationController.setViewControllers(controllers, animated: false)
                        controllers = controllers.filter { controller in
                            if controller is ThemeAccentColorController {
                                return false
                            }
                            return true
                        }
                        navigationController.setViewControllers(controllers, animated: true)
                    }
                }
            }
            strongSelf.pushController(controller)
        })
    }

    public override func loadDisplayNode() {
        var dark = false
        if case .default = self.mode {
            dark = self.presentationData.theme.overallDarkAppearance
        }
        self.displayNode = ThemeColorsGridControllerNode(context: self.context, presentationData: self.presentationData, controller: self, gradients: availableGradients(dark: dark), colors: availableColors(dark: dark), push: { [weak self] controller in
            self?.pushController(controller)
        }, pop: { [weak self] in
            if let strongSelf = self, let navigationController = strongSelf.navigationController as? NavigationController {
                let _ = navigationController.popViewController(animated: true)
            }
        }, presentColorPicker: { [weak self] in
            if let strongSelf = self {
                strongSelf.presentColorPicker()
            }
        })

        self.controllerNode.gridNode.visibleContentOffsetChanged = { [weak self] offset in
            if let strongSelf = self {
                strongSelf.previousContentOffset = offset
            }
        }

        self._ready.set(self.controllerNode.ready.get())


        self.displayNodeDidLoad()
    }

    public override func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)

        self.controllerNode.containerLayoutUpdated(layout, navigationBarHeight: self.navigationLayout(layout: layout).navigationFrame.maxY, transition: transition)
    }

    @objc fileprivate func mainButtonPressed() {
        self.dismiss(animated: true)
        self.openGallery?()
    }

    public var requestAttachmentMenuExpansion: () -> Void = {}
    public var updateNavigationStack: (@escaping ([AttachmentContainable]) -> ([AttachmentContainable], AttachmentMediaPickerContext?)) -> Void = { _ in }
    public var parentController: () -> ViewController? = {
        return nil
    }
    public var updateTabBarAlpha: (CGFloat, ContainedViewLayoutTransition) -> Void = { _, _ in }
    public var updateTabBarVisibility: (Bool, ContainedViewLayoutTransition) -> Void = { _, _ in }
    public var cancelPanGesture: () -> Void = { }
    public var isContainerPanning: () -> Bool = { return false }
    public var isContainerExpanded: () -> Bool = { return false }
    public var isMinimized: Bool = false

    public var mediaPickerContext: AttachmentMediaPickerContext? {
        return ThemeColorsGridContext(controller: self)
    }
}

private final class ThemeColorsGridContext: AttachmentMediaPickerContext {
    private weak var controller: ThemeColorsGridController?

    public var mainButtonState: Signal<AttachmentMainButtonState?, NoError> {
        return .single(self.controller?.mainButtonState)
    }

    init(controller: ThemeColorsGridController) {
        self.controller = controller
    }

    func mainButtonAction() {
        self.controller?.mainButtonPressed()
    }
}


public func standaloneColorPickerController(
    context: AccountContext,
    updatedPresentationData: (initial: PresentationData, signal: Signal<PresentationData, NoError>)? = nil,
    peer: EnginePeer,
    push: @escaping (ViewController) -> Void,
    openGallery: @escaping () -> Void
) -> ViewController {
    let controller = AttachmentController(context: context, updatedPresentationData: updatedPresentationData, chatLocation: nil, buttons: [.standalone], initialButton: .standalone, fromMenu: false, hasTextInput: false)
    controller.requestController = { [weak controller] _, present in
        let colorPickerController = ThemeColorsGridController(context: context, mode: .peer(peer))
        colorPickerController.pushController = { controller in
            push(controller)
        }
        colorPickerController.dismissControllers = { [weak controller] in
            controller?.dismiss(animated: true)
        }
        colorPickerController.openGallery = openGallery
        present(colorPickerController, colorPickerController.mediaPickerContext)
        return true
    }
    controller.supportedOrientations = ViewControllerSupportedOrientations(regularSize: .all, compactSize: .portrait)
    return controller
}
