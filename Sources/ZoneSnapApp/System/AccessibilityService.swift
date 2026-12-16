import AppKit
import ApplicationServices
import CoreGraphics
import Foundation
import ZoneSnapCore

/// A live macOS window paired with its underlying Accessibility handle.
struct LiveWindowHandle {
    let info: LiveWindowInfo
    let element: AXUIElement
}

/// Encapsulates macOS Accessibility (`AXUIElement`) queries and reliable cross-display window placement.
final class AccessibilityService {
    static let enhancedUIAttribute = "AXEnhancedUserInterface" as CFString
    static let fullScreenAttribute = "AXFullScreen" as CFString

    // MARK: - Permissions

    func isTrusted() -> Bool {
        AXIsProcessTrusted()
    }

    @discardableResult
    func requestPermissionPrompt() -> Bool {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Window Discovery

    /// Lists all visible, standard, resizable windows across running regular applications.
    func listStandardWindows(excluding excludedBundleIDs: Set<String>) -> [LiveWindowHandle] {
        guard isTrusted() else { return [] }

        var results: [LiveWindowHandle] = []
        for app in NSWorkspace.shared.runningApplications {
            guard app.activationPolicy == .regular,
                  !app.isTerminated,
                  !app.isHidden,
                  let bundleID = app.bundleIdentifier,
                  !excludedBundleIDs.contains(bundleID) else {
                continue
            }
            results.append(contentsOf: standardWindows(for: app))
        }
        return results
    }

    func standardWindows(for app: NSRunningApplication) -> [LiveWindowHandle] {
        guard isTrusted(),
              let bundleID = app.bundleIdentifier else {
            return []
        }

        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        guard let rawWindows = copyAttribute(kAXWindowsAttribute as CFString, from: appElement) as? [AXUIElement] else {
            return []
        }

        let appName = app.localizedName ?? bundleID
        var handles: [LiveWindowHandle] = []
        var standardIndex = 0

        for winElement in rawWindows {
            guard let info = buildWindowInfo(
                element: winElement,
                pid: app.processIdentifier,
                bundleID: bundleID,
                appName: appName,
                windowIndex: standardIndex
            ) else {
                continue
            }
            handles.append(LiveWindowHandle(info: info, element: winElement))
            standardIndex += 1
        }

        return handles
    }

    /// Returns the frontmost focused standard window of the currently active application.
    func focusedStandardWindow(excluding excludedBundleIDs: Set<String>) -> LiveWindowHandle? {
        guard isTrusted(),
              let frontApp = NSWorkspace.shared.frontmostApplication,
              frontApp.activationPolicy == .regular,
              let bundleID = frontApp.bundleIdentifier,
              !excludedBundleIDs.contains(bundleID) else {
            return nil
        }

        let appElement = AXUIElementCreateApplication(frontApp.processIdentifier)
        let focusedRaw = copyAttribute(kAXFocusedWindowAttribute as CFString, from: appElement)
            ?? copyAttribute(kAXMainWindowAttribute as CFString, from: appElement)

        guard let rawElement = focusedRaw,
              CFGetTypeID(rawElement) == AXUIElementGetTypeID() else {
            return standardWindows(for: frontApp).first
        }

        let winElement = unsafeBitCast(rawElement, to: AXUIElement.self)
        let allAppWindows = standardWindows(for: frontApp)
        if let matched = allAppWindows.first(where: { CFEqual($0.element, winElement) }) {
            return matched
        }

        let appName = frontApp.localizedName ?? bundleID
        if let info = buildWindowInfo(
            element: winElement,
            pid: frontApp.processIdentifier,
            bundleID: bundleID,
            appName: appName,
            windowIndex: 0
        ) {
            return LiveWindowHandle(info: info, element: winElement)
        }
        return nil
    }

    func currentFrame(of element: AXUIElement) -> CGRect? {
        guard let pos = copyPoint(kAXPositionAttribute as CFString, from: element),
              let size = copySize(kAXSizeAttribute as CFString, from: element) else {
            return nil
        }
        return CGRect(origin: pos, size: size)
    }

    // MARK: - Window Placement

    /// Moves and resizes a window to `targetFrame` (in top-left AX coordinates) using the
    /// macOS `Size -> Position -> Size` pattern and temporarily disabling `AXEnhancedUserInterface`
    /// to avoid Electron/Chrome cross-DPI offset quirks.
    func setFrame(_ targetFrame: CGRect, for element: AXUIElement) {
        var pid: pid_t = 0
        AXUIElementGetPid(element, &pid)
        let appElement: AXUIElement? = pid > 0 ? AXUIElementCreateApplication(pid) : nil

        let wasEnhancedUI: Bool
        if let appElement,
           let value = copyAttribute(Self.enhancedUIAttribute, from: appElement) as? Bool,
           value {
            wasEnhancedUI = true
            AXUIElementSetAttributeValue(appElement, Self.enhancedUIAttribute, kCFBooleanFalse)
        } else {
            wasEnhancedUI = false
        }

        defer {
            if wasEnhancedUI, let appElement {
                AXUIElementSetAttributeValue(appElement, Self.enhancedUIAttribute, kCFBooleanTrue)
            }
        }

        applySize(targetFrame.size, to: element)
        applyPosition(targetFrame.origin, to: element)
        applySize(targetFrame.size, to: element)

        // Verify and issue a quick correction pass if macOS clamped or shifted across displays
        if let actual = currentFrame(of: element) {
            let posDelta = hypot(actual.origin.x - targetFrame.origin.x, actual.origin.y - targetFrame.origin.y)
            let sizeDelta = hypot(actual.width - targetFrame.width, actual.height - targetFrame.height)
            if posDelta > 6 || sizeDelta > 6 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { [weak self] in
                    self?.applyPosition(targetFrame.origin, to: element)
                    self?.applySize(targetFrame.size, to: element)
                }
            }
        }
    }

