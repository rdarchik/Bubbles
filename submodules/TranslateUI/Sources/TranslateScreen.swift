import Foundation
import UIKit
import Display
import AsyncDisplayKit
import TelegramCore
import SwiftSignalKit
import AccountContext
import SwiftUI
import TelegramUIPreferences

public func presentTranslateScreen(
    context: AccountContext,
    text: String,
    entities: [MessageTextEntity] = [],
    canCopy: Bool,
    fromLanguage: String?,
    toLanguage: String? = nil,
    isExpanded: Bool = false,
    ignoredLanguages: [String]? = nil,
    replaceText: ((String, [MessageTextEntity]) -> Void)? = nil,
    translateChat: ((String, String) -> Void)? = nil,
    pushController: @escaping (ViewController) -> Void = { _ in },
    presentController: @escaping (ViewController) -> Void = { _ in },
    wasDismissed: (() -> Void)? = nil,
    display: (ViewController) -> Void
) {
    let translationConfiguration = TranslationConfiguration.with(appConfiguration: context.currentAppConfiguration.with { $0 })
    var useSystemTranslation = false
    switch translationConfiguration.manual {
    case .system:
        #if !targetEnvironment(macCatalyst)   // the system Translate sheet (translationPresentation) is unavailable in Mac Catalyst
        if #available(iOS 18.0, *) {
            useSystemTranslation = true
        }
        #endif
    default:
        break
    }
    // Bubbles: Apple's translator on the device, whatever the server's configuration.
    #if !targetEnvironment(macCatalyst)
    if #available(iOS 18.0, *), BubblesTabSettings.translatesChatsOnDevice {
        useSystemTranslation = true
    }
    #endif
    
    if useSystemTranslation {
        presentSystemTranslateScreen(context: context, text: text, replaceText: replaceText.flatMap { replaceText in
            return { translated in
                replaceText(translated, [])
            }
        })
    } else {
    }
}

private func presentSystemTranslateScreen(context: AccountContext, text: String, replaceText: ((String) -> Void)? = nil) {
    #if !targetEnvironment(macCatalyst)
    if #available(iOS 18.0, *), let rootViewController = context.sharedContext.mainWindow?.viewController?.view.window?.rootViewController {
        var dismissImpl: (() -> Void)?
        let pickerView = TranslateScreenHostingView(text: text, replaceText: replaceText, completionHandler: { [weak rootViewController] in
            DispatchQueue.main.async(execute: {
                guard let presentedController = rootViewController?.presentedViewController, presentedController.isBeingDismissed == false else { return }
                dismissImpl?()
            })
        })
        let hostingController = UIHostingController(rootView: pickerView)
        hostingController.view.isHidden = true
        hostingController.modalPresentationStyle = .overCurrentContext
        rootViewController.present(hostingController, animated: true)
        dismissImpl = { [weak hostingController] in
            Queue.mainQueue().after(0.4, {
                hostingController?.dismiss(animated: false)
            })
        }
    }
    #endif
}

#if !targetEnvironment(macCatalyst)
@available(iOS 18.0, *)
struct TranslateScreenHostingView: View {
    @State var presented = true
    var text: String
    var replaceText: ((String) -> Void)?
    var handler: () -> Void
    
    init(text: String, replaceText: ((String) -> Void)? = nil, completionHandler: @escaping () -> Void) {
        self.text = text
        self.replaceText = replaceText
        self.handler = completionHandler
    }
    
    var body: some View {
        // Bubbles: with somewhere to put it (the message field), the sheet offers Replace with Translation.
        if let replaceText {
            Spacer()
                .translationPresentation(
                    isPresented: $presented,
                    text: text,
                    replacementAction: { translated in
                        replaceText(translated)
                    }
                )
                .onChange(of: presented) { newValue in
                    if newValue == false {
                        handler()
                    }
                }
        } else {
            self.plainBody
        }
    }
    
    private var plainBody: some View {
        Spacer()
            .translationPresentation(
                isPresented: $presented,
                text: text
            )
            .onChange(of: presented) { newValue in
                if newValue == false {
                    handler()
                }
            }
    }
}
#endif
