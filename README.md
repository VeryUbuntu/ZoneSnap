# ZoneSnap

<p align="center">
  <strong>macOS 原生屏幕区域规划（FancyZones） + 预留空位窗口记忆（SnapBack）工具</strong>
</p>

<p align="center">
  简体中文 | <a href="README_EN.md">English</a>
</p>

---

## 简介

**ZoneSnap** 是一款轻量、开源、100% 原生 Swift 开发的 macOS 菜单栏窗口管理工具。它把 Windows PowerToys **FancyZones** 的自由屏幕区域规划与 **SnapBack** 的窗口布局记忆融为一体：

- **不用关闭 SIP**，纯官方 macOS 公开 API，零第三方依赖，Release 主程序仅约 **1.6 MB**。
- **专为单屏、带鱼屏与多显示器打造**：按显示器硬件 UUID 自动区分桌面环境（例如「仅用 MacBook 屏幕」vs「外接带鱼屏 / 双屏」），拔插拓展坞自动切换各自区域布局与窗口记忆。
- **窗口 ↔ 区域语义绑定 + 预留空位**：每次把窗口吸附进区域会自动记住归属；开机或误拖乱窗口后一键恢复时，**已打开的软件自动归位，未打开的软件保留预留空位不被挤占**，等后续打开该软件时自动滑入对应格子。

---

## 核心功能

### 1. FancyZones 风格自由区域规划与拖拽吸附
- **所见即所得可视化区域编辑器（`⌃⌥E`）**：
  - 内置 7 套常用布局模板（两栏均分、三栏均分、带鱼屏 25/50/25、主副三区 60/40、2×2 四宫格、3×2 六宫格、左大右小 70/30）；
  - 支持从空白整屏或自由画布从零设计，直接在空白背景框选画出新区域；
  - 任意区域支持一键**左右切分 / 上下切分 / 复制 / 删除**、自由拖动位置与拉伸四边/四角，以及拖动蓝色共享分割线联动缩放；
  - **像素级精准掌控**：默认 **1 px 自由拖动**，支持切换 `10 / 20 / 50 / 100 px` 或**自定义像素步进**与 `5%` 网格，并支持在顶部工具栏直接输入 `X / Y / W / H (px)` 精确划分。
- **丝滑拖拽吸附 & 随时取消**：
  - 拖动窗口时按住 **`Shift`**（可在设置修改）弹出磨砂半透明区域覆盖层，并显示各格子预留的应用标签；
  - **随时取消**：拖动途中松开 **`Shift`** 或按下 **`Esc`** 即可立即取消吸附，不会强行进网格；
  - **多区域合并**：将鼠标悬停在相邻区域共享边界上，或按住 **`Option`** 扫过多个区域，松手即可跨格合并吸附。
- **从网格拖出自动恢复原大小 / 原位置**：
  - 窗口首次吸附前自动记录原始尺寸与位置；将其自由拖出网格时，默认自动**恢复为原始大小**（可在设置切换为「恢复原始大小和位置」或「保持网格尺寸不变」），且不会丢失 SnapBack 记忆；
  - 随时按 **`⌃⌥Z`** 可将当前焦点窗口一键还原至吸附前的完整原始大小与位置。

### 2. SnapBack 风格窗口记忆与自动归位
- **自动记忆 + 预留空位**：
  - 拖入任意区域自动记住该窗口（基于 `Bundle ID + 窗口标题相似度 + 同应用多窗序号`，可精准区分多个 VS Code 或浏览器窗口）；
  - 恢复布局时，未启动的应用所占区域保持空位预留，不会被其他窗口抢占；
  - **延迟启动自动归位**：开机后过一会儿再打开曾记忆的应用，窗口一出现即自动放入其预留区域；
  - **全新应用不干扰**：首次打开未记忆过的新软件，ZoneSnap 不会乱动它，等你按 `Shift` 拖入心仪格子后自动记住。
- **多套工作区命名快照（`⌃⌥S`）**：
  - 可将当前屏幕摆法保存为命名快照（如「写代码」「双屏办公」「会议模式」），随时一键切换恢复。
- **内置中英文双语热切换**：
  - 支持「跟随系统 / 简体中文 / English」，在偏好设置中切换即时生效，无需重启应用。

---

## 默认快捷键一览

