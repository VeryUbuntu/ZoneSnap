import AppKit
import SwiftUI
import ZoneSnapCore

/// Borderless overlay window that still accepts keyboard focus, text input, and mouse drag events.
private final class KeyableEditorWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// Full-screen-area interactive FancyZones-style visual layout editor.
@MainActor
final class LayoutEditorWindowController {
    private var window: NSWindow?
    private let coordinator: ZoneSnapCoordinator

    init(coordinator: ZoneSnapCoordinator) {
        self.coordinator = coordinator
    }

    func open(for display: DisplayDescriptor? = nil) {
        let displays = coordinator.displayManager.displays
        let targetDisplay = display ?? displays.first
        guard let targetDisplay,
              let screen = coordinator.displayManager.screen(for: targetDisplay) else {
            return
        }

        close()

        let viewModel = LayoutEditorViewModel(
            coordinator: coordinator,
            initialDisplay: targetDisplay
        )

        let rootView = LayoutEditorView(
            viewModel: viewModel,
            onSwitchScreen: { [weak self] nextDisplay in
                self?.reposition(to: nextDisplay)
            },
            onClose: { [weak self] in
                self?.close()
            }
        )

        let editorWindow = KeyableEditorWindow(
            contentRect: screen.visibleFrame,
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        editorWindow.level = .floating
        editorWindow.backgroundColor = .clear
        editorWindow.isOpaque = false
        editorWindow.hasShadow = false
        editorWindow.acceptsMouseMovedEvents = true
        editorWindow.contentView = NSHostingView(rootView: rootView)
        editorWindow.setFrame(screen.visibleFrame, display: true)

        NSApp.activate(ignoringOtherApps: true)
        editorWindow.makeKeyAndOrderFront(nil)
        self.window = editorWindow
    }

    func close() {
        window?.orderOut(nil)
        window = nil
    }

    private func reposition(to display: DisplayDescriptor) {
        guard let window,
              let screen = coordinator.displayManager.screen(for: display) else {
            return
        }
        window.setFrame(screen.visibleFrame, display: true, animate: true)
    }
}

enum ZoneResizeEdge {
    case move
    case left, right, top, bottom
    case topLeft, topRight, bottomLeft, bottomRight
}

enum EditorSnapMode: String, CaseIterable, Identifiable {
    case free
    case px10
    case px20
    case px50
    case px100
    case customPx
    case percent5

    var id: String { rawValue }

    func displayName(l10n: L10n) -> String {
        switch self {
        case .free: return l10n.editorSnapFree
        case .px10: return "10 px"
        case .px20: return "20 px"
        case .px50: return "50 px"
        case .px100: return "100 px"
        case .customPx: return l10n.editorSnapCustomPx
        case .percent5: return l10n.editorSnapPercent5
        }
    }
}

struct StableDivider: Identifiable {
    let id: Int
    let position: Double
    /// Span along the orthogonal axis so the handle sits neatly on the shared border itself.
    let spanMid: Double
}

@MainActor
final class LayoutEditorViewModel: ObservableObject {
    @Published var selectedDisplay: DisplayDescriptor
    @Published var draftLayout: ZoneLayout
    @Published var selectedZoneID: UUID?
    @Published var availableLayouts: [ZoneLayout]
    @Published var canvasDrawRect: NormalizedRect?
    @Published var snapMode: EditorSnapMode = .free
    @Published var customPixelStepText: String = "40"

    // Exact pixel editor fields synced with the currently selected zone
    @Published var pxXText: String = ""
    @Published var pxYText: String = ""
    @Published var pxWText: String = ""
    @Published var pxHText: String = ""

    // Drag gesture baselines (stored on VM to avoid @State macro dependency and keep gestures rock-solid)
    var zoneDragStartRect: NormalizedRect?
    var activeZoneDragID: UUID?
    var activeDividerIndex: Int?
    var dividerStartLayout: ZoneLayout?
    var dividerStartPosition: Double?
    var currentCanvasSize: CGSize = CGSize(width: 1920, height: 1080)

    let coordinator: ZoneSnapCoordinator

    init(coordinator: ZoneSnapCoordinator, initialDisplay: DisplayDescriptor) {
        self.coordinator = coordinator
        self.selectedDisplay = initialDisplay
        self.availableLayouts = coordinator.store.state.layouts
        let active = coordinator.activeLayout(for: initialDisplay)
        self.draftLayout = active
        self.selectedZoneID = active.zones.first?.id
        self.currentCanvasSize = CGSize(
            width: max(1, initialDisplay.visibleFrameAX.width - active.outerPadding * 2),
            height: max(1, initialDisplay.visibleFrameAX.height - active.outerPadding * 2)
        )
        syncPixelFieldsFromSelection()
    }

    var l10n: L10n { coordinator.l10n }

    var displays: [DisplayDescriptor] {
        coordinator.displayManager.displays
    }

    var selectedZone: Zone? {
        guard let selectedZoneID else { return nil }
        return draftLayout.zones.first { $0.id == selectedZoneID }
    }

    var usableCanvasSize: CGSize {
        let insetW = max(1, selectedDisplay.visibleFrameAX.width - draftLayout.outerPadding * 2)
        let insetH = max(1, selectedDisplay.visibleFrameAX.height - draftLayout.outerPadding * 2)
        return CGSize(width: insetW, height: insetH)
    }

    func selectZone(_ id: UUID?) {
        selectedZoneID = id
        syncPixelFieldsFromSelection()
    }

