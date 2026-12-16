import AppKit
import SwiftUI
import ZoneSnapCore

@MainActor
final class OverlayScreenState: ObservableObject {
    @Published var layout: ZoneLayout
    @Published var highlightedZoneIDs: Set<UUID> = []
    @Published var reservedAppsByZoneID: [UUID: [String]] = [:]
    @Published var showReservedBadges: Bool = true
    @Published var multiZoneHint: String = ""
    @Published var isMultiZoneMode: Bool = false
    @Published var language: AppLanguage = .system

    init(layout: ZoneLayout) {
        self.layout = layout
    }
}

/// Manages one transparent, click-through overlay NSPanel per connected display
/// shown while the user drags a window with the trigger modifier held.
@MainActor
final class ZoneOverlayController {
    private var panels: [String: NSPanel] = [:]
    private var states: [String: OverlayScreenState] = [:]
    private(set) var isVisible = false

    func show(
        displays: [DisplayDescriptor],
        displayManager: DisplayManager,
        layoutProvider: (DisplayDescriptor) -> ZoneLayout,
        reservedAppsProvider: (DisplayDescriptor, ZoneLayout) -> [UUID: [String]],
        showReservedBadges: Bool,
        multiZoneHint: String,
        language: AppLanguage
    ) {
        let activeUUIDs = Set(displays.map(\.uuid))
        // Clean up panels for disconnected displays
        for uuid in panels.keys where !activeUUIDs.contains(uuid) {
            panels[uuid]?.orderOut(nil)
            panels.removeValue(forKey: uuid)
            states.removeValue(forKey: uuid)
        }

        for display in displays {
            guard let screen = displayManager.screen(for: display) else { continue }
            let layout = layoutProvider(display)
            let reserved = reservedAppsProvider(display, layout)

            let screenState: OverlayScreenState
            if let existingState = states[display.uuid] {
                existingState.layout = layout
                existingState.reservedAppsByZoneID = reserved
                existingState.showReservedBadges = showReservedBadges
                existingState.multiZoneHint = multiZoneHint
                existingState.language = language
                existingState.highlightedZoneIDs = []
                existingState.isMultiZoneMode = false
                screenState = existingState
            } else {
                screenState = OverlayScreenState(layout: layout)
                screenState.reservedAppsByZoneID = reserved
                screenState.showReservedBadges = showReservedBadges
                screenState.multiZoneHint = multiZoneHint
                screenState.language = language
                states[display.uuid] = screenState
            }

            let panel: NSPanel
            if let existingPanel = panels[display.uuid] {
                panel = existingPanel
            } else {
                let p = NSPanel(
                    contentRect: screen.visibleFrame,
                    styleMask: [.borderless, .nonactivatingPanel],
                    backing: .buffered,
                    defer: false
                )
                p.level = .floating
                p.backgroundColor = .clear
                p.isOpaque = false
                p.hasShadow = false
                p.ignoresMouseEvents = true
                p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
                p.contentView = NSHostingView(rootView: ZoneOverlayCanvasView(state: screenState))
                panels[display.uuid] = p
                panel = p
            }

            panel.setFrame(screen.visibleFrame, display: true)
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.10
                panel.animator().alphaValue = 1
            }
        }

        isVisible = true
    }

    func updateHighlight(
        activeDisplayUUID: String?,
        highlightedZoneIDs: Set<UUID>,
        isMultiZoneMode: Bool
    ) {
        for (uuid, state) in states {
            if uuid == activeDisplayUUID {
                state.highlightedZoneIDs = highlightedZoneIDs
                state.isMultiZoneMode = isMultiZoneMode
            } else {
                state.highlightedZoneIDs = []
                state.isMultiZoneMode = false
            }
        }
    }

    func hide() {
        guard isVisible else { return }
        isVisible = false
        for (_, state) in states {
            state.highlightedZoneIDs = []
            state.isMultiZoneMode = false
        }
        for (_, panel) in panels {
            panel.orderOut(nil)
        }
    }
}

