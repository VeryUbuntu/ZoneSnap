import Foundation
import ZoneSnapCore

/// Concrete display language resolved from `AppLanguage` (including `.system` detection).
enum ResolvedLanguage: Equatable {
    case zhHans
    case en

    static func resolve(_ preference: AppLanguage) -> ResolvedLanguage {
        switch preference {
        case .zhHans:
            return .zhHans
        case .en:
            return .en
        case .system:
            let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
            return preferred.hasPrefix("zh") ? .zhHans : .en
        }
    }
}

/// Lightweight, hot-switchable localization helper supporting Simplified Chinese and English.
struct L10n {
    let lang: ResolvedLanguage

    init(_ preference: AppLanguage) {
        self.lang = ResolvedLanguage.resolve(preference)
    }

    var isChinese: Bool { lang == .zhHans }

    func pick(_ zh: String, _ en: String) -> String {
        isChinese ? zh : en
    }

    // MARK: - Enum Display Names

    func languageName(_ option: AppLanguage) -> String {
        switch option {
        case .system: return pick("跟随系统", "Follow System")
        case .zhHans: return "简体中文"
        case .en: return "English"
        }
    }

    func triggerModifierName(_ mod: TriggerModifier) -> String {
        switch mod {
        case .shift: return "Shift (⇧)"
        case .option: return "Option (⌥)"
        case .control: return "Control (⌃)"
        case .command: return "Command (⌘)"
        case .always: return pick("拖动窗口时始终触发", "Always while dragging")
        }
    }

    func multiZoneModifierName(_ mod: MultiZoneModifier) -> String {
        switch mod {
        case .option: return "Option (⌥)"
        case .control: return "Control (⌃)"
        case .command: return "Command (⌘)"
        }
    }

    func unsnapBehaviorName(_ mode: UnsnapBehavior) -> String {
        switch mode {
        case .restoreSizeOnly:
            return pick("恢复原始大小（停留在拖放位置）", "Restore original size (keep dropped position)")
        case .restoreSizeAndPosition:
            return pick("恢复原始大小和位置", "Restore original size & position")
        case .keepZoneSize:
            return pick("保持网格尺寸不变", "Keep zone size")
        }
    }

    /// Returns a localized display name for built-in presets while preserving custom user names as-is.
    func layoutDisplayName(_ layout: ZoneLayout) -> String {
        guard layout.isBuiltIn else { return layout.name }
        switch layout.id {
        case LayoutPresets.twoColumnsID:
            return pick("两栏均分 (50 / 50)", layout.name)
        case LayoutPresets.threeColumnsEqualID:
            return pick("三栏均分", layout.name)
        case LayoutPresets.ultrawideFocusID:
            return pick("带鱼屏居中专注 (25 / 50 / 25)", layout.name)
        case LayoutPresets.primaryStackedID:
            return pick("主副三区 (左 60 / 右上下 40)", layout.name)
        case LayoutPresets.quadrantsID:
            return pick("2×2 四宫格", layout.name)
        case LayoutPresets.sixGridID:
            return pick("3×2 六宫格", layout.name)
        case LayoutPresets.leftFocusID:
            return pick("左大右小 (70 / 30)", layout.name)
        default:
            return layout.name
        }
    }

    // MARK: - Menu Bar

    var statusToolTip: String {
        pick("ZoneSnap — macOS 屏幕区域规划与窗口记忆工具", "ZoneSnap — FancyZones + SnapBack for macOS")
    }

    var menuGrantAccessibility: String {
        pick("⚠️ 授予辅助功能权限...", "⚠️ Grant Accessibility Permission...")
    }

    var menuSnapBackAll: String {
        pick("一键归位所有窗口 (⌃⌥R)", "SnapBack All Windows (⌃⌥R)")
    }

    var menuRestoreActiveOriginal: String {
        pick("还原当前窗口原始大小与位置 (⌃⌥Z)", "Restore Active Window Original Size & Pos (⌃⌥Z)")
    }

