import Foundation
import SwiftSignalKit
import AudioToolbox
import AppBundle
import TelegramUIPreferences

private func loadSystemSoundFromBundle(name: String) -> SystemSoundID? {
    let path = "\(getAppBundle().resourcePath!)/\(name)"
    let url = URL(fileURLWithPath: path)
    var sound: SystemSoundID = 0
    if AudioServicesCreateSystemSoundID(url as CFURL, &sound) == noErr {
        return sound
    }
    return nil
}

/// Bubbles: the system's own Messages sounds (ReceivedMessage.caf and SentMessage.caf), played from the system.
private let bubblesReceivedMessageSound: SystemSoundID = 1003
private let bubblesSentMessageSound: SystemSoundID = 1004

/// Bubbles: the system's own tapback sounds. They have no documented sound number, so they load by file; nil (silence)
/// on a system that keeps them elsewhere.
private func loadBubblesTapbackSound(name: String) -> SystemSoundID? {
    var path = "/System/Library/Audio/UISounds/\(name)"
    #if targetEnvironment(simulator)
    // There "/System" is the Mac's.
    path = (ProcessInfo.processInfo.environment["IPHONE_SIMULATOR_ROOT"] ?? "") + path
    #endif
    let url = URL(fileURLWithPath: path)
    var sound: SystemSoundID = 0
    if AudioServicesCreateSystemSoundID(url as CFURL, &sound) == noErr {
        return sound
    }
    return nil
}

public final class ServiceSoundManager {
    private let queue = Queue()
    private var messageDeliverySound: SystemSoundID?
    private var incomingMessageSound: SystemSoundID?
    private var sentTapbackSound: SystemSoundID?
    private var receivedTapbackSound: SystemSoundID?
    
    init() {
        self.queue.async {
            self.messageDeliverySound = loadSystemSoundFromBundle(name: "MessageSent.mp3")
            self.incomingMessageSound = loadSystemSoundFromBundle(name: "notification.mp3")
            self.sentTapbackSound = loadBubblesTapbackSound(name: "acknowledgment_sent.caf")
            self.receivedTapbackSound = loadBubblesTapbackSound(name: "acknowledgment_received.caf")
        }
    }
    
    public func playMessageDeliveredSound() {
        self.queue.async {
            if BubblesTabSettings.messagesSounds {
                AudioServicesPlaySystemSound(bubblesSentMessageSound)
            } else if let messageDeliverySound = self.messageDeliverySound {
                AudioServicesPlaySystemSound(messageDeliverySound)
            }
        }
    }
    
    public func playIncomingMessageSound() {
        self.queue.async {
            if BubblesTabSettings.messagesSounds {
                AudioServicesPlaySystemSound(bubblesReceivedMessageSound)
            } else if let incomingMessageSound = self.incomingMessageSound {
                AudioServicesPlaySystemSound(incomingMessageSound)
            }
        }
    }
    
    /// Bubbles: a reaction set by the user (`incoming` false) or received on a message on screen, with Messages Sounds on.
    public func playTapbackSound(incoming: Bool) {
        self.queue.async {
            guard BubblesTabSettings.messagesSounds, let sound = incoming ? self.receivedTapbackSound : self.sentTapbackSound else {
                return
            }
            AudioServicesPlaySystemSound(sound)
        }
    }
    
    public func playVibrationSound() {
        self.queue.async {
            AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        }
    }
    
    public func playLockSound() {
        self.queue.async {
            AudioServicesPlaySystemSound(1100)
        }
    }
}

public let serviceSoundManager = ServiceSoundManager()