    func syncPixelFieldsFromSelection() {
        guard let zone = selectedZone else {
            pxXText = ""
            pxYText = ""
            pxWText = ""
            pxHText = ""
            return
        }
        let canvas = usableCanvasSize
        pxXText = "\(Int((zone.rect.x * Double(canvas.width)).rounded()))"
        pxYText = "\(Int((zone.rect.y * Double(canvas.height)).rounded()))"
        pxWText = "\(Int((zone.rect.width * Double(canvas.width)).rounded()))"
        pxHText = "\(Int((zone.rect.height * Double(canvas.height)).rounded()))"
    }

    func applyPixelFieldsToSelectedZone() {
        guard let zoneID = selectedZoneID,
              let idx = draftLayout.zones.firstIndex(where: { $0.id == zoneID }) else {
            return
        }
        let canvas = usableCanvasSize
        guard canvas.width > 1, canvas.height > 1 else { return }

        let current = draftLayout.zones[idx].rect
        let pxX = Double(pxXText.trimmingCharacters(in: .whitespaces)) ?? (current.x * Double(canvas.width))
        let pxY = Double(pxYText.trimmingCharacters(in: .whitespaces)) ?? (current.y * Double(canvas.height))
        let pxW = Double(pxWText.trimmingCharacters(in: .whitespaces)) ?? (current.width * Double(canvas.width))
        let pxH = Double(pxHText.trimmingCharacters(in: .whitespaces)) ?? (current.height * Double(canvas.height))

        let clampedW = min(max(pxW, 120), Double(canvas.width))
        let clampedH = min(max(pxH, 100), Double(canvas.height))
        let clampedX = min(max(pxX, 0), Double(canvas.width) - clampedW)
        let clampedY = min(max(pxY, 0), Double(canvas.height) - clampedH)

        ensureEditableDraft()
        draftLayout.zones[idx].rect = NormalizedRect(
            x: clampedX / Double(canvas.width),
            y: clampedY / Double(canvas.height),
            width: clampedW / Double(canvas.width),
            height: clampedH / Double(canvas.height)
        ).clamped()
        draftLayout.zones = GridSplitter.reindex(draftLayout.zones)
        syncPixelFieldsFromSelection()
    }

    func selectDisplay(_ display: DisplayDescriptor) {
        selectedDisplay = display
        let active = coordinator.activeLayout(for: display)
        draftLayout = active
        selectedZoneID = active.zones.first?.id
        syncPixelFieldsFromSelection()
    }

    func selectPresetOrLayout(_ layout: ZoneLayout) {
        draftLayout = layout
        selectedZoneID = layout.zones.first?.id
        syncPixelFieldsFromSelection()
    }

    func createNewBlankSingleZoneLayout() {
        let count = availableLayouts.filter { !$0.isBuiltIn }.count + 1
        let custom = ZoneLayout(
            id: UUID(),
            name: l10n.editorDefaultCustomName(count),
            zones: [
                Zone(index: 1, rect: NormalizedRect(x: 0, y: 0, width: 1.0, height: 1.0))
            ],
            gap: draftLayout.gap,
            outerPadding: draftLayout.outerPadding,
            isBuiltIn: false
        )
        draftLayout = custom
        selectedZoneID = custom.zones.first?.id
        syncPixelFieldsFromSelection()
    }

    func createFreeformCanvasLayout() {
        let count = availableLayouts.filter { !$0.isBuiltIn }.count + 1
        let custom = ZoneLayout(
            id: UUID(),
            name: l10n.editorDefaultFreeformName(count),
            zones: [
                Zone(index: 1, name: l10n.pick("区域 1", "Zone 1"), rect: NormalizedRect(x: 0.05, y: 0.05, width: 0.44, height: 0.90))
            ],
            gap: draftLayout.gap,
            outerPadding: draftLayout.outerPadding,
            isBuiltIn: false
        )
        draftLayout = custom
        selectedZoneID = custom.zones.first?.id
        syncPixelFieldsFromSelection()
    }

    func ensureEditableDraft() {
        if draftLayout.isBuiltIn {
            let localizedBase = l10n.layoutDisplayName(draftLayout)
            draftLayout.id = UUID()
            draftLayout.name = l10n.editorCustomCopyName(localizedBase)
            draftLayout.isBuiltIn = false
        }
    }

    func splitVertically(zoneID: UUID) {
        ensureEditableDraft()
        draftLayout = GridSplitter.splitVertically(layout: draftLayout, zoneID: zoneID)
        selectZone(zoneID)
    }

    func splitHorizontally(zoneID: UUID) {
        ensureEditableDraft()
        draftLayout = GridSplitter.splitHorizontally(layout: draftLayout, zoneID: zoneID)
        selectZone(zoneID)
    }

    func duplicateZone(zoneID: UUID) {
        guard let original = draftLayout.zones.first(where: { $0.id == zoneID }) else { return }
        ensureEditableDraft()
        let offsetRect = NormalizedRect(
            x: min(original.rect.x + 0.04, max(0, 1.0 - original.rect.width)),
            y: min(original.rect.y + 0.04, max(0, 1.0 - original.rect.height)),
            width: original.rect.width,
            height: original.rect.height
        ).clamped()
        draftLayout = GridSplitter.addZone(layout: draftLayout, rect: offsetRect)
        selectZone(draftLayout.zones.last?.id)
    }