| 操作 | 快捷键 / 手势 |
| --- | --- |
| 拖动窗口吸附到区域 | 按住 **`Shift`** + 拖动窗口 |
| 拖动中取消吸附 | 松开 **`Shift`** 或按 **`Esc`** |
| 合并多个相邻区域 | 悬停区域共享边界，或按住 **`Option`** 扫过多格 |
| 一键归位所有已记忆窗口（SnapBack） | **`⌃⌥R`** |
| 还原当前窗口吸附前的大小与位置 | **`⌃⌥Z`** |
| 快速保存当前工作区快照 | **`⌃⌥S`** |
| 打开可视化区域编辑器 | **`⌃⌥E`** |
| 将当前焦点窗口切换到上一格 / 下一格 | **`⌃⌥←`** / **`⌃⌥→`** |

---

## 系统要求

- **macOS 14.0 (Sonoma)** 或更高版本
- 首次使用需授予 **辅助功能（Accessibility）** 权限（无需关闭 SIP）

---

## 安装与使用

### 方式一：下载预编译版本（适合普通用户）

1. 前往本仓库的 [Releases](../../releases) 页面，下载最新版的 `ZoneSnap.dmg`（或 `ZoneSnap.zip`）。
2. 打开镜像，将 **`ZoneSnap.app`** 拖入 **`应用程序（Applications）`** 文件夹。
3. **首次打开说明（未经过 Apple 公证的开源免费版本）**：
   - 如果 macOS 提示“无法验证开发者”或“已损坏，无法打开”，任选一种方式放行：
     - **方式 A（图形界面）**：先双击一次 ZoneSnap（会被拦截），然后打开 **系统设置 → 隐私与安全性**，滚到页面下方的「安全性」一节，点击 **「仍要打开」**，输入密码或用指纹确认后再点「打开」。
     - **方式 B（终端）**：执行一次以下命令解除系统下载隔离属性：
       ```bash
       xattr -cr /Applications/ZoneSnap.app
       ```
   - 放行后双击启动 **ZoneSnap**，菜单栏右上角会出现四宫格图标。
4. **授予辅助功能权限**：
   - 首次启动会自动弹出系统权限提示；或手动打开 **系统设置 → 隐私与安全性 → 辅助功能**，开启 **ZoneSnap** 开关即可立即生效。

### 方式二：从源码本地编译打包（推荐开发者，无安全拦截弹窗）

无需安装完整 Xcode，只要系统装有 macOS **Command Line Tools**（Swift 5.10+）即可在十余秒内完成本地编译：

```bash
# 1. 克隆仓库
git clone https://github.com/VeryUbuntu/ZoneSnap.git
cd ZoneSnap

# 2. 编译并打包生成 dist/ZoneSnap.app
chmod +x scripts/build-app.sh
./scripts/build-app.sh

# 3. 拷贝到应用程序文件夹（可选）并启动
cp -R dist/ZoneSnap.app /Applications/
open /Applications/ZoneSnap.app
```

> **提示**：如果你重新本地编译覆盖了 `ZoneSnap.app` 且发现拖拽无响应，请在 **系统设置 → 隐私与安全性 → 辅助功能** 中将 ZoneSnap 开关关闭后再重新打开，以刷新 macOS 的本地自签名权限缓存。

---

## 快速上手指南

1. **规划你的屏幕区域**：点击菜单栏 ZoneSnap 图标 →「**打开可视化区域编辑器 (`⌃⌥E`)**」，选择内置模板，或直接新建空白画布按像素自由切分、调整间距并点击「**保存并应用**」。
2. **摆好常用窗口并自动记忆**：按住 **`Shift`** 把常用软件（如 IDE、浏览器、终端、聊天软件）拖入对应区域，ZoneSnap 会自动记住它们的预留位。
3. **随时一键归位**：不小心拖乱窗口、重新开机或重新接上外接显示器后，按 **`⌃⌥R`**（或开启设置里的自动恢复）即可瞬间恢复阵型；若想临时把某个窗口从网格里拖出来，直接拖动（不按 `Shift`）即可自动恢复原大小。
4. **查看预留位与快照**：菜单栏打开「**窗口记忆与快照管理**」，可随时查看哪些预留位处于「已打开（绿点）」或「预留空位（橙点）」，也可以创建和切换多套工作区快照。

---

## 配置文件存储位置

所有布局模板、显示器拓扑档案、窗口记忆与偏好设置均以人类可读的纯 JSON 存储在本地：

```text
~/Library/Application Support/ZoneSnap/state.json
```

你可以在「偏好设置 → 配置文件 → 在访达中显示」中一键定位，方便备份或在多台 Mac 间同步。

---

## 技术栈

ZoneSnap 坚持 **100% 原生、零第三方依赖、免关闭 SIP** 的工程路线，全部基于 macOS 系统原生框架构建：

