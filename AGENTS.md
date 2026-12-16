# AGENTS.md — ZoneSnap Engineering Handoff & Maintainer Guide

> **For Muse / Any AI Coding Agent or Human Maintainer taking over this repository:**
> Read this document first before making any changes. It captures the product invariants, architecture, exact file map, macOS/SwiftUI pitfalls already solved, build/test commands, and recipes for common future updates.

---

## 1. Project Summary

**ZoneSnap** is a 100% native macOS menu bar window manager written in Swift (`AppKit` + `SwiftUI`, **zero third-party dependencies**, **no SIP disabling required**). It fuses two workflows:

1. **FancyZones-style Custom Screen Zoning**: Per-display customizable layouts (visual editor with 1px free dragging, custom pixel snap steps, exact `X/Y/W/H` px inputs, horizontal/vertical splitting, linked shared dividers, multi-zone merge).
2. **SnapBack-style Persistent Window Memory**: Semantic `Window ↔ Zone IDs` bindings per display topology UUID fingerprint. Open apps snap back to their remembered zones, **closed apps keep empty reserved slots**, newly launched remembered apps auto-snap when their windows appear, and brand-new unremembered apps are left untouched for the user to place and remember.

- **Minimum OS**: macOS 14.0+ (developed & verified on Apple Silicon macOS with Swift 5.10+ / Swift 6.4 Command Line Tools; full Xcode is NOT required).
- **Bundle ID**: `com.zonesnap.app`
- **State File**: `~/Library/Application Support/ZoneSnap/state.json`
- **UI Languages**: Hot-switchable Simplified Chinese (`zh-Hans`), English (`en`), and Follow System (`system`).

---

## 2. Non-Negotiable Product Invariants (Do Not Break)

When implementing new features or fixing bugs, preserve every invariant below:

1. **Reserved Empty Slots (SnapBack Core)**:
   - `WindowMatcher.match(windows:bindings:)` is strictly 1-to-1 within each `bundleIdentifier`.
   - If a remembered app is closed during restore, its zone slot MUST remain empty (never stolen by another app).
   - If a brand-new app has no memory record, do NOT auto-move it on launch; let the user drag it into a zone and auto-remember it.
2. **Release-Trigger Cancels Snap**:
   - In `ZoneSnapCoordinator.handleDragEnd`, always verify live hardware modifier flags via `CGEventSource.flagsState(.combinedSessionState)` (in addition to `event.flags`).
   - Releasing the trigger key (default `Shift`) before mouse-up, or pressing `Esc` mid-drag, MUST cancel snapping immediately.
3. **Unsnap Restore Keeps SnapBack Memory**:
   - Dragging a snapped window freely out of its zone restores its pre-snap original size (or size + position, per `AppSettings.unsnapBehavior`), AND keeps its `MemoryStore` binding intact so `⌃⌥R` can still snap it back if dragged accidentally.
   - `⌃⌥Z` explicitly restores the focused window to its full pre-snap `originalFrame`.
4. **JSON Backward Compatibility**:
   - Whenever adding fields to `AppSettings`, `ZoneSnapState`, or any persisted `Codable` struct, implement `init(from decoder:)` with `decodeIfPresent(...) ?? defaultValue` so existing `state.json` files never break on upgrade.
5. **Bilingual Hot-Switching**:
   - Never hardcode user-facing strings in UI views or HUD toasts. Add every new string to `Sources/ZoneSnapApp/Localization/L10n.swift` in both Simplified Chinese and English.
6. **Zero External Dependencies & No SIP**:
   - Keep `Package.swift` free of external packages and rely only on official macOS public frameworks (`AppKit`, `SwiftUI`, `Carbon`, `ApplicationServices`, `ServiceManagement`, `CoreGraphics`, `ImageIO`).

---

## 3. Repository & Module Map

