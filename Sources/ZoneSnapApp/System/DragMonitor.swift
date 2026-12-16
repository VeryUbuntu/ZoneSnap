import AppKit
import CoreGraphics
import Foundation
import ZoneSnapCore

/// Passive CGEventTap monitor that detects when a user is actively dragging a macOS window
/// (distinguishing window drags from text selection or window-edge resizing) and reports
/// live cursor coordinates, modifier flags, and pre-drag window geometry to the coordinator.
final class DragMonitor {
    struct DragSnapshot {
        let window: LiveWindowHandle
        let initialFrame: CGRect
        let cursorAX: CGPoint
        let flags: CGEventFlags
        let wasCancelled: Bool
    }

    var onDragUpdate: ((DragSnapshot) -> Void)?
    var onDragEnd: ((DragSnapshot) -> Void)?
    var onDragCancelled: (() -> Void)?

    private let accessibility: AccessibilityService
    private let excludedBundleIDsProvider: () -> Set<String>

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private(set) var isRunning = false

    // Active drag state
    private var isMouseDown = false
    private var candidateWindow: LiveWindowHandle?
    private var initialWindowFrame: CGRect?
    private var isDraggingWindow = false
    private var cancelledForCurrentDrag = false
    private var lastCursorAX: CGPoint = .zero
    private var lastFlags: CGEventFlags = []
    private var lastFrameCheckTime: CFAbsoluteTime = 0

    init(
        accessibility: AccessibilityService,
        excludedBundleIDsProvider: @escaping () -> Set<String>
    ) {
        self.accessibility = accessibility
        self.excludedBundleIDsProvider = excludedBundleIDsProvider
    }

    deinit {
        stop()
    }

    @discardableResult
    func start() -> Bool {
        guard !isRunning else { return true }
        guard accessibility.isTrusted() else { return false }

        let mask: CGEventMask =
            (1 << CGEventType.leftMouseDown.rawValue) |
            (1 << CGEventType.leftMouseDragged.rawValue) |
            (1 << CGEventType.leftMouseUp.rawValue) |
            (1 << CGEventType.flagsChanged.rawValue) |
            (1 << CGEventType.keyDown.rawValue)

        let userInfo = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: { _, type, event, refcon in
                guard let refcon else { return Unmanaged.passUnretained(event) }
                let monitor = Unmanaged<DragMonitor>.fromOpaque(refcon).takeUnretainedValue()
                monitor.handleEvent(type: type, event: event)
                return Unmanaged.passUnretained(event)
            },
            userInfo: userInfo
        ) else {
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        eventTap = tap
        runLoopSource = source
        isRunning = true
        return true
    }

    func stop() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
        isRunning = false
        resetDragState()
    }

    private func handleEvent(type: CGEventType, event: CGEvent) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return
        }

        switch type {
        case .leftMouseDown:
            isMouseDown = true
            isDraggingWindow = false
            cancelledForCurrentDrag = false
            lastCursorAX = event.location
            lastFlags = currentLiveFlags(fallback: event.flags)
            lastFrameCheckTime = 0
            captureCandidateWindow()

        case .leftMouseDragged:
            guard isMouseDown else { return }
            lastCursorAX = event.location
            lastFlags = currentLiveFlags(fallback: event.flags)

            if candidateWindow == nil {
                captureCandidateWindow()
            }

            guard let window = candidateWindow, let initialFrame = initialWindowFrame else {
                return
            }

            if !isDraggingWindow {
                let now = CFAbsoluteTimeGetCurrent()
                guard now - lastFrameCheckTime >= 0.016 else { return }
                lastFrameCheckTime = now

                guard let current = accessibility.currentFrame(of: window.element) else { return }
                let moved = hypot(current.origin.x - initialFrame.origin.x, current.origin.y - initialFrame.origin.y)
                let resized = abs(current.width - initialFrame.width) > 2 || abs(current.height - initialFrame.height) > 2

                if resized {
                    candidateWindow = nil
                    initialWindowFrame = nil
                    return
                }
                if moved >= 4 {
                    isDraggingWindow = true
                }
            }

            if isDraggingWindow && !cancelledForCurrentDrag {
                let snapshot = DragSnapshot(
                    window: window,
                    initialFrame: initialFrame,
                    cursorAX: lastCursorAX,
                    flags: lastFlags,
                    wasCancelled: false
                )
                onDragUpdate?(snapshot)
            }

        case .flagsChanged:
            lastFlags = currentLiveFlags(fallback: event.flags)
            if isMouseDown, isDraggingWindow, !cancelledForCurrentDrag,
               let window = candidateWindow, let initialFrame = initialWindowFrame {
                let snapshot = DragSnapshot(
                    window: window,
                    initialFrame: initialFrame,
                    cursorAX: lastCursorAX,
                    flags: lastFlags,
                    wasCancelled: false
                )
                onDragUpdate?(snapshot)
            }

        case .keyDown:
            // Pressing Escape (keyCode 53) while dragging cancels snapping for the rest of this drag
            if isMouseDown, isDraggingWindow,
               event.getIntegerValueField(.keyboardEventKeycode) == 53 {
                cancelledForCurrentDrag = true
                onDragCancelled?()
            }

        case .leftMouseUp:
            if isDraggingWindow, let window = candidateWindow, let initialFrame = initialWindowFrame {
                let liveFlags = currentLiveFlags(fallback: event.flags)
                let snapshot = DragSnapshot(
                    window: window,
                    initialFrame: initialFrame,
                    cursorAX: event.location,
                    flags: liveFlags,
                    wasCancelled: cancelledForCurrentDrag
                )
                onDragEnd?(snapshot)
            } else if isMouseDown {
                onDragCancelled?()
            }
            resetDragState()

        default:
            break
        }
    }

    /// Reads the live hardware/session modifier state directly so releasing Shift right before
    /// mouse-up is always reflected immediately without stale event-queue races.
    private func currentLiveFlags(fallback: CGEventFlags) -> CGEventFlags {
        let sessionFlags = CGEventSource.flagsState(.combinedSessionState)
        return sessionFlags.rawValue == 0 ? fallback : sessionFlags
    }

    private func captureCandidateWindow() {
        let excluded = excludedBundleIDsProvider()
        guard let focused = accessibility.focusedStandardWindow(excluding: excluded) else {
            candidateWindow = nil
            initialWindowFrame = nil
            return
        }
        candidateWindow = focused
        initialWindowFrame = focused.info.frameAX
    }

    private func resetDragState() {
        isMouseDown = false
        isDraggingWindow = false
        cancelledForCurrentDrag = false
        candidateWindow = nil
        initialWindowFrame = nil
    }
}

extension CGEventFlags {
    func matches(trigger: TriggerModifier) -> Bool {
        switch trigger {
        case .shift: return contains(.maskShift)
        case .option: return contains(.maskAlternate)
        case .control: return contains(.maskControl)
        case .command: return contains(.maskCommand)
        case .always: return true
        }
    }

    func matches(multiZone: MultiZoneModifier) -> Bool {
        switch multiZone {
        case .option: return contains(.maskAlternate)
        case .control: return contains(.maskControl)
        case .command: return contains(.maskCommand)
        }
    }
}
