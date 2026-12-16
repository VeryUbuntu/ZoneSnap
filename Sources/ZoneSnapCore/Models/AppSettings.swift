import Foundation

public enum AppLanguage: String, Codable, CaseIterable, Identifiable, Sendable {
    case system
    case zhHans = "zh-Hans"
    case en

    public var id: String { rawValue }
}

public enum TriggerModifier: String, Codable, CaseIterable, Identifiable, Sendable {
    case shift
    case option
    case control
    case command
    case always

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .shift: return "Shift (⇧)"
        case .option: return "Option (⌥)"
        case .control: return "Control (⌃)"
        case .command: return "Command (⌘)"
        case .always: return "Always while dragging"
        }
    }
}

public enum MultiZoneModifier: String, Codable, CaseIterable, Identifiable, Sendable {
    case option
    case control
    case command

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .option: return "Option (⌥)"
        case .control: return "Control (⌃)"
        case .command: return "Command (⌘)"
        }
    }
}

/// Controls what happens when a previously snapped window is dragged out of its zone without snapping to another zone.
public enum UnsnapBehavior: String, Codable, CaseIterable, Identifiable, Sendable {
    case restoreSizeOnly
    case restoreSizeAndPosition
    case keepZoneSize

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .restoreSizeOnly:
            return "Restore original size (keep dropped position)"
        case .restoreSizeAndPosition:
            return "Restore original size & position"
        case .keepZoneSize:
            return "Keep zone size"
        }
    }
}

public struct AppSettings: Codable, Equatable, Sendable {
    /// UI language preference (follows macOS system language by default).
    public var language: AppLanguage
    /// Modifier key held while dragging a window to activate the Zone overlay.
    public var triggerModifier: TriggerModifier
    /// Additional modifier held while sweeping across multiple zones to merge them.
    public var multiZoneModifier: MultiZoneModifier
    /// Automatically merge adjacent zones when hovering directly on their shared border.
    public var enableEdgeMultiZoneMerge: Bool
    /// Behavior when dragging a window back out of a zone without snapping it to a new zone.
    public var unsnapBehavior: UnsnapBehavior
    /// Automatically remember a window's zone assignment whenever the user snaps it.
    public var autoRememberOnSnap: Bool
    /// Automatically snap already-open remembered windows when ZoneSnap starts (e.g. at login).
    public var autoRestoreOnLaunch: Bool
    /// Automatically restore remembered layout when displays are connected or disconnected.
    public var autoRestoreOnDisplayChange: Bool
    /// Automatically snap a remembered app into its reserved zone when the user launches it later.
    public var autoSnapNewlyLaunchedApps: Bool
    /// Show reserved app badges inside the Zone overlay while dragging.
    public var showReservedBadgesInOverlay: Bool
    /// Start ZoneSnap automatically at macOS login.
    public var launchAtLogin: Bool
    /// Bundle identifiers ignored by ZoneSnap.
    public var excludedBundleIDs: [String]

    public init(
        language: AppLanguage = .system,
        triggerModifier: TriggerModifier = .shift,
        multiZoneModifier: MultiZoneModifier = .option,
        enableEdgeMultiZoneMerge: Bool = true,
        unsnapBehavior: UnsnapBehavior = .restoreSizeOnly,
        autoRememberOnSnap: Bool = true,
        autoRestoreOnLaunch: Bool = true,
        autoRestoreOnDisplayChange: Bool = true,
        autoSnapNewlyLaunchedApps: Bool = true,
        showReservedBadgesInOverlay: Bool = true,
        launchAtLogin: Bool = false,
        excludedBundleIDs: [String] = AppSettings.defaultExcludedBundleIDs
    ) {
        self.language = language
        self.triggerModifier = triggerModifier
        self.multiZoneModifier = multiZoneModifier
        self.enableEdgeMultiZoneMerge = enableEdgeMultiZoneMerge
        self.unsnapBehavior = unsnapBehavior
        self.autoRememberOnSnap = autoRememberOnSnap
        self.autoRestoreOnLaunch = autoRestoreOnLaunch
        self.autoRestoreOnDisplayChange = autoRestoreOnDisplayChange
        self.autoSnapNewlyLaunchedApps = autoSnapNewlyLaunchedApps
        self.showReservedBadgesInOverlay = showReservedBadgesInOverlay
        self.launchAtLogin = launchAtLogin
        self.excludedBundleIDs = excludedBundleIDs
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        language = try c.decodeIfPresent(AppLanguage.self, forKey: .language) ?? .system
        triggerModifier = try c.decodeIfPresent(TriggerModifier.self, forKey: .triggerModifier) ?? .shift
        multiZoneModifier = try c.decodeIfPresent(MultiZoneModifier.self, forKey: .multiZoneModifier) ?? .option
        enableEdgeMultiZoneMerge = try c.decodeIfPresent(Bool.self, forKey: .enableEdgeMultiZoneMerge) ?? true
        unsnapBehavior = try c.decodeIfPresent(UnsnapBehavior.self, forKey: .unsnapBehavior) ?? .restoreSizeOnly
        autoRememberOnSnap = try c.decodeIfPresent(Bool.self, forKey: .autoRememberOnSnap) ?? true
        autoRestoreOnLaunch = try c.decodeIfPresent(Bool.self, forKey: .autoRestoreOnLaunch) ?? true
        autoRestoreOnDisplayChange = try c.decodeIfPresent(Bool.self, forKey: .autoRestoreOnDisplayChange) ?? true
        autoSnapNewlyLaunchedApps = try c.decodeIfPresent(Bool.self, forKey: .autoSnapNewlyLaunchedApps) ?? true
        showReservedBadgesInOverlay = try c.decodeIfPresent(Bool.self, forKey: .showReservedBadgesInOverlay) ?? true
        launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? false
        excludedBundleIDs = try c.decodeIfPresent([String].self, forKey: .excludedBundleIDs) ?? AppSettings.defaultExcludedBundleIDs
    }

    public static let defaultExcludedBundleIDs: [String] = [
        "com.apple.Spotlight",
        "com.apple.notificationcenterui",
        "com.apple.controlcenter",
        "com.apple.SystemUIServer",
        "com.zonesnap.app"
    ]
}