    func deleteZone(zoneID: UUID) {
        guard draftLayout.zones.count > 1 else { return }
        ensureEditableDraft()
        draftLayout = GridSplitter.deleteZone(layout: draftLayout, zoneID: zoneID)
        if selectedZoneID == zoneID || !draftLayout.zones.contains(where: { $0.id == selectedZoneID }) {
            selectZone(draftLayout.zones.first?.id)
        } else {
            syncPixelFieldsFromSelection()
        }
    }

    func addZone(rect: NormalizedRect = NormalizedRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5)) {
        ensureEditableDraft()
        draftLayout = GridSplitter.addZone(layout: draftLayout, rect: rect)
        selectZone(draftLayout.zones.last?.id)
    }

    func setZoneName(_ name: String, for zoneID: UUID) {
        ensureEditableDraft()
        guard let idx = draftLayout.zones.firstIndex(where: { $0.id == zoneID }) else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        draftLayout.zones[idx].name = trimmed.isEmpty ? nil : trimmed
    }

    // MARK: - Quantization (Free 1px / Pixel Step / 5% Grid)

    func quantize(_ normalized: Double, axisPixels: Double) -> Double {
        guard axisPixels > 1 else { return normalized }
        switch snapMode {
        case .free:
            return (normalized * axisPixels).rounded() / axisPixels
        case .px10:
            return ((normalized * axisPixels) / 10.0).rounded() * 10.0 / axisPixels
        case .px20:
            return ((normalized * axisPixels) / 20.0).rounded() * 20.0 / axisPixels
        case .px50:
            return ((normalized * axisPixels) / 50.0).rounded() * 50.0 / axisPixels
        case .px100:
            return ((normalized * axisPixels) / 100.0).rounded() * 100.0 / axisPixels
        case .customPx:
            let step = max(1.0, Double(customPixelStepText.trimmingCharacters(in: .whitespaces)) ?? 1.0)
            return ((normalized * axisPixels) / step).rounded() * step / axisPixels
        case .percent5:
            return (normalized / 0.05).rounded() * 0.05
        }
    }

    // MARK: - Free Move & Resize of Any Zone

    func applyZoneTransform(
        zoneID: UUID,
        edge: ZoneResizeEdge,
        translation: CGSize,
        canvasSize: CGSize
    ) {
        guard canvasSize.width > 1, canvasSize.height > 1 else { return }
        currentCanvasSize = canvasSize
        ensureEditableDraft()
        selectedZoneID = zoneID

        if activeZoneDragID != zoneID || zoneDragStartRect == nil {
            activeZoneDragID = zoneID
            zoneDragStartRect = draftLayout.zones.first(where: { $0.id == zoneID })?.rect
        }
        guard let start = zoneDragStartRect else { return }

        let cw = Double(canvasSize.width)
        let ch = Double(canvasSize.height)
        let dx = Double(translation.width) / cw
        let dy = Double(translation.height) / ch
        let minNormW = min(0.25, max(0.03, 120.0 / cw))
        let minNormH = min(0.25, max(0.04, 100.0 / ch))

        var newX = start.x
        var newY = start.y
        var newW = start.width
        var newH = start.height

        switch edge {
        case .move:
            newX = min(max(quantize(start.x + dx, axisPixels: cw), 0), max(0, 1.0 - start.width))
            newY = min(max(quantize(start.y + dy, axisPixels: ch), 0), max(0, 1.0 - start.height))

        case .left:
            let right = start.maxX
            let proposedX = min(max(quantize(start.x + dx, axisPixels: cw), 0), right - minNormW)
            newX = proposedX
            newW = right - proposedX

        case .right:
            let proposedMaxX = min(max(quantize(start.maxX + dx, axisPixels: cw), start.minX + minNormW), 1.0)
            newW = proposedMaxX - start.minX

        case .top:
            let bottom = start.maxY
            let proposedY = min(max(quantize(start.y + dy, axisPixels: ch), 0), bottom - minNormH)
            newY = proposedY
            newH = bottom - proposedY

        case .bottom:
            let proposedMaxY = min(max(quantize(start.maxY + dy, axisPixels: ch), start.minY + minNormH), 1.0)
            newH = proposedMaxY - start.minY

        case .topLeft:
            let right = start.maxX
            let bottom = start.maxY
            newX = min(max(quantize(start.x + dx, axisPixels: cw), 0), right - minNormW)
            newW = right - newX
            newY = min(max(quantize(start.y + dy, axisPixels: ch), 0), bottom - minNormH)
            newH = bottom - newY

        case .topRight:
            let bottom = start.maxY
            let proposedMaxX = min(max(quantize(start.maxX + dx, axisPixels: cw), start.minX + minNormW), 1.0)
            newW = proposedMaxX - start.minX
            newY = min(max(quantize(start.y + dy, axisPixels: ch), 0), bottom - minNormH)
            newH = bottom - newY

        case .bottomLeft:
            let right = start.maxX
            newX = min(max(quantize(start.x + dx, axisPixels: cw), 0), right - minNormW)
            newW = right - newX
            let proposedMaxY = min(max(quantize(start.maxY + dy, axisPixels: ch), start.minY + minNormH), 1.0)
            newH = proposedMaxY - start.minY

        case .bottomRight:
            let proposedMaxX = min(max(quantize(start.maxX + dx, axisPixels: cw), start.minX + minNormW), 1.0)
            let proposedMaxY = min(max(quantize(start.maxY + dy, axisPixels: ch), start.minY + minNormH), 1.0)
            newW = proposedMaxX - start.minX
            newH = proposedMaxY - start.minY
        }

        if let idx = draftLayout.zones.firstIndex(where: { $0.id == zoneID }) {
            draftLayout.zones[idx].rect = NormalizedRect(x: newX, y: newY, width: newW, height: newH).clamped()
            syncPixelFieldsFromSelection()
        }
    }