    var menuSaveSnapshot: String {
        pick("保存当前工作区快照 (⌃⌥S)", "Save Current Workspace Snapshot (⌃⌥S)")
    }

    var menuRestoreSnapshot: String {
        pick("恢复工作区快照", "Restore Snapshot")
    }

    func menuSnapshotEntry(name: String, count: Int) -> String {
        pick("\(name)（\(count) 个预留位）", "\(name) (\(count) slots)")
    }

    var menuOpenEditor: String {
        pick("打开可视化区域编辑器... (⌃⌥E)", "Open Visual Zone Editor... (⌃⌥E)")
    }

    func menuCustomizeDisplay(_ displayName: String) -> String {
        pick("自定义「\(displayName)」区域...", "Customize \"\(displayName)\"...")
    }

    func menuDisplayLayoutTitle(displayName: String, activeLayoutName: String, isMultiDisplay: Bool) -> String {
        if isMultiDisplay {
            return pick("区域布局（\(displayName)）", "Layout (\(displayName))")
        }
        return pick("当前布局：\(activeLayoutName)", "Layout: \(activeLayoutName)")
    }

    func menuMemoryAndSnapshots(count: Int) -> String {
        pick("窗口记忆与快照管理（\(count) 个预留位）...", "Memory & Snapshots (\(count) slots)...")
    }

    var menuSettings: String { pick("偏好设置...", "Settings...") }
    var menuQuit: String { pick("退出 ZoneSnap", "Quit ZoneSnap") }

    // Snapshot Alert
    var alertSaveSnapshotTitle: String { pick("保存工作区快照", "Save Workspace Snapshot") }
    var alertSaveSnapshotMessage: String {
        pick("为当前屏幕布局命名（未打开的已记忆应用仍会保留预留空位）。", "Give this window layout a name (closed remembered apps keep their reserved slots).")
    }
    var alertSaveSnapshotPlaceholder: String {
        pick("例如：写代码、双屏办公、会议模式", "e.g. Coding, Research, Dual Screen")
    }
    var commonSave: String { pick("保存", "Save") }
    var commonCancel: String { pick("取消", "Cancel") }

    // MARK: - Settings Window

    var settingsWindowTitle: String { pick("ZoneSnap 偏好设置", "ZoneSnap Settings") }
    var settingsSectionGeneral: String { pick("通用与语言", "General & Language") }
    var settingsLanguageLabel: String { pick("界面语言", "Language") }
    var settingsLaunchAtLogin: String { pick("开机自动启动 ZoneSnap", "Launch ZoneSnap at login") }

    var settingsSectionAccessibility: String { pick("辅助功能权限", "Accessibility Permission") }
    var settingsAccessibilityGranted: String { pick("已获得辅助功能权限", "Accessibility Access Granted") }
    var settingsAccessibilityRequired: String { pick("需要辅助功能权限", "Accessibility Permission Required") }
    var settingsAccessibilityDesc: String {
        pick("用于读取、调整和记忆你在各显示器上的窗口位置与大小。", "Required to read and position windows across your displays.")
    }
    var settingsOpenSystemSettings: String { pick("打开系统设置", "Open System Settings") }
    var settingsRecheck: String { pick("重新检测", "Recheck") }

    var settingsSectionDragging: String { pick("区域拖拽吸附（FancyZones）", "FancyZones Dragging") }
    var settingsTriggerModifier: String { pick("拖动窗口时触发网格按键", "Activate Zones while dragging") }
    var settingsMultiZoneModifier: String { pick("扫过多格合并按键", "Multi-zone sweep modifier") }
    var settingsUnsnapBehavior: String { pick("从网格拖出窗口时", "When dragged out of a zone") }
    var settingsEdgeMerge: String {
        pick("鼠标悬停在相邻区域边界时自动合并多格", "Merge adjacent zones when hovering their shared border")
    }
    var settingsShowReservedBadges: String {
        pick("在网格覆盖层上显示各区域预留的应用标签", "Show reserved app badges inside Zone overlay")
    }

