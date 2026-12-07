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

public final class ServiceSoundManager {
    private let queue = Queue()
    private var messageDeliverySound: SystemSoundID?
    private var incomingMessageSound: SystemSoundID?
    
    init() {
        self.queue.async {
            self.messageDeliverySound = loadSystemSoundFromBundle(name: "MessageSent.mp3")
            self.incomingMessageSound = loadSystemSoundFromBundle(name: "notification.mp3")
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