| 层级 / 模块 | 使用技术 | 说明 |
| --- | --- | --- |
| **编程语言** | **Swift**（Swift 5.10+ / Swift 6） | 类型安全、低内存占用、原生 Apple Silicon 性能 |
| **构建与打包** | **Swift Package Manager** + Shell | 无需安装完整 Xcode，仅 Command Line Tools 即可编译打包 `.app` |
| **界面与交互** | **AppKit** + **SwiftUI** | `NSStatusItem` 菜单栏、`NSPanel` 透明点击穿透覆盖层、`NSWindow` 无边框可聚焦编辑器，结合 SwiftUI 声明式界面 |
| **窗口操控** | **ApplicationServices (`AXUIElement`)** | macOS 辅助功能 API 读取与定位窗口，内置 `Size → Position → Size` 与 `AXEnhancedUserInterface` 兼容处理 |
| **全局拖拽监测** | **CoreGraphics (`CGEventTap`)** | 被动 `.listenOnly` 事件监听，区分真实窗口拖拽与文本选中/改尺寸，不卡顿系统鼠标 |
| **全局快捷键** | **Carbon (`RegisterEventHotKey`)** | 系统级全局热键注册，无需额外「输入监控」权限 |
| **多屏拓扑感知** | **CoreGraphics Display Services** | 通过 `CGDisplayCreateUUIDFromDisplayID` 生成稳定显示器硬件指纹，自动切换单屏/多屏配置 |
| **自启与进程监听** | **ServiceManagement (`SMAppService`)** + **NSWorkspace** | 原生开机自启管理，监听应用启动实现预留空位自动归位 |
| **数据与图标** | **Foundation (`Codable` JSON)** + **CoreGraphics / ImageIO** | 纯文本 JSON 持久化配置，脚本化矢量渲染多分辨率 `AppIcon.icns` |
| **单元测试** | **Swift Testing** | 核心几何转换、网格切分、SnapBack 匹配与持久化全覆盖测试 |

---

## 项目架构与测试

```text
ZoneSnap/
├── Sources/
│   ├── ZoneSnapCore/          # 纯 Swift 核心逻辑库（无 UI 依赖，可独立单测）
│   │   ├── Geometry/          # AppKit ↔ AX/CG 多屏坐标系转换
│   │   ├── Layout/            # 7 套内置预设与 GridSplitter 切分/联动缩放算法
│   │   ├── Memory/            # WindowMatcher 多级窗口匹配器与 JSON 持久化
│   │   └── Models/            # Zone / ZoneLayout / DisplayProfile / AppSettings
│   └── ZoneSnapApp/           # macOS 原生菜单栏应用 (AppKit + SwiftUI)
│       ├── System/            # Accessibility、Display、CGEventTap 拖拽、Carbon 热键、自启
│       ├── Coordinator/       # ZoneSnapCoordinator 核心引擎
│       ├── Localization/      # L10n 热切换双语词库
│       └── UI/                # 网格覆盖层、可视化编辑器、记忆中心、设置、状态栏、HUD
├── Tests/ZoneSnapCoreTests/   # Swift Testing 单元测试套件
└── scripts/                   # 一键 Release 打包脚本与矢量 AppIcon.icns 生成器
```

运行单元测试：

```bash
swift test
```

> 若在仅安装 Command Line Tools 的 macOS 环境下运行测试遇到宏插件提示，可附加 `-Xswiftc -plugin-path -Xswiftc /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing`。

---

## 路线图 & 参与贡献

`v0.1` 专注于把**单显示器、多显示器**下的区域规划和窗口记忆体验做到极致稳定。非常欢迎社区提交 Issue 与 PR！详见 [CONTRIBUTING.md](CONTRIBUTING.md)；如需快速了解底层实现、macOS 避坑细节或让 AI 编程助手接管维护，可直接阅读 [AGENTS.md](AGENTS.md)。

欢迎社区共建的方向：
- [ ] 可选的 macOS 虚拟桌面（Spaces）支持
- [ ] 偏好设置中自定义全局快捷键
- [ ] 应用排除列表（黑名单）可视化编辑
- [ ] 更多语言翻译（日语、韩语、繁体中文等）
- [x] GitHub Actions 自动发布流水线（已上线：手动触发即构建 DMG + zip 并发布 Release）
- [ ] Homebrew Cask 上架

---

## AI 编写说明

本软件的代码由 AI 编写生成，项目维护者负责需求定义、测试与发布。软件按 MIT 协议以「现状」（AS IS）提供，不提供任何明示或默示的担保，包括但不限于适销性、特定用途适用性与不侵权的担保；因使用本软件产生的任何风险与后果由使用者自行承担。

## 开源协议

基于 [MIT License](LICENSE) 开源。