    var settingsSectionMemory: String { pick("窗口记忆与自动归位（SnapBack）", "SnapBack Memory & Auto-Restore") }
    var settingsAutoRemember: String { pick("拖入区域后自动记忆窗口位置", "Automatically remember window slot when snapped") }
    var settingsAutoRestoreLaunch: String { pick("开机/启动时自动归位已打开的记忆窗口", "Restore remembered open windows on startup") }
    var settingsAutoRestoreDisplay: String { pick("插拔外接显示器时自动恢复对应布局", "Restore layout when monitors are plugged or unplugged") }
    var settingsAutoSnapNewApps: String {
        pick("后续新打开曾记忆的应用时自动归位到预留空位", "Auto-snap remembered apps into reserved slots when launched later")
    }

    var settingsSectionShortcuts: String { pick("全局快捷键", "Global Shortcuts") }
    var shortcutSnapBackAll: String { pick("一键归位所有已记忆窗口", "SnapBack All Windows") }
    var shortcutRestoreOriginal: String { pick("还原当前窗口吸附前的大小和位置", "Restore Focused Window Original Size & Position") }
    var shortcutSaveSnapshot: String { pick("快速保存当前工作区快照", "Save Quick Snapshot") }
    var shortcutOpenEditor: String { pick("打开可视化区域编辑器", "Open Visual Zone Editor") }
    var shortcutCycleZone: String { pick("将当前窗口切换到上一格 / 下一格", "Move Focused Window to Prev / Next Zone") }

    var settingsSectionStorage: String { pick("配置文件", "Storage") }
    var settingsRevealInFinder: String { pick("在访达中显示", "Reveal in Finder") }

    // MARK: - Overlay

    func overlayMergedTitle(indices: [Int]) -> String {
        let joined = indices.sorted().map(String.init).joined(separator: " + ")
        return pick("合并区域：\(joined)", "Merged Zones: \(joined)")
    }

    func overlayDragHint(settings: AppSettings) -> String {
        let cancelTip = settings.triggerModifier == .always
            ? pick("按 Esc 取消吸附", "Press Esc to cancel")
            : pick("松开 \(triggerModifierName(settings.triggerModifier)) 或按 Esc 取消吸附", "Release \(triggerModifierName(settings.triggerModifier)) or press Esc to cancel")
        let mergeTip = settings.enableEdgeMultiZoneMerge
            ? pick("悬停边界或按住 \(multiZoneModifierName(settings.multiZoneModifier)) 合并多格", "Hover border or hold \(multiZoneModifierName(settings.multiZoneModifier)) to merge")
            : pick("按住 \(multiZoneModifierName(settings.multiZoneModifier)) 扫过可合并多格", "Hold \(multiZoneModifierName(settings.multiZoneModifier)) to merge")
        return "\(cancelTip) • \(mergeTip)"
    }

    // MARK: - Layout Editor