```text
ZoneSnap/
├── Package.swift                             # SwiftPM manifest (ZoneSnapCore lib + ZoneSnap exec + tests)
├── AGENTS.md                                 # This handoff guide
├── README.md / README_EN.md                  # Chinese & English user/developer documentation
├── CONTRIBUTING.md / LICENSE                 # Contribution guide & MIT License
├── scripts/
│   ├── build-app.sh                          # Release build + ZoneSnap.app assembly + ad-hoc codesign
│   └── generate-icon.swift                   # Programmatic CoreGraphics+ImageIO Retina AppIcon.icns generator
├── Tests/ZoneSnapCoreTests/
│   └── ZoneSnapCoreTests.swift               # Swift Testing suite (coordinates, gaps, edge merge, splitter, matcher, persistence)
└── Sources/
    ├── ZoneSnapCore/                         # Pure logic library (NO AppKit/SwiftUI UI coupling; unit tested)
    │   ├── Geometry/
    │   │   └── CoordinateConverter.swift     # AppKit (bottom-left) <-> AX/CG (top-left) conversions & topologyKey
    │   ├── Layout/
    │   │   ├── LayoutPresets.swift           # 7 built-in layouts with fixed deterministic UUIDs
    │   │   └── GridSplitter.swift            # Vertical/horizontal split, delete, shared-edge linked resize, reindex
    │   ├── Memory/
    │   │   ├── WindowMatcher.swift           # Multi-tier 1-to-1 matcher (BundleID + title tokens + windowIndex)
    │   │   └── MemoryStore.swift             # State manager, auto-remember, named snapshots, atomic JSON persistence
    │   └── Models/
    │       ├── Zone.swift                    # NormalizedRect [0,1] (top-left) -> screen rect with gap/padding, Zone.mergedRect
    │       ├── ZoneLayout.swift              # Layout model + hitTest (single zone + shared-border edge merge)
    │       ├── DisplayProfile.swift          # Maps display topologyKey -> [displayUUID: layoutID]
    │       ├── WindowMemory.swift            # LiveWindowInfo, WindowZoneBinding, LayoutSnapshot
    │       └── AppSettings.swift             # AppLanguage, TriggerModifier, MultiZoneModifier, UnsnapBehavior, AppSettings
    └── ZoneSnapApp/                          # Native macOS menu bar application
        ├── main.swift                        # NSApplication entry wrapped in MainActor.assumeIsolated
        ├── AppDelegate.swift                 # .accessory policy, wires coordinator + all window controllers
        ├── Coordinator/
        │   └── ZoneSnapCoordinator.swift     # Central engine: drag snap, unsnap, SnapBack, hotkeys, launch auto-snap
        ├── Localization/
        │   └── L10n.swift                    # Bilingual hot-switchable strings (zh-Hans & en) + localized preset names
        ├── System/
        │   ├── AccessibilityService.swift    # AXUIElement enumeration & Size->Pos->Size placement + AXEnhancedUserInterface fix
        │   ├── DisplayManager.swift          # NSScreen + CGDisplayCreateUUIDFromDisplayID + debounced display change observer
        │   ├── DragMonitor.swift             # Passive .listenOnly CGEventTap window drag + Esc + live modifier detection
        │   ├── HotkeyManager.swift           # Carbon RegisterEventHotKey global shortcuts (⌃⌥R/Z/S/E/←/→)
        │   ├── AppLaunchObserver.swift       # NSWorkspace.didLaunchApplicationNotification listener
        │   └── LaunchAtLoginManager.swift    # SMAppService.mainApp wrapper
        └── UI/
            ├── StatusBarController.swift     # Dynamic NSMenu (rebuilt in menuNeedsUpdate)
            ├── ZoneOverlayWindow.swift       # Click-through translucent NSPanel per display + merged preview + reserved badges
            ├── LayoutEditorWindow.swift      # Keyable borderless full-area visual editor (free 1px drag, px snap, exact px inputs)
            ├── MemoryInspectorWindow.swift   # Remembered slots (Active/Reserved) & named snapshots manager
            ├── SettingsWindow.swift          # Language, permissions, drag/unsnap behavior, SnapBack toggles, shortcuts
            └── ToastHUDWindow.swift          # Non-activating floating capsule HUD feedback
```

---

## 4. Solved macOS & SwiftUI Pitfalls (Regression Guardrails)

These subtle bugs were already hit and fixed. **Do not reintroduce them:**

1. **SwiftUI `.position()` Hitbox Expansion Bug (CRITICAL)**:
   - Never place `.contentShape(...)` or `.gesture(...)` **after** `.position(x:y:)` inside a `ZStack`! `.position()` expands the view's frame to fill the entire parent, turning any subsequent gesture into an invisible full-screen click blocker that swallows buttons underneath.
   - Always use `.frame(width:height:) -> .contentShape(Rectangle()) -> .gesture(...) -> .offset(x:y:)` inside `ZStack(alignment: .topLeading)`.
2. **Borderless `NSWindow` Keyboard Focus**:
   - Standard borderless `NSWindow` returns `false` for `canBecomeKey`/`canBecomeMain`, breaking `TextField` input and keyboard shortcuts.
   - Keep `KeyableEditorWindow` in `LayoutEditorWindow.swift` overriding both to `true`.
3. **Unstable `ForEach` IDs During Divider Dragging**:
   - Never key divider handles by their floating-point coordinate (`id: \.self`); changing the coordinate mid-drag destroys the view and kills `DragGesture`.
   - Keep `StableDivider(id: Int, ...)` and compute dragged frames relative to a drag-start baseline (`dividerStartLayout`).
4. **macOS Coordinate Flip Across Multi-Display Topologies**:
   - AppKit (`NSScreen.frame`, `visibleFrame`) uses **primary display bottom-left origin (+Y up)**.
   - AX/CG (`AXPosition`, `CGEvent.location`) uses **primary display top-left origin (+Y down)**.
   - Always use `CoordinateConverter.appKitToAX` / `axToAppKit`. Never hand-roll ad-hoc Y flips.
