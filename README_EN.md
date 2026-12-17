# ZoneSnap

<p align="center">
  <strong>FancyZones-style Custom Screen Zones + SnapBack-style Window Memory for macOS</strong>
</p>

<p align="center">
  <a href="README.md">简体中文</a> | English
</p>

---

## Overview

**ZoneSnap** is a lightweight, open-source, 100% native Swift macOS menu bar utility that combines Windows PowerToys **FancyZones** custom screen zoning with **SnapBack**-style persistent window memory:

- **No SIP disabling required** — built strictly on official macOS public APIs with zero third-party dependencies (~1.6 MB native Release binary).
- **Built for single-display, ultrawide, and multi-monitor setups** — identifies each monitor by hardware UUID and maintains independent layouts & window memories per display topology (e.g., *Built-in Display* vs. *Ultrawide / Dual Monitors*).
- **Semantic Window ↔ Zone Binding with Reserved Slots** — every snapped window is automatically remembered. On reboot, monitor reconnect, or one-key SnapBack (`⌃⌥R`), **open apps return to their zones while closed apps keep their empty slots reserved** — and snap right into place as soon as you launch them later.

---

## Features

### 1. FancyZones-Style Zoning & Drag Snapping
- **Interactive Visual Layout Editor (`⌃⌥E`)**:
  - 7 built-in presets (`2 Columns`, `3 Columns`, `Ultrawide Focus 25/50/25`, `Primary + Stacked 60/40`, `2×2 Quadrants`, `3×2 Grid`, `Left Focus 70/30`).
  - Start from scratch with a blank single zone or freeform canvas — draw new zones directly on the background, split any zone horizontally/vertically, duplicate, delete, freely move/resize edges & corners, or drag shared blue dividers for linked resizing.
  - **Pixel-level precision**: defaults to **1 px free dragging**, with switchable `10 / 20 / 50 / 100 px`, **custom pixel step**, or `5%` grid snapping — plus exact `X / Y / W / H (px)` inputs in the toolbar.
- **Fluid Drag-to-Snap & Instant Cancel**:
  - Hold **`Shift`** (configurable) while dragging a window to show the translucent zone overlay with reserved-app badges.
  - **Cancel anytime**: simply release **`Shift`** or press **`Esc`** mid-drag to abort snapping.
  - **Multi-zone merge**: hover over a shared border between adjacent zones, or hold **`Option`** while sweeping across zones to merge them.
- **Unsnap Restore**:
  - Records each window's pre-snap frame. Dragging a snapped window freely out of its zone automatically restores its **original size** (configurable to *Restore size only*, *Restore size & position*, or *Keep zone size*) while preserving its SnapBack memory.
  - Press **`⌃⌥Z`** anytime to restore the focused window to its full pre-snap size and position.

### 2. SnapBack Memory & Auto-Restore
- **Reserved-Slot Matching**: matches open windows using `Bundle ID + title similarity + window index` (handling multi-window apps like VS Code or Chrome cleanly). Unremembered new apps are never moved until you drag and place them yourself.
- **Auto-Restore Triggers**: startup restore, monitor plug/unplug auto-switch, delayed auto-snap when a remembered app launches later, and instant manual SnapBack (`⌃⌥R`).
- **Named Workspace Snapshots (`⌃⌥S`)**: save and switch between named layouts (e.g., *Coding*, *Meeting*, *Writing*).
- **Instant Bilingual UI**: hot-switch between *Follow System*, *简体中文*, and *English* inside Settings without restarting.

---

## Default Shortcuts

| Action | Shortcut / Gesture |
| --- | --- |
| Drag window to Zone | Hold **`Shift`** + Drag window |
| Cancel snap mid-drag | Release **`Shift`** or press **`Esc`** |
| Merge multiple zones | Hover shared border, or hold **`Option`** while sweeping |
| SnapBack All Remembered Windows | **`⌃⌥R`** |
| Restore Focused Window Original Size & Position | **`⌃⌥Z`** |
| Save Quick Workspace Snapshot | **`⌃⌥S`** |
| Open Visual Zone Editor | **`⌃⌥E`** |
| Move Focused Window to Previous / Next Zone | **`⌃⌥←`** / **`⌃⌥→`** |

---

## Requirements

- **macOS 14.0 (Sonoma)** or later
- **Accessibility** permission granted in System Settings (no SIP changes needed)

---

## Installation

### Option 1: Download Prebuilt App

1. Download the latest `ZoneSnap.dmg` (or `ZoneSnap.zip`) from [Releases](../../releases).
2. Drag **`ZoneSnap.app`** into **`/Applications`**.
3. **First-launch Gatekeeper note (for unsigned open-source builds)**:
   If macOS warns that the app cannot be verified or appears damaged, allow it either way:
   - **Option A (GUI)**: Double-click ZoneSnap once (it will be blocked), then open **System Settings → Privacy & Security**, scroll to the **Security** section, click **Open Anyway**, authenticate, and confirm **Open**.
   - **Option B (Terminal)**: Remove the quarantine attribute once:
     ```bash
     xattr -cr /Applications/ZoneSnap.app
     ```