private struct ZoneOverlayCanvasView: View {
    @ObservedObject var state: OverlayScreenState

    var body: some View {
        GeometryReader { geo in
            let container = CGRect(origin: .zero, size: geo.size)
            let highlightedZones = state.layout.zones.filter { state.highlightedZoneIDs.contains($0.id) }
            let mergedRect = highlightedZones.count > 1 ? Zone.mergedRect(for: highlightedZones) : nil

            ZStack(alignment: .topLeading) {
                Color.black.opacity(0.08)

                // Individual zones
                ForEach(state.layout.zones) { zone in
                    let rect = zone.rect.toScreenRect(
                        in: container,
                        gap: state.layout.gap,
                        outerPadding: state.layout.outerPadding
                    )
                    let isHighlighted = state.highlightedZoneIDs.contains(zone.id)
                    let reserved = state.reservedAppsByZoneID[zone.id] ?? []

                    ZoneTileView(
                        zone: zone,
                        isHighlighted: isHighlighted,
                        isPartOfMerge: mergedRect != nil && isHighlighted,
                        reservedApps: state.showReservedBadges ? reserved : []
                    )
                    .frame(width: rect.width, height: rect.height)
                    .position(x: rect.midX, y: rect.midY)
                }

                // Merged bounding box preview when spanning multiple zones
                if let mergedRect {
                    let screenRect = mergedRect.toScreenRect(
                        in: container,
                        gap: state.layout.gap,
                        outerPadding: state.layout.outerPadding
                    )
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.accentColor.opacity(0.22))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(Color.accentColor, lineWidth: 3)
                        )
                        .overlay(
                            Text(L10n(state.language).overlayMergedTitle(indices: highlightedZones.map(\.index)))
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Color.accentColor.opacity(0.9), in: Capsule())
                        )
                        .frame(width: screenRect.width, height: screenRect.height)
                        .position(x: screenRect.midX, y: screenRect.midY)
                        .animation(.easeOut(duration: 0.1), value: screenRect)
                }

                // Bottom hint pill
                if !state.multiZoneHint.isEmpty {
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            HStack(spacing: 8) {
                                Image(systemName: state.isMultiZoneMode ? "rectangle.on.rectangle.angled" : "square.grid.2x2")
                                    .font(.system(size: 12, weight: .semibold))
                                Text(state.multiZoneHint)
                                    .font(.system(size: 12, weight: .medium))
                            }
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(Color.black.opacity(0.72), in: Capsule())
                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
                            .padding(.bottom, 18)
                            Spacer()
                        }
                    }
                }
            }
        }
        .ignoresSafeArea()
    }
}

private struct ZoneTileView: View {
    let zone: Zone
    let isHighlighted: Bool
    let isPartOfMerge: Bool
    let reservedApps: [String]

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(
                    isHighlighted
                        ? Color.accentColor.opacity(isPartOfMerge ? 0.14 : 0.28)
                        : Color.black.opacity(0.32)
                )
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(
                            isHighlighted ? Color.accentColor : Color.white.opacity(0.35),
                            lineWidth: isHighlighted ? 3 : 1.5
                        )
                )

            VStack(spacing: 6) {
                Text("\(zone.index)")
                    .font(.system(size: 38, weight: .bold, design: .rounded))
                    .foregroundStyle(isHighlighted ? Color.white : Color.white.opacity(0.88))

                if let name = zone.name, !name.isEmpty {
                    Text(name)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(0.9))
                }

                if !reservedApps.isEmpty {
                    HStack(spacing: 4) {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 9))
                        Text(reservedApps.prefix(2).joined(separator: ", "))
                            .lineLimit(1)
                            .font(.system(size: 11, weight: .medium))
                    }
                    .foregroundStyle(Color.white.opacity(0.92))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.black.opacity(0.45), in: Capsule())
                }
            }
            .padding(12)
        }
        .animation(.easeOut(duration: 0.08), value: isHighlighted)
    }
}