    func endZoneTransform() {
        activeZoneDragID = nil
        zoneDragStartRect = nil
        draftLayout.zones = GridSplitter.reindex(draftLayout.zones)
        syncPixelFieldsFromSelection()
    }

    // MARK: - Stable Linked Shared-Divider Resizing

    func dragVerticalDivider(index: Int, initialPosition: Double, newNormX: Double, canvasWidth: Double) {
        ensureEditableDraft()
        if activeDividerIndex != index || dividerStartLayout == nil {
            activeDividerIndex = index
            dividerStartLayout = draftLayout
            dividerStartPosition = initialPosition
        }
        guard let baseLayout = dividerStartLayout, let originX = dividerStartPosition else { return }
        let quantized = quantize(newNormX, axisPixels: canvasWidth)
        draftLayout = GridSplitter.moveSharedVerticalEdge(layout: baseLayout, from: originX, to: quantized)
        syncPixelFieldsFromSelection()
    }

    func dragHorizontalDivider(index: Int, initialPosition: Double, newNormY: Double, canvasHeight: Double) {
        ensureEditableDraft()
        if activeDividerIndex != index || dividerStartLayout == nil {
            activeDividerIndex = index
            dividerStartLayout = draftLayout
            dividerStartPosition = initialPosition
        }
        guard let baseLayout = dividerStartLayout, let originY = dividerStartPosition else { return }
        let quantized = quantize(newNormY, axisPixels: canvasHeight)
        draftLayout = GridSplitter.moveSharedHorizontalEdge(layout: baseLayout, from: originY, to: quantized)
        syncPixelFieldsFromSelection()
    }

    func endDividerDrag() {
        activeDividerIndex = nil
        dividerStartLayout = nil
        dividerStartPosition = nil
    }

    // MARK: - Draw New Zone on Blank Canvas

    func updateCanvasDraw(startNorm: CGPoint, currentNorm: CGPoint, canvasSize: CGSize) {
        let cw = Double(max(1, canvasSize.width))
        let ch = Double(max(1, canvasSize.height))
        let x1 = min(max(quantize(Double(startNorm.x), axisPixels: cw), 0), 1)
        let y1 = min(max(quantize(Double(startNorm.y), axisPixels: ch), 0), 1)
        let x2 = min(max(quantize(Double(currentNorm.x), axisPixels: cw), 0), 1)
        let y2 = min(max(quantize(Double(currentNorm.y), axisPixels: ch), 0), 1)

        canvasDrawRect = NormalizedRect(
            x: min(x1, x2),
            y: min(y1, y2),
            width: abs(x2 - x1),
            height: abs(y2 - y1)
        )
    }

    func finishCanvasDraw() {
        if let drawn = canvasDrawRect, drawn.width >= 0.04, drawn.height >= 0.05 {
            addZone(rect: drawn)
        }
        canvasDrawRect = nil
    }

    func deleteCurrentCustomLayout() {
        guard !draftLayout.isBuiltIn else { return }
        let targetID = draftLayout.id
        coordinator.store.deleteCustomLayout(id: targetID)
        availableLayouts = coordinator.store.state.layouts
        draftLayout = LayoutPresets.twoColumns()
        selectZone(draftLayout.zones.first?.id)
    }

    func saveAndApply() {
        draftLayout.zones = GridSplitter.reindex(draftLayout.zones)
        coordinator.store.upsertLayout(draftLayout)
        coordinator.setActiveLayout(draftLayout.id, for: selectedDisplay)
        availableLayouts = coordinator.store.state.layouts
        coordinator.toastHUD.show(
            icon: "checkmark.circle.fill",
            title: l10n.toastLayoutAppliedTitle,
            subtitle: "\(l10n.layoutDisplayName(draftLayout)) → \(selectedDisplay.name)"
        )
    }

    /// Unique shared interior vertical dividers with compact centered handles so they never block zone buttons.
    var sharedVerticalDividers: [StableDivider] {
        var found: [(pos: Double, spanMid: Double)] = []
        for zone in draftLayout.zones {
            for edge in [zone.rect.minX, zone.rect.maxX] where edge > 0.03 && edge < 0.97 {
                let leftZones = draftLayout.zones.filter { abs($0.rect.maxX - edge) < 0.012 }
                let rightZones = draftLayout.zones.filter { abs($0.rect.minX - edge) < 0.012 }
                if !leftZones.isEmpty && !rightZones.isEmpty && !found.contains(where: { abs($0.pos - edge) < 0.012 }) {
                    let allTouching = leftZones + rightZones
                    let minY = allTouching.map(\.rect.minY).min() ?? 0
                    let maxY = allTouching.map(\.rect.maxY).max() ?? 1
                    found.append((edge, (minY + maxY) * 0.5))
                }
            }
        }
        return found.sorted { $0.pos < $1.pos }.enumerated().map {
            StableDivider(id: $0.offset, position: $0.element.pos, spanMid: $0.element.spanMid)
        }
    }