5. **Electron / Chrome / Cross-DPI Window Sizing Quirks**:
   - Always move/resize via `AccessibilityService.setFrame`, which temporarily disables `AXEnhancedUserInterface`, executes `Size -> Position -> Size`, and schedules a 60ms verification correction pass if macOS clamped across displays.
6. **Command Line Tools (No Full Xcode) Compatibility**:
   - On macOS environments with only Command Line Tools (especially macOS 27+ SDK), SwiftUI `@State` macro plugins (`SwiftUIMacros`) and `XCTest` may be absent.
   - Keep SwiftUI mutable view state in `@ObservedObject` ViewModels (avoid `@State` in `Sources/ZoneSnapApp/UI/`) and keep tests on `import Testing` (Swift Testing).
   - Keep `scripts/generate-icon.swift` using `CoreGraphics` + `ImageIO` directly to write `.icns` without relying on `iconutil`.
7. **Deterministic Built-In Preset UUIDs**:
   - Never change the hardcoded UUIDs in `LayoutPresets.swift`, or users' saved `DisplayProfile` and `WindowZoneBinding` references will become orphaned.

---

## 5. Build, Test & Package Commands

### Run Unit Tests
```bash
# Standard (Xcode installed):
swift test

# Command Line Tools only (pass Swift Testing macro plugin path):
swift test -Xswiftc -plugin-path -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing
```
*(If running inside a nested sandboxed agent environment where SwiftPM's own `sandbox-exec` fails, append `--disable-sandbox`.)*

### Build Release & Package `dist/ZoneSnap.app`
```bash
./scripts/build-app.sh
# In nested sandbox environments:
# ZONESNAP_DISABLE_SANDBOX=1 ./scripts/build-app.sh
```
Output: `dist/ZoneSnap.app` (arm64 release binary + generated `AppIcon.icns` + `Info.plist` + ad-hoc `codesign`).

### Local Verification Reminder
Because `build-app.sh` uses ad-hoc signing (`codesign --sign -`), macOS may invalidate the cached Accessibility trust token after rebuilding. After launching a rebuilt `ZoneSnap.app`, toggle **ZoneSnap** off and back on in **System Settings → Privacy & Security → Accessibility**.

---

## 6. Recipes for Common Future Updates

| Goal | Files to Touch |
| --- | --- |
| **Add a new built-in layout preset** | 1. Add fixed UUID + factory in `LayoutPresets.swift` and include in `allBuiltIns()`<br>2. Add localized name in `L10n.layoutDisplayName(_:)`<br>3. Add a unit test in `ZoneSnapCoreTests.swift` |
| **Add a new setting toggle or picker** | 1. Add property + default + `decodeIfPresent` in `AppSettings.swift`<br>2. Add zh/en labels in `L10n.swift`<br>3. Bind UI control in `SettingsWindow.swift`<br>4. Wire runtime behavior in `ZoneSnapCoordinator.swift`<br>5. Add backward-compatible decoding check in `ZoneSnapCoreTests.swift` |
| **Add a new global shortcut** | 1. Add case to `HotkeyAction` in `HotkeyManager.swift`<br>2. Handle in `ZoneSnapCoordinator.handleHotkey(_:)`<br>3. Display in `SettingsWindow.swift` & `StatusBarController.swift` (via `L10n`) |
| **Add another language (e.g. Japanese / Traditional Chinese)** | 1. Add case to `AppLanguage` in `AppSettings.swift`<br>2. Extend `ResolvedLanguage` and `L10n.swift` lookup |
| **Add customizable shortcut recorder** | Persist keyCode + Carbon modifier mask in `AppSettings`, make `HotkeyManager` re-register dynamically on setting update |
| **Add optional macOS Spaces support** | Keep opt-in in `AppSettings`; isolate private/heuristic Space APIs in a new `Sources/ZoneSnapApp/System/SpaceService.swift` behind a protocol so `ZoneSnapCore` stays pure |
| **Create `.dmg` installer / GitHub Actions release** | Add `scripts/create-dmg.sh` using `hdiutil create` (staging `ZoneSnap.app` + `/Applications` symlink) and `.github/workflows/release.yml` on `macos-15` triggered by `v*` tags |

---

## 7. Quick Handoff Prompt for Muse

When starting a new session with Muse (or another coding agent) in this repository, paste:

> 请先阅读仓库根目录的 `AGENTS.md`（并查看相关源码），完全接管 ZoneSnap 项目的维护与开发。请严格遵守 `AGENTS.md` 中的核心不变式、双语规范、JSON 向后兼容规则和 macOS/SwiftUI 避坑指南。接下来我需要你帮我做：【在这里写你的新需求或 Bug】。
