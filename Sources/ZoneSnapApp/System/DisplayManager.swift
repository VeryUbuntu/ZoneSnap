import AppKit
import CoreGraphics
import Foundation
import ZoneSnapCore

/// Tracks connected displays, computes stable hardware UUIDs and topology fingerprints,
/// and notifies listeners (debounced) when monitors are plugged or unplugged.
@MainActor
final class DisplayManager: ObservableObject {
    @Published private(set) var displays: [DisplayDescriptor] = []
    @Published private(set) var topologyKey: String = ""

    var onDisplaysChanged: (([DisplayDescriptor], String) -> Void)?

    private var screenObserver: NSObjectProtocol?
    private var debounceWorkItem: DispatchWorkItem?

    init() {
        refreshDisplays(notify: false)
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.scheduleRefresh()
            }
        }
    }

    deinit {
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
    }

    func refreshDisplays(notify: Bool = true) {
        let screens = NSScreen.screens
        guard let primary = screens.first else {
            displays = []
            topologyKey = ""
            return
        }

        let primaryHeight = primary.frame.height
        let primaryDisplayID = CGMainDisplayID()

        let mapped: [DisplayDescriptor] = screens.enumerated().map { idx, screen in
            let displayID = Self.displayID(for: screen)
            let uuid = Self.displayUUID(for: displayID)
            let name = screen.localizedName.isEmpty ? "Display \(idx + 1)" : screen.localizedName
            return DisplayDescriptor(
                displayID: displayID,
                uuid: uuid,
                name: name,
                frameAppKit: screen.frame,
                visibleFrameAppKit: screen.visibleFrame,
                primaryScreenHeight: primaryHeight,
                isPrimary: displayID == primaryDisplayID
            )
        }

        let newTopology = CoordinateConverter.topologyKey(for: mapped)
        displays = mapped
        topologyKey = newTopology

        if notify {
            onDisplaysChanged?(mapped, newTopology)
        }
    }

    func screen(for display: DisplayDescriptor) -> NSScreen? {
        NSScreen.screens.first { Self.displayID(for: $0) == display.displayID }
    }

    func display(containingAXPoint point: CGPoint) -> DisplayDescriptor? {
        displays.first { $0.contains(axPoint: point) }
    }

    private func scheduleRefresh() {
        debounceWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.refreshDisplays(notify: true)
        }
        debounceWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45, execute: work)
    }

    private static func displayID(for screen: NSScreen) -> CGDirectDisplayID {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        if let number = screen.deviceDescription[key] as? NSNumber {
            return CGDirectDisplayID(number.uint32Value)
        }
        return CGMainDisplayID()
    }

    private static func displayUUID(for displayID: CGDirectDisplayID) -> String {
        if let cfUUID = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue(),
           let cfString = CFUUIDCreateString(kCFAllocatorDefault, cfUUID) {
            return cfString as String
        }
        return "display-\(displayID)"
    }
}