    /// Unique shared interior horizontal dividers with compact centered handles.
    var sharedHorizontalDividers: [StableDivider] {
        var found: [(pos: Double, spanMid: Double)] = []
        for zone in draftLayout.zones {
            for edge in [zone.rect.minY, zone.rect.maxY] where edge > 0.03 && edge < 0.97 {
                let topZones = draftLayout.zones.filter { abs($0.rect.maxY - edge) < 0.012 }
                let bottomZones = draftLayout.zones.filter { abs($0.rect.minY - edge) < 0.012 }
                if !topZones.isEmpty && !bottomZones.isEmpty && !found.contains(where: { abs($0.pos - edge) < 0.012 }) {
                    let allTouching = topZones + bottomZones
                    let minX = allTouching.map(\.rect.minX).min() ?? 0
                    let maxX = allTouching.map(\.rect.maxX).max() ?? 1
                    found.append((edge, (minX + maxX) * 0.5))
                }
            }
        }
        return found.sorted { $0.pos < $1.pos }.enumerated().map {
            StableDivider(id: $0.offset, position: $0.element.pos, spanMid: $0.element.spanMid)
        }
    }
}

private struct LayoutEditorView: View {
    @ObservedObject var viewModel: LayoutEditorViewModel
    let onSwitchScreen: (DisplayDescriptor) -> Void
    let onClose: () -> Void

    var body: some View {
        ZStack(alignment: .top) {
            GeometryReader { geo in
                let container = CGRect(origin: .zero, size: geo.size)
                let insetRect = container.insetBy(
                    dx: viewModel.draftLayout.outerPadding,
                    dy: viewModel.draftLayout.outerPadding
                )

                ZStack(alignment: .topLeading) {
                    // Background canvas — drag on empty space to draw a brand new custom zone
                    Color.black.opacity(0.48)
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 12, coordinateSpace: .named("editorCanvas"))
                                .onChanged { value in
                                    let startNorm = CGPoint(
                                        x: (value.startLocation.x - insetRect.origin.x) / max(1, insetRect.width),
                                        y: (value.startLocation.y - insetRect.origin.y) / max(1, insetRect.height)
                                    )
                                    let curNorm = CGPoint(
                                        x: (value.location.x - insetRect.origin.x) / max(1, insetRect.width),
                                        y: (value.location.y - insetRect.origin.y) / max(1, insetRect.height)
                                    )
                                    viewModel.updateCanvasDraw(
                                        startNorm: startNorm,
                                        currentNorm: curNorm,
                                        canvasSize: insetRect.size
                                    )
                                }
                                .onEnded { _ in
                                    viewModel.finishCanvasDraw()
                                }
                        )

                    // Render freely movable & resizable zones using .offset (strictly keeps exact card hitbox)
                    ForEach(viewModel.draftLayout.zones) { zone in
                        let rect = zone.rect.toScreenRect(
                            in: container,
                            gap: viewModel.draftLayout.gap,
                            outerPadding: viewModel.draftLayout.outerPadding
                        )
                        EditableZoneCard(
                            zone: zone,
                            pixelSize: CGSize(
                                width: (zone.rect.width * Double(insetRect.width)).rounded(),
                                height: (zone.rect.height * Double(insetRect.height)).rounded()
                            ),
                            isSelected: viewModel.selectedZoneID == zone.id,
                            canDelete: viewModel.draftLayout.zones.count > 1,
                            l10n: viewModel.l10n,
                            onSelect: { viewModel.selectZone(zone.id) },
                            onSplitV: { viewModel.splitVertically(zoneID: zone.id) },
                            onSplitH: { viewModel.splitHorizontally(zoneID: zone.id) },
                            onDuplicate: { viewModel.duplicateZone(zoneID: zone.id) },
                            onDelete: { viewModel.deleteZone(zoneID: zone.id) },
                            onTransform: { edge, translation in
                                viewModel.applyZoneTransform(
                                    zoneID: zone.id,
                                    edge: edge,
                                    translation: translation,
                                    canvasSize: insetRect.size
                                )
                            },
                            onTransformEnd: { viewModel.endZoneTransform() }
                        )
                        .frame(width: rect.width, height: rect.height)
                        .offset(x: rect.minX, y: rect.minY)
                        .zIndex(viewModel.selectedZoneID == zone.id ? 2 : 1)
                    }

                    // Rubber-band preview when drawing a new zone on blank canvas
                    if let drawn = viewModel.canvasDrawRect, drawn.width > 0.01, drawn.height > 0.01 {
                        let screenRect = drawn.toScreenRect(
                            in: container,
                            gap: viewModel.draftLayout.gap,
                            outerPadding: viewModel.draftLayout.outerPadding
                        )
                        let pxW = Int((drawn.width * Double(insetRect.width)).rounded())
                        let pxH = Int((drawn.height * Double(insetRect.height)).rounded())
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.accentColor.opacity(0.25))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                                    .foregroundStyle(Color.accentColor)
                            )
                            .overlay(
                                Text("\(pxW) × \(pxH) px")
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(Color.accentColor, in: Capsule())
                            )
                            .frame(width: screenRect.width, height: screenRect.height)
                            .offset(x: screenRect.minX, y: screenRect.minY)
                            .allowsHitTesting(false)
                            .zIndex(10)
                    }

                    // Compact shared vertical divider handles — gesture attached BEFORE .offset so hitbox is strictly 28×108!
                    ForEach(viewModel.sharedVerticalDividers) { divider in
                        let handleW: CGFloat = 28
                        let handleH: CGFloat = 108
                        let xPos = insetRect.origin.x + CGFloat(divider.position) * insetRect.width
                        let yPos = insetRect.origin.y + CGFloat(divider.spanMid) * insetRect.height
                        let pxVal = Int((divider.position * Double(insetRect.width)).rounded())
                        VerticalDividerHandle(pixelValue: pxVal, percentage: Int((divider.position * 100).rounded()))
                            .frame(width: handleW, height: handleH)
                            .contentShape(Rectangle())
                            .gesture(
                                DragGesture(coordinateSpace: .named("editorCanvas"))
                                    .onChanged { value in
                                        let newNorm = Double((value.location.x - insetRect.origin.x) / max(1, insetRect.width))
                                        viewModel.dragVerticalDivider(
                                            index: divider.id,
                                            initialPosition: divider.position,
                                            newNormX: newNorm,
                                            canvasWidth: Double(insetRect.width)
                                        )
                                    }
                                    .onEnded { _ in
                                        viewModel.endDividerDrag()
                                    }
                            )
                            .offset(x: xPos - handleW * 0.5, y: yPos - handleH * 0.5)
                            .zIndex(6)
                    }

