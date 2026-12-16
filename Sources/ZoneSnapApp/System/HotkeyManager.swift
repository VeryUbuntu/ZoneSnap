import Carbon
import Foundation

/// Global hotkey actions registered via Carbon `RegisterEventHotKey` (zero extra permissions).
enum HotkeyAction: UInt32, CaseIterable {
    case snapBackAll = 1            // ⌃⌥R
    case saveSnapshot = 2           // ⌃⌥S
    case openZoneEditor = 3         // ⌃⌥E
    case movePreviousZone = 4       // ⌃⌥←
    case moveNextZone = 5           // ⌃⌥→
    case restoreOriginalFrame = 6   // ⌃⌥Z

    var keyCode: UInt32 {
        switch self {
        case .snapBackAll: return UInt32(kVK_ANSI_R)
        case .saveSnapshot: return UInt32(kVK_ANSI_S)
        case .openZoneEditor: return UInt32(kVK_ANSI_E)
        case .movePreviousZone: return UInt32(kVK_LeftArrow)
        case .moveNextZone: return UInt32(kVK_RightArrow)
        case .restoreOriginalFrame: return UInt32(kVK_ANSI_Z)
        }
    }

    var modifiers: UInt32 {
        UInt32(controlKey | optionKey)
    }

    var shortcutLabel: String {
        switch self {
        case .snapBackAll: return "⌃⌥R"
        case .saveSnapshot: return "⌃⌥S"
        case .openZoneEditor: return "⌃⌥E"
        case .movePreviousZone: return "⌃⌥←"
        case .moveNextZone: return "⌃⌥→"
        case .restoreOriginalFrame: return "⌃⌥Z"
        }
    }
}

final class HotkeyManager {
    var onAction: ((HotkeyAction) -> Void)?

    private var eventHandlerRef: EventHandlerRef?
    private var hotKeyRefs: [EventHotKeyRef] = []
    private let signature: OSType = 0x5A534E50 // "ZSNP"

    deinit {
        unregisterAll()
    }

    func registerDefaults() {
        unregisterAll()

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let userInfo = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, eventRef, refcon -> OSStatus in
                guard let refcon, let eventRef else { return OSStatus(eventNotHandledErr) }
                var hotKeyID = EventHotKeyID()
                let status = GetEventParameter(
                    eventRef,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                guard status == noErr else { return status }
                let manager = Unmanaged<HotkeyManager>.fromOpaque(refcon).takeUnretainedValue()
                if let action = HotkeyAction(rawValue: hotKeyID.id) {
                    DispatchQueue.main.async {
                        manager.onAction?(action)
                    }
                }
                return noErr
            },
            1,
            &eventType,
            userInfo,
            &eventHandlerRef
        )

        for action in HotkeyAction.allCases {
            var hotKeyRef: EventHotKeyRef?
            let hotKeyID = EventHotKeyID(signature: signature, id: action.rawValue)
            let status = RegisterEventHotKey(
                action.keyCode,
                action.modifiers,
                hotKeyID,
                GetApplicationEventTarget(),
                0,
                &hotKeyRef
            )
            if status == noErr, let hotKeyRef {
                hotKeyRefs.append(hotKeyRef)
            }
        }
    }

    func unregisterAll() {
        for ref in hotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
            eventHandlerRef = nil
        }
    }
}