4. Launch **ZoneSnap** and enable it in **System Settings → Privacy & Security → Accessibility**.

### Option 2: Build Locally from Source (No Xcode Required)

Requires only macOS **Command Line Tools** (Swift 5.10+):

```bash
git clone https://github.com/VeryUbuntu/ZoneSnap.git
cd ZoneSnap

chmod +x scripts/build-app.sh
./scripts/build-app.sh

cp -R dist/ZoneSnap.app /Applications/
open /Applications/ZoneSnap.app
```

> **Note**: When replacing `ZoneSnap.app` with a freshly ad-hoc-signed build, toggle **ZoneSnap** off and back on under **System Settings → Privacy & Security → Accessibility** so macOS refreshes its permission cache.

---

## Configuration & Storage

All custom layouts, per-display profiles, window memories, and settings are persisted as plain JSON at:

```text
~/Library/Application Support/ZoneSnap/state.json
```

---

## Tech Stack

ZoneSnap is built with a **100% native, zero-dependency, no-SIP-changes** architecture powered exclusively by Apple system frameworks:

| Layer / Module | Technology | Details |
| --- | --- | --- |
| **Language** | **Swift** (5.10+ / 6) | Native performance, minimal memory footprint, Apple Silicon ready |
| **Build & Packaging** | **Swift Package Manager** + Shell | Compiles and bundles `.app` with only Command Line Tools (no full Xcode required) |
| **UI & Overlays** | **AppKit** + **SwiftUI** | `NSStatusItem` menu bar, click-through `NSPanel` zone overlays, keyable borderless `NSWindow` visual editor, and SwiftUI views |
| **Window Control** | **ApplicationServices (`AXUIElement`)** | macOS Accessibility APIs with `Size → Position → Size` and `AXEnhancedUserInterface` cross-DPI handling |
| **Drag Detection** | **CoreGraphics (`CGEventTap`)** | Passive `.listenOnly` tap that distinguishes real window drags from text selection/resizing without blocking input |
| **Global Shortcuts** | **Carbon (`RegisterEventHotKey`)** | Native system-wide shortcuts with no extra Input Monitoring permission needed |
| **Display Topology** | **CoreGraphics Display Services** | Hardware display fingerprinting via `CGDisplayCreateUUIDFromDisplayID` for per-monitor-setup profiles |
| **Lifecycle & Login** | **ServiceManagement (`SMAppService`)** + **NSWorkspace** | Native Launch-at-Login and app launch observation for reserved-slot auto-snapping |
| **Storage & Icon** | **Foundation (`Codable` JSON)** + **CoreGraphics / ImageIO** | Human-readable JSON persistence and programmatic Retina `AppIcon.icns` generation |
| **Unit Testing** | **Swift Testing** | Automated tests for multi-display coordinates, grid splitting, SnapBack matching, and JSON persistence |

---

## Architecture & Testing

- `Sources/ZoneSnapCore` — Pure Swift core library (geometry conversion, layout presets, `GridSplitter`, 1-to-1 `WindowMatcher`, `MemoryStore`).
- `Sources/ZoneSnapApp` — Native macOS menu bar app (`AccessibilityService`, `DisplayManager`, passive `.listenOnly` `DragMonitor`, Carbon `HotkeyManager`, `AppLaunchObserver`, SwiftUI Visual Editor, Overlay, Memory Inspector, Settings, and `L10n`).
- `Tests/ZoneSnapCoreTests` — Swift Testing unit test suite (`swift test`).

---

## Roadmap & Contributing

`v0.1` focuses on rock-solid **single-monitor, ultrawide, and multi-monitor** workflows. Community PRs are warmly welcome — see [CONTRIBUTING.md](CONTRIBUTING.md), or read [AGENTS.md](AGENTS.md) for the full architecture and AI-agent maintainer handoff guide.

- [ ] Optional macOS Spaces (virtual desktops) support
- [ ] Custom global hotkey recorder in Settings
- [ ] Exclusion list editor in Settings
- [ ] Additional language localizations
- [x] Automated GitHub Actions releases (live: manual trigger builds DMG + zip and publishes a Release)
- [ ] Homebrew Cask distribution

## AI Authorship

The code in this project was written by AI, with the maintainer responsible for requirements, testing, and releases. The software is provided "AS IS" under the MIT License, without warranty of any kind, express or implied, including but not limited to the warranties of merchantability, fitness for a particular purpose, and noninfringement. Use of this software is at your own risk.

## License

MIT License — see [LICENSE](LICENSE).