    // MARK: - Private AX Helpers

    private func buildWindowInfo(
        element: AXUIElement,
        pid: pid_t,
        bundleID: String,
        appName: String,
        windowIndex: Int
    ) -> LiveWindowInfo? {
        guard let role = copyAttribute(kAXRoleAttribute as CFString, from: element) as? String,
              role == (kAXWindowRole as String) else {
            return nil
        }

        if let subrole = copyAttribute(kAXSubroleAttribute as CFString, from: element) as? String,
           subrole != (kAXStandardWindowSubrole as String) {
            return nil
        }

        if let minimized = copyAttribute(kAXMinimizedAttribute as CFString, from: element) as? Bool,
           minimized {
            return nil
        }

        if let fullScreen = copyAttribute(Self.fullScreenAttribute, from: element) as? Bool,
           fullScreen {
            return nil
        }

        guard isSettable(kAXPositionAttribute as CFString, on: element),
              isSettable(kAXSizeAttribute as CFString, on: element),
              let frame = currentFrame(of: element),
              frame.width >= 100,
              frame.height >= 80 else {
            return nil
        }

        let title = (copyAttribute(kAXTitleAttribute as CFString, from: element) as? String) ?? ""
        return LiveWindowInfo(
            pid: pid,
            bundleIdentifier: bundleID,
            appName: appName,
            title: title,
            windowIndex: windowIndex,
            frameAX: frame
        )
    }

    private func copyAttribute(_ attribute: CFString, from element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, attribute, &value)
        guard status == .success else { return nil }
        return value
    }

    private func isSettable(_ attribute: CFString, on element: AXUIElement) -> Bool {
        var settable = DarwinBoolean(false)
        let status = AXUIElementIsAttributeSettable(element, attribute, &settable)
        return status == .success && settable.boolValue
    }

    private func copyPoint(_ attribute: CFString, from element: AXUIElement) -> CGPoint? {
        guard let raw = copyAttribute(attribute, from: element),
              CFGetTypeID(raw) == AXValueGetTypeID() else {
            return nil
        }
        let axValue = unsafeBitCast(raw, to: AXValue.self)
        var point = CGPoint.zero
        return AXValueGetValue(axValue, .cgPoint, &point) ? point : nil
    }

    private func copySize(_ attribute: CFString, from element: AXUIElement) -> CGSize? {
        guard let raw = copyAttribute(attribute, from: element),
              CFGetTypeID(raw) == AXValueGetTypeID() else {
            return nil
        }
        let axValue = unsafeBitCast(raw, to: AXValue.self)
        var size = CGSize.zero
        return AXValueGetValue(axValue, .cgSize, &size) ? size : nil
    }

    private func applyPosition(_ point: CGPoint, to element: AXUIElement) {
        var mutablePoint = point
        if let value = AXValueCreate(.cgPoint, &mutablePoint) {
            AXUIElementSetAttributeValue(element, kAXPositionAttribute as CFString, value)
        }
    }

    private func applySize(_ size: CGSize, to element: AXUIElement) {
        var mutableSize = size
        if let value = AXValueCreate(.cgSize, &mutableSize) {
            AXUIElementSetAttributeValue(element, kAXSizeAttribute as CFString, value)
        }
    }
}
