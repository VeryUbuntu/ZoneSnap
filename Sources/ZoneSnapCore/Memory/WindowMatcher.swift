import Foundation

/// A resolved assignment pairing a live window with its remembered Zone binding.
public struct WindowMatchResult: Equatable, Sendable {
    public let window: LiveWindowInfo
    public let binding: WindowZoneBinding
    public let score: Int

    public init(window: LiveWindowInfo, binding: WindowZoneBinding, score: Int) {
        self.window = window
        self.binding = binding
        self.score = score
    }
}

/// Multi-tier matching engine that pairs currently open windows to remembered `WindowZoneBinding`s.
///
/// Key SnapBack invariant:
/// - Matching is strictly 1-to-1 within each `bundleIdentifier`.
/// - If a remembered app is not currently open, its binding remains unclaimed (preserving its empty zone).
/// - If a brand-new unremembered app is open, it produces no match (leaving it free for the user to place).
public enum WindowMatcher {
    public static func match(
        windows: [LiveWindowInfo],
        bindings: [WindowZoneBinding]
    ) -> [WindowMatchResult] {
        var results: [WindowMatchResult] = []
        let windowsByBundle = Dictionary(grouping: windows, by: \.bundleIdentifier)
        let bindingsByBundle = Dictionary(grouping: bindings, by: \.bundleIdentifier)

        for (bundleID, appWindows) in windowsByBundle {
            guard let appBindings = bindingsByBundle[bundleID], !appBindings.isEmpty else {
                continue
            }

            // Build all candidate (windowIdx, bindingIdx, score) pairs and greedily pick highest scores.
            struct Candidate {
                let winOffset: Int
                let bindOffset: Int
                let score: Int
                let updatedAt: Date
            }

            var candidates: [Candidate] = []
            for (wIdx, window) in appWindows.enumerated() {
                for (bIdx, binding) in appBindings.enumerated() {
                    let s = similarityScore(window: window, binding: binding)
                    candidates.append(
                        Candidate(
                            winOffset: wIdx,
                            bindOffset: bIdx,
                            score: s,
                            updatedAt: binding.updatedAt
                        )
                    )
                }
            }

            candidates.sort { lhs, rhs in
                if lhs.score != rhs.score {
                    return lhs.score > rhs.score
                }
                return lhs.updatedAt > rhs.updatedAt
            }

            var usedWindows = Set<Int>()
            var usedBindings = Set<Int>()

            for candidate in candidates {
                guard !usedWindows.contains(candidate.winOffset),
                      !usedBindings.contains(candidate.bindOffset) else {
                    continue
                }
                usedWindows.insert(candidate.winOffset)
                usedBindings.insert(candidate.bindOffset)
                results.append(
                    WindowMatchResult(
                        window: appWindows[candidate.winOffset],
                        binding: appBindings[candidate.bindOffset],
                        score: candidate.score
                    )
                )
            }
        }

        return results
    }

    /// Computes a deterministic score indicating how closely `window` matches `binding`.
    public static func similarityScore(
        window: LiveWindowInfo,
        binding: WindowZoneBinding
    ) -> Int {
        guard window.bundleIdentifier == binding.bundleIdentifier else { return 0 }
        var score = 20

        let winTitle = normalizeTitle(window.title)
        let patTitle = normalizeTitle(binding.titlePattern)

        if !winTitle.isEmpty && !patTitle.isEmpty {
            if winTitle == patTitle {
                score += 80
            } else if winTitle.contains(patTitle) || patTitle.contains(winTitle) {
                score += 55
            } else {
                // Compare trailing/leading tokens (e.g. "file.swift — MyProject" in VS Code / Xcode)
                let winTokens = titleTokens(winTitle)
                let patTokens = titleTokens(patTitle)
                let overlap = winTokens.intersection(patTokens)
                if !overlap.isEmpty {
                    let ratio = Double(overlap.count) / Double(max(winTokens.count, patTokens.count))
                    score += Int((ratio * 45.0).rounded())
                }
            }
        }

        if window.windowIndex == binding.windowIndex {
            score += 20
        }

        return score
    }

    /// Finds the best existing binding to update when a user re-snaps a window,
    /// avoiding duplicate memory entries for the same window.
    public static func findExistingBindingIndex(
        for window: LiveWindowInfo,
        in bindings: [WindowZoneBinding]
    ) -> Int? {
        let appBindings = bindings.enumerated().filter { $0.element.bundleIdentifier == window.bundleIdentifier }
        guard !appBindings.isEmpty else { return nil }

        // If the app only has one remembered binding and this is window 0, update it directly
        // unless titles clearly indicate two distinct workspaces.
        let scored = appBindings.map { (offset: $0.offset, score: similarityScore(window: window, binding: $0.element)) }
            .sorted { $0.score > $1.score }

        guard let best = scored.first else { return nil }

        // Exact title or strong token match, or matching windowIndex
        if best.score >= 40 {
            return best.offset
        }
        if appBindings.count == 1 && window.windowIndex == 0 && bindings[best.offset].windowIndex == 0 {
            return best.offset
        }
        return nil
    }

    private static func normalizeTitle(_ title: String) -> String {
        title
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }

    private static func titleTokens(_ normalizedTitle: String) -> Set<String> {
        let separators = CharacterSet(charactersIn: " -—–|:/\\()[]")
        let parts = normalizedTitle
            .components(separatedBy: separators)
            .filter { $0.count >= 2 }
        return Set(parts)
    }
}