    var editorTitle: String { pick("ZoneSnap 区域编辑器", "ZoneSnap Editor") }
    var editorStartFromScratch: String { pick("从零开始自定义", "Start From Scratch") }
    var editorNewBlankGrid: String { pick("新建空白整屏（单格开始切分）", "New Blank Grid (1 Full Zone to Split)") }
    var editorNewFreeform: String { pick("新建自由画布（自由拖拽绘制区域）", "New Freeform Canvas (Drag & Draw Zones)") }
    var editorTemplatesSection: String { pick("内置模板与已保存布局", "Templates & Saved Layouts") }
    var editorLayoutNamePlaceholder: String { pick("布局名称", "Layout Name") }
    var editorDeleteCustomHelp: String { pick("删除此自定义布局", "Delete this custom layout") }
    var editorAddZone: String { pick("添加区域", "Add Zone") }
    var editorSaveAndApply: String { pick("保存并应用", "Save & Apply") }
    func editorGapLabel(_ pt: Int) -> String { pick("间距：\(pt)pt", "Gap: \(pt)pt") }
    func editorPaddingLabel(_ pt: Int) -> String { pick("外边距：\(pt)pt", "Padding: \(pt)pt") }
    func editorZoneLabelTitle(_ index: Int) -> String { pick("区域 \(index) 备注名：", "Zone \(index) Label:") }
    var editorZoneLabelPlaceholder: String { pick("选填（如：代码、微信）", "Optional (e.g. IDE, Chat)") }
    var editorBottomTip: String {
        pick("拖动区域主体移动 • 拖动四边/白色圆角或蓝色分割线缩放 • 在空白背景拖拽直接画新区域", "Drag zone to move • Drag edges/corners or blue dividers to resize • Drag blank background to draw a new zone")
    }
    var editorSplitLR: String { pick("左右切分", "Split L/R") }
    var editorSplitTB: String { pick("上下切分", "Split T/B") }
    var editorDuplicateZoneHelp: String { pick("复制区域", "Duplicate zone") }
    var editorDeleteZoneHelp: String { pick("删除区域", "Delete zone") }
    var editorDeleteZoneButton: String { pick("删除", "Delete") }
    var editorSnapModeLabel: String { pick("拖动精度：", "Snap:") }
    var editorSnapFree: String { pick("自由拖动 (1px)", "Free (1px)") }
    var editorSnapCustomPx: String { pick("自定义像素", "Custom px") }
    var editorSnapPercent5: String { pick("5% 网格", "5% Grid") }
    var editorPxStepPlaceholder: String { pick("像素步进", "px step") }
    func editorCustomCopyName(_ base: String) -> String {
        pick("\(base)（自定义）", "\(base) (Custom)")
    }
    func editorDefaultCustomName(_ count: Int) -> String {
        pick("自定义布局 \(count)", "Custom Layout \(count)")
    }
    func editorDefaultFreeformName(_ count: Int) -> String {
        pick("自由画布 \(count)", "Freeform \(count)")
    }

    // MARK: - Memory Inspector

    var memoryWindowTitle: String { pick("ZoneSnap — 窗口记忆与工作区快照", "ZoneSnap — Memory & Snapshots") }
    func memoryDisplayProfile(_ names: String) -> String {
        pick("当前屏幕组合：\(names)", "Display Profile: \(names)")
    }
    func memorySummary(bindings: Int, snapshots: Int) -> String {
        pick("已记忆 \(bindings) 个窗口预留位 • \(snapshots) 个命名快照", "\(bindings) remembered window slot\(bindings == 1 ? "" : "s") • \(snapshots) saved snapshot\(snapshots == 1 ? "" : "s")")
    }
    func memoryTabSlots(_ count: Int) -> String { pick("已记忆预留位（\(count)）", "Remembered Slots (\(count))") }
    func memoryTabSnapshots(_ count: Int) -> String { pick("工作区快照（\(count)）", "Snapshots (\(count))") }
    var memoryEmptyTitle: String { pick("还没有已记忆的窗口", "No Remembered Windows Yet") }
    func memoryEmptySubtitle(trigger: TriggerModifier) -> String {
        pick(
            "按住 \(triggerModifierName(trigger)) 并将任意窗口拖进区域网格，\nZoneSnap 会自动记住它的位置并为其保留预留空位。",
            "Hold \(triggerModifierName(trigger)) and drag any window into a Zone.\nZoneSnap will remember its slot automatically and keep it reserved."
        )
    }
    var memoryStatusActive: String { pick("已打开", "Active") }
    var memoryStatusReserved: String { pick("预留空位", "Reserved Empty Slot") }
    var memoryLegend: String {
        pick("绿点 = 当前已打开 • 橙点 = 应用未打开（为其保留空位，打开后自动归位）", "Green = Open now • Orange = Closed (slot stays reserved until launched)")
    }
    var memoryClearAll: String { pick("清空当前屏幕记忆", "Clear All Memory") }
    var memorySnapshotInputPlaceholder: String {
        pick("输入快照名称（如：写代码、会议模式、写作）", "Snapshot name (e.g. Coding, Meeting, Writing)")
    }
    var memorySaveCurrentWorkspace: String { pick("保存当前工作区", "Save Current Workspace") }
    var memoryNoSnapshotsTitle: String { pick("还没有命名工作区快照", "No Named Snapshots Yet") }
    var memoryNoSnapshotsSubtitle: String {
        pick("为不同工作场景保存命名快照，随时一键切换并恢复布局。", "Save named presets for different workflows and switch back anytime.")
    }
    func memorySnapshotMeta(count: Int, dateText: String) -> String {
        pick("\(count) 个窗口预留位 • 保存于 \(dateText)", "\(count) window slots • Saved \(dateText)")
    }
    var memoryRestoreButton: String { pick("恢复", "Restore") }
    func memoryZoneLabel(_ indices: String) -> String { pick("区域 \(indices)", "Zone \(indices)") }
    var memoryRelativeRect: String { pick("相对比例区域", "Relative Rect") }

