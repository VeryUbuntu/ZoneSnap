# ZoneSnap v0.1.0

ZoneSnap 首个公开版本：一款原生 Swift 编写的 macOS 菜单栏窗口管理工具，把 FancyZones 风格的自由区域规划与 SnapBack 风格的窗口记忆融为一体。不用关闭 SIP，零第三方依赖。

## 功能亮点

- **可视化区域编辑器（⌃⌥E）**：7 套内置布局（含带鱼屏 25/50/25），1px 自由拖动、精确像素输入、切分/合并区域
- **Shift 拖拽吸附**：拖窗口按住 Shift 高亮区域，松开落格；松 Shift 或 Esc 取消；边界悬停合并多格
- **预留空位窗口记忆**：窗口与区域语义绑定，未打开的软件保留空位不被挤占，打开时自动滑入
- **一键归位（⌃⌥R）**与命名快照（⌃⌥S）、⌃⌥←/→ 换格、⌃⌥Z 恢复原大小
- **多显示器感知**：按显示器硬件 UUID 区分桌面环境，拔插拓展坞自动切换布局与记忆
- **中英双语**界面，热切换

## 安装

1. 下载 `ZoneSnap.dmg`，打开后把 ZoneSnap 拖入「应用程序」。
2. 首次打开如被 Gatekeeper 拦截：右键点击 App 选择「打开」，或在终端执行 `xattr -cr /Applications/ZoneSnap.app` 后再打开（本应用为 ad-hoc 签名，未经 Apple 公证）。
3. 在「系统设置 → 隐私与安全性 → 辅助功能」中允许 ZoneSnap，之后即可拖拽吸附。每次替换新版后需要把该开关关掉再打开一次。

系统要求：macOS 14.0 或更高。

## 说明

本软件的代码由 AI 编写生成，维护者负责需求定义、测试与发布。软件按 MIT 协议以「现状」提供，不提供任何担保，使用风险自负。详见 README 的「AI 编写说明」。

---

# ZoneSnap v0.1.0 (English)

First public release of ZoneSnap: a native Swift macOS menu-bar window manager combining FancyZones-style freeform screen zoning with SnapBack-style window memory. No SIP disabling, zero third-party dependencies.

## Highlights

- **Visual layout editor (⌃⌥E)**: 7 built-in layouts (including ultrawide 25/50/25), 1px dragging, exact pixel inputs, split/merge zones
- **Shift-drag snapping**: hold Shift while dragging to highlight zones, release to snap; release Shift or press Esc to cancel; hover zone borders to merge
- **Reserved-slot window memory**: windows bind semantically to zones; apps that are not running keep their slots empty and slide in automatically when launched
- **Snap back (⌃⌥R)**, named snapshots (⌃⌥S), ⌃⌥←/→ zone cycling, ⌃⌥Z unsnap restore
- **Multi-display aware**: per-display-UUID environments, automatic switching on dock/undock
- **Bilingual UI** (Simplified Chinese / English), hot-switchable

## Installation

1. Download `ZoneSnap.dmg` and drag ZoneSnap into Applications.
2. If Gatekeeper blocks the first launch: right-click the app and choose Open, or run `xattr -cr /Applications/ZoneSnap.app` in Terminal (the app is ad-hoc signed and not notarized by Apple).
3. Allow ZoneSnap under System Settings → Privacy & Security → Accessibility. After replacing the app with a new version, toggle this switch off and on once.

Requires macOS 14.0 or later.

## Note

The code in this project was written by AI, with the maintainer responsible for requirements, testing, and releases. The software is provided "AS IS" under the MIT License without warranty of any kind. See "AI Authorship" in the README.