                    // Compact shared horizontal divider handles — gesture attached BEFORE .offset so hitbox is strictly 112×28!
                    ForEach(viewModel.sharedHorizontalDividers) { divider in
                        let handleW: CGFloat = 112
                        let handleH: CGFloat = 28
                        let xPos = insetRect.origin.x + CGFloat(divider.spanMid) * insetRect.width
                        let yPos = insetRect.origin.y + CGFloat(divider.position) * insetRect.height
                        let pxVal = Int((divider.position * Double(insetRect.height)).rounded())
                        HorizontalDividerHandle(pixelValue: pxVal, percentage: Int((divider.position * 100).rounded()))
                            .frame(width: handleW, height: handleH)
                            .contentShape(Rectangle())
                            .gesture(
                                DragGesture(coordinateSpace: .named("editorCanvas"))
                                    .onChanged { value in
                                        let newNorm = Double((value.location.y - insetRect.origin.y) / max(1, insetRect.height))
                                        viewModel.dragHorizontalDivider(
                                            index: divider.id,
                                            initialPosition: divider.position,
                                            newNormY: newNorm,
                                            canvasHeight: Double(insetRect.height)
                                        )
                                    }
                                    .onEnded { _ in
                                        viewModel.endDividerDrag()
                                    }
                            )
                            .offset(x: xPos - handleW * 0.5, y: yPos - handleH * 0.5)
                            .zIndex(6)
                    }
                }
                .coordinateSpace(name: "editorCanvas")
            }

            // Floating control toolbar
            editorToolbar
                .padding(.top, 14)
                .padding(.horizontal, 18)
                .zIndex(50)
        }
        .ignoresSafeArea()
    }

    private var editorToolbar: some View {
        let l10n = viewModel.l10n
        return VStack(spacing: 10) {
            // Row 1: Display switcher, layout template/name, snap precision, primary actions
            HStack(spacing: 10) {
                Label(l10n.editorTitle, systemImage: "square.grid.2x2.fill")
                    .font(.system(size: 13, weight: .bold))

                if viewModel.displays.count > 1 {
                    Divider().frame(height: 18)
                    Picker("", selection: Binding(
                        get: { viewModel.selectedDisplay.uuid },
                        set: { newUUID in
                            if let d = viewModel.displays.first(where: { $0.uuid == newUUID }) {
                                viewModel.selectDisplay(d)
                                onSwitchScreen(d)
                            }
                        }
                    )) {
                        ForEach(viewModel.displays) { d in
                            Text(d.name).tag(d.uuid)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 150)
                }

                Divider().frame(height: 18)

                Menu {
                    Section(l10n.editorStartFromScratch) {
                        Button(l10n.editorNewBlankGrid) {
                            viewModel.createNewBlankSingleZoneLayout()
                        }
                        Button(l10n.editorNewFreeform) {
                            viewModel.createFreeformCanvasLayout()
                        }
                    }
                    Divider()
                    Section(l10n.editorTemplatesSection) {
                        ForEach(viewModel.availableLayouts) { layout in
                            Button(l10n.layoutDisplayName(layout)) {
                                viewModel.selectPresetOrLayout(layout)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(l10n.layoutDisplayName(viewModel.draftLayout))
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
                }
                .menuStyle(.borderlessButton)

                TextField(l10n.editorLayoutNamePlaceholder, text: Binding(
                    get: { viewModel.draftLayout.isBuiltIn ? l10n.layoutDisplayName(viewModel.draftLayout) : viewModel.draftLayout.name },
                    set: { newValue in
                        viewModel.ensureEditableDraft()
                        viewModel.draftLayout.name = newValue
                    }
                ))
                .textFieldStyle(.roundedBorder)
                .frame(width: 155)

                if !viewModel.draftLayout.isBuiltIn {
                    Button(role: .destructive) {
                        viewModel.deleteCurrentCustomLayout()
                    } label: {
                        Image(systemName: "trash")
                    }
                    .help(l10n.editorDeleteCustomHelp)
                }

                Divider().frame(height: 18)

                // Drag snap precision selector (Free 1px / 10px / 20px / 50px / 100px / Custom px / 5%)
                HStack(spacing: 5) {
                    Text(l10n.editorSnapModeLabel)
                        .font(.system(size: 11, weight: .medium))
                    Picker("", selection: $viewModel.snapMode) {
                        ForEach(EditorSnapMode.allCases) { mode in
                            Text(mode.displayName(l10n: l10n)).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 116)

                    if viewModel.snapMode == .customPx {
                        TextField(l10n.editorPxStepPlaceholder, text: $viewModel.customPixelStepText)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 52)
                        Text("px")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                Button {
                    viewModel.addZone()
                } label: {
                    Label(l10n.editorAddZone, systemImage: "plus.rectangle")
                }

                Button(l10n.commonCancel) {
                    onClose()
                }
                .keyboardShortcut(.cancelAction)

                Button(l10n.editorSaveAndApply) {
                    viewModel.saveAndApply()
                    onClose()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }

            // Row 2: Gap, Padding, and Selected Zone exact pixel & label inspector
            HStack(spacing: 14) {
                HStack(spacing: 5) {
                    Text(l10n.editorGapLabel(Int(viewModel.draftLayout.gap)))
                        .font(.system(size: 11, weight: .medium))
                        .frame(width: 66, alignment: .leading)
                    Slider(value: Binding(
                        get: { viewModel.draftLayout.gap },
                        set: { val in
                            viewModel.ensureEditableDraft()
                            viewModel.draftLayout.gap = val.rounded()
                        }
                    ), in: 0...28, step: 2)
                    .frame(width: 82)
                }

                HStack(spacing: 5) {
                    Text(l10n.editorPaddingLabel(Int(viewModel.draftLayout.outerPadding)))
                        .font(.system(size: 11, weight: .medium))
                        .frame(width: 78, alignment: .leading)
                    Slider(value: Binding(
                        get: { viewModel.draftLayout.outerPadding },
                        set: { val in
                            viewModel.ensureEditableDraft()
                            viewModel.draftLayout.outerPadding = val.rounded()
                            viewModel.syncPixelFieldsFromSelection()
                        }
                    ), in: 0...28, step: 2)
                    .frame(width: 82)
                }

                if let selected = viewModel.selectedZone {
                    Divider().frame(height: 16)

                    HStack(spacing: 5) {
                        Text(l10n.editorZoneLabelTitle(selected.index))
                            .font(.system(size: 11, weight: .medium))
                        TextField(l10n.editorZoneLabelPlaceholder, text: Binding(
                            get: { selected.name ?? "" },
                            set: { viewModel.setZoneName($0, for: selected.id) }
                        ))
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 118)
                    }

                    // Exact pixel coordinate inputs (X, Y, W, H)
                    HStack(spacing: 4) {
                        pxField("X", text: $viewModel.pxXText)
                        pxField("Y", text: $viewModel.pxYText)
                        pxField("W", text: $viewModel.pxWText)
                        pxField("H", text: $viewModel.pxHText)
                        Text("px")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }

                    // Quick split / delete actions for the selected zone right in the toolbar
                    HStack(spacing: 5) {
                        Button {
                            viewModel.splitVertically(zoneID: selected.id)
                        } label: {
                            Label(l10n.editorSplitLR, systemImage: "rectangle.split.2x1")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .buttonStyle(.bordered)

                        Button {
                            viewModel.splitHorizontally(zoneID: selected.id)
                        } label: {
                            Label(l10n.editorSplitTB, systemImage: "rectangle.split.1x2")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .buttonStyle(.bordered)

                        if viewModel.draftLayout.zones.count > 1 {
                            Button(role: .destructive) {
                                viewModel.deleteZone(zoneID: selected.id)
                            } label: {
                                Label(l10n.editorDeleteZoneButton, systemImage: "trash")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .buttonStyle(.bordered)
                            .tint(.red)
                        }
                    }
                }

                Spacer()
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.22), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.28), radius: 18, y: 8)
    }

    private func pxField(_ label: String, text: Binding<String>) -> some View {
        HStack(spacing: 2) {
            Text(label)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(.secondary)
            TextField("", text: text)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 11, design: .monospaced))
                .frame(width: 48)
                .onSubmit {
                    viewModel.applyPixelFieldsToSelectedZone()
                }
        }
    }
}

private struct EditableZoneCard: View {
    let zone: Zone
    let pixelSize: CGSize
    let isSelected: Bool
    let canDelete: Bool
    let l10n: L10n
    let onSelect: () -> Void
    let onSplitV: () -> Void
    let onSplitH: () -> Void
    let onDuplicate: () -> Void
    let onDelete: () -> Void
    let onTransform: (ZoneResizeEdge, CGSize) -> Void
    let onTransformEnd: () -> Void

    var body: some View {
        ZStack {
            // Layer 1 (Bottom): Movable zone card background
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(0.24) : Color.white.opacity(0.11))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(
                            isSelected ? Color.accentColor : Color.white.opacity(0.45),
                            lineWidth: isSelected ? 2.5 : 1.5
                        )
                )
                .contentShape(Rectangle())
                .onTapGesture(perform: onSelect)
                .gesture(
                    DragGesture(minimumDistance: 6, coordinateSpace: .named("editorCanvas"))
                        .onChanged { value in
                            onTransform(.move, value.translation)
                        }
                        .onEnded { _ in
                            onTransformEnd()
                        }
                )
                .zIndex(1)

            // Layer 2 (Perimeter only): Edge & corner free-resize handles, BELOW center buttons
            if isSelected {
                resizeEdgeHandles
                    .zIndex(2)
            }

            // Layer 3 (Topmost): Center info & action buttons — guaranteed clickable, never occluded
            VStack(spacing: 6) {
                Text("\(zone.index)")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .allowsHitTesting(false)

                if let name = zone.name, !name.isEmpty {
                    Text(name)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .allowsHitTesting(false)
                }

                VStack(spacing: 2) {
                    Text("\(Int(pixelSize.width)) × \(Int(pixelSize.height)) px")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                    Text(String(format: "%.1f%% × %.1f%%", zone.rect.width * 100, zone.rect.height * 100))
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.78))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Color.black.opacity(0.42), in: RoundedRectangle(cornerRadius: 8))
                .allowsHitTesting(false)

                HStack(spacing: 6) {
                    cardActionButton(
                        title: l10n.editorSplitLR,
                        systemImage: "rectangle.split.2x1",
                        tint: Color.white.opacity(0.22),
                        action: onSplitV
                    )

                    cardActionButton(
                        title: l10n.editorSplitTB,
                        systemImage: "rectangle.split.1x2",
                        tint: Color.white.opacity(0.22),
                        action: onSplitH
                    )

                    cardIconButton(
                        systemImage: "plus.square.on.square",
                        tint: Color.white.opacity(0.22),
                        help: l10n.editorDuplicateZoneHelp,
                        action: onDuplicate
                    )

                    if canDelete {
                        cardIconButton(
                            systemImage: "trash.fill",
                            tint: Color.red.opacity(0.82),
                            help: l10n.editorDeleteZoneHelp,
                            action: onDelete
                        )
                    }
                }
            }
            .padding(14)
            .zIndex(10)
        }
    }

    private func cardActionButton(
        title: String,
        systemImage: String,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: systemImage)
                Text(title)
            }
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(tint, in: RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.white.opacity(0.35), lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func cardIconButton(
        systemImage: String,
        tint: Color,
        help: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 24)
                .background(tint, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.white.opacity(0.35), lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }

    private var resizeEdgeHandles: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let edgeThickness: CGFloat = 10
            let cornerInset: CGFloat = 18
            let knobSize: CGFloat = 20

            ZStack(alignment: .topLeading) {
                // Strictly sized perimeter strips using .offset (NEVER .position before .gesture!)
                Color.clear
                    .frame(width: edgeThickness, height: max(16, h - cornerInset * 2))
                    .contentShape(Rectangle())
                    .onHover { $0 ? NSCursor.resizeLeftRight.push() : NSCursor.pop() }
                    .gesture(resizeGesture(.left))
                    .offset(x: 0, y: cornerInset)

                Color.clear
                    .frame(width: edgeThickness, height: max(16, h - cornerInset * 2))
                    .contentShape(Rectangle())
                    .onHover { $0 ? NSCursor.resizeLeftRight.push() : NSCursor.pop() }
                    .gesture(resizeGesture(.right))
                    .offset(x: max(0, w - edgeThickness), y: cornerInset)

                Color.clear
                    .frame(width: max(16, w - cornerInset * 2), height: edgeThickness)
                    .contentShape(Rectangle())
                    .onHover { $0 ? NSCursor.resizeUpDown.push() : NSCursor.pop() }
                    .gesture(resizeGesture(.top))
                    .offset(x: cornerInset, y: 0)

                Color.clear
                    .frame(width: max(16, w - cornerInset * 2), height: edgeThickness)
                    .contentShape(Rectangle())
                    .onHover { $0 ? NSCursor.resizeUpDown.push() : NSCursor.pop() }
                    .gesture(resizeGesture(.bottom))
                    .offset(x: cornerInset, y: max(0, h - edgeThickness))

                cornerKnob(edge: .topLeft)
                    .offset(x: 6 - knobSize * 0.5, y: 6 - knobSize * 0.5)
                cornerKnob(edge: .topRight)
                    .offset(x: w - 6 - knobSize * 0.5, y: 6 - knobSize * 0.5)
                cornerKnob(edge: .bottomLeft)
                    .offset(x: 6 - knobSize * 0.5, y: h - 6 - knobSize * 0.5)
                cornerKnob(edge: .bottomRight)
                    .offset(x: w - 6 - knobSize * 0.5, y: h - 6 - knobSize * 0.5)
            }
        }
    }

    private func cornerKnob(edge: ZoneResizeEdge) -> some View {
        ZStack {
            Color.clear.frame(width: 20, height: 20)
            Circle()
                .fill(Color.white)
                .frame(width: 12, height: 12)
                .overlay(Circle().strokeBorder(Color.accentColor, lineWidth: 2))
                .shadow(color: .black.opacity(0.35), radius: 3)
        }
        .contentShape(Rectangle())
        .gesture(resizeGesture(edge))
    }

    private func resizeGesture(_ edge: ZoneResizeEdge) -> some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .named("editorCanvas"))
            .onChanged { value in
                onTransform(edge, value.translation)
            }
            .onEnded { _ in
                onTransformEnd()
            }
    }
}

private struct VerticalDividerHandle: View {
    let pixelValue: Int
    let percentage: Int

    var body: some View {
        ZStack {
            Color.clear
            Capsule()
                .fill(Color.accentColor)
                .frame(width: 6, height: 64)
                .shadow(color: Color.accentColor.opacity(0.75), radius: 6)
            Text("\(pixelValue)px")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.accentColor, in: Capsule())
                .offset(y: 42)
        }
        .contentShape(Rectangle())
        .onHover { hovering in
            if hovering {
                NSCursor.resizeLeftRight.push()
            } else {
                NSCursor.pop()
            }
        }
    }
}

private struct HorizontalDividerHandle: View {
    let pixelValue: Int
    let percentage: Int

    var body: some View {
        ZStack {
            Color.clear
            Capsule()
                .fill(Color.accentColor)
                .frame(width: 64, height: 6)
                .shadow(color: Color.accentColor.opacity(0.75), radius: 6)
            Text("\(pixelValue)px")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.accentColor, in: Capsule())
                .offset(x: 46)
        }
        .contentShape(Rectangle())
        .onHover { hovering in
            if hovering {
                NSCursor.resizeUpDown.push()
            } else {
                NSCursor.pop()
            }
        }
    }
}