    // MARK: - Toast HUD Messages

    var toastAccessibilityTitle: String { pick("已授予辅助功能权限", "Accessibility Granted") }
    var toastAccessibilitySubtitle: String { pick("ZoneSnap 已就绪", "ZoneSnap is ready") }
    var toastStartupRestore: String { pick("开机布局已恢复", "Startup Restore") }
    var toastDisplayRestored: String { pick("已切换显示器布局", "Display Profile Restored") }
    var toastSnapBackDefault: String { pick("一键归位完成", "SnapBack") }
    var toastNoMemoryTitle: String { pick("暂无已记忆的窗口", "No Remembered Zones Yet") }
    func toastNoMemorySubtitle(trigger: TriggerModifier) -> String {
        pick("按住 \(triggerModifierName(trigger)) 拖动窗口到网格即可自动记忆", "Hold \(triggerModifierName(trigger)) & drag windows to remember them")
    }
    func toastRestoreSubtitle(restored: Int, reservedEmpty: Int) -> String {
        if reservedEmpty > 0 {
            return pick("已归位 \(restored) 个窗口 • \(reservedEmpty) 个空位预留中", "\(restored) restored • \(reservedEmpty) slot\(reservedEmpty == 1 ? "" : "s") reserved")
        }
        return pick("已将 \(restored) 个窗口归位到对应区域", "\(restored) window\(restored == 1 ? "" : "s") snapped into place")
    }
    var toastSnapshotSavedTitle: String { pick("快照已保存", "Snapshot Saved") }
    func toastSnapshotSavedSubtitle(name: String, count: Int) -> String {
        pick("「\(name)」（共 \(count) 个预留位）", "\"\(name)\" (\(count) remembered slots)")
    }
    func toastRestoredSnapshotTitle(_ name: String) -> String {
        pick("已恢复「\(name)」", "Restored \"\(name)\"")
    }
    var toastNoOriginalSizeTitle: String { pick("暂无吸附前尺寸记录", "No Original Size Recorded") }
    var toastNoOriginalSizeSubtitle: String { pick("请先将此窗口吸附到区域网格中", "Snap this window into a zone first") }
    var toastRestoredOriginalTitle: String { pick("已还原原始窗口", "Restored Original Window") }
    func toastRestoredOriginalSubtitle(_ appName: String) -> String {
        pick("\(appName) 已恢复到吸附前的大小和位置", "\(appName) returned to pre-snap size & position")
    }
    var toastUnsnapSizePosTitle: String { pick("已恢复原大小与位置", "Restored Size & Position") }
    func toastUnsnapSizePosSubtitle(_ appName: String) -> String {
        pick("\(appName) • 随时按 ⌃⌥R 一键归位", "\(appName) • Press ⌃⌥R anytime to SnapBack")
    }
    func toastAppSnappedBackTitle(_ appName: String) -> String {
        pick("\(appName) 已自动归位", "\(appName) Snapped Back")
    }
    var toastAppSnappedBackSubtitle: String { pick("已放入预留区域", "Placed into its reserved zone") }
    var toastLayoutAppliedTitle: String { pick("区域布局已应用", "Layout Applied") }
}
