import AppKit
import SwiftUI
import ZoneSnapCore

/// Window for inspecting & managing SnapBack remembered window slots and named workspace snapshots.
@MainActor
final class MemoryInspectorWindowController {
    private var window: NSWindow?
    private let coordinator: ZoneSnapCoordinator

    init(coordinator: ZoneSnapCoordinator) {
        self.coordinator = coordinator
    }

    func open() {
        if let window {
            window.title = coordinator.l10n.memoryWindowTitle
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            return
        }

        let viewModel = MemoryInspectorViewModel()
        let contentView = MemoryInspectorView(coordinator: coordinator, viewModel: viewModel) { [weak self] newTitle in
            self?.window?.title = newTitle
        }
        let w = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 700, height: 490),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        w.title = coordinator.l10n.memoryWindowTitle
        w.center()
        w.isReleasedWhenClosed = false
        w.contentView = NSHostingView(rootView: contentView)
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
        self.window = w
    }
}

@MainActor
private final class MemoryInspectorViewModel: ObservableObject {
    @Published var selectedTab: Int = 0
    @Published var newSnapshotName: String = ""
}

private struct MemoryInspectorView: View {
    @ObservedObject var coordinator: ZoneSnapCoordinator
    @ObservedObject var viewModel: MemoryInspectorViewModel
    let onTitleChanged: (String) -> Void

    var body: some View {
        let _ = coordinator.stateVersion
        let l10n = coordinator.l10n
        let topoKey = coordinator.displayManager.topologyKey
        let displays = coordinator.displayManager.displays
        let bindings = coordinator.store.bindings(forTopologyKey: topoKey)
        let snapshots = coordinator.store.state.snapshots.filter { $0.topologyKey == topoKey }
        let liveBundleIDs = coordinator.liveWindowBundleIDs()

        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(l10n.memoryDisplayProfile(displays.map(\.name).joined(separator: " + ")))
                        .font(.system(size: 13, weight: .semibold))
                    Text(l10n.memorySummary(bindings: bindings.count, snapshots: snapshots.count))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    coordinator.snapBackAll(showToastIfEmpty: true)
                } label: {
                    Label(l10n.menuSnapBackAll, systemImage: "arrow.uturn.backward.circle")
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(16)

            Divider()

            Picker("", selection: $viewModel.selectedTab) {
                Text(l10n.memoryTabSlots(bindings.count)).tag(0)
                Text(l10n.memoryTabSnapshots(snapshots.count)).tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            if viewModel.selectedTab == 0 {
                rememberedSlotsTab(bindings: bindings, displays: displays, topoKey: topoKey, liveBundleIDs: liveBundleIDs, l10n: l10n)
            } else {
                snapshotsTab(snapshots: snapshots, l10n: l10n)
            }
        }
        .frame(minWidth: 640, minHeight: 430)
        .onChange(of: coordinator.store.state.settings.language) { _, _ in
            onTitleChanged(coordinator.l10n.memoryWindowTitle)
        }
    }

    @ViewBuilder
    private func rememberedSlotsTab(
        bindings: [WindowZoneBinding],
        displays: [DisplayDescriptor],
        topoKey: String,
        liveBundleIDs: Set<String>,
        l10n: L10n
    ) -> some View {
        if bindings.isEmpty {
            VStack(spacing: 10) {
                Spacer()
                Image(systemName: "rectangle.dashed")
                    .font(.system(size: 36))
                    .foregroundStyle(.secondary)
                Text(l10n.memoryEmptyTitle)
                    .font(.headline)
                Text(l10n.memoryEmptySubtitle(trigger: coordinator.store.state.settings.triggerModifier))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Spacer()
            }
            .padding(24)
        } else {
            List {
                ForEach(bindings) { binding in
                    let isOpen = liveBundleIDs.contains(binding.bundleIdentifier)
                    let displayName = displays.first(where: { $0.uuid == binding.displayUUID })?.name ?? l10n.pick("显示器", "Display")
                    let zoneLabel = resolveZoneIndicesLabel(for: binding, displays: displays, l10n: l10n)

                    HStack(spacing: 12) {
                        Circle()
                            .fill(isOpen ? Color.green : Color.orange)
                            .frame(width: 9, height: 9)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(binding.appName)
                                    .font(.system(size: 13, weight: .semibold))
                                Text(isOpen ? l10n.memoryStatusActive : l10n.memoryStatusReserved)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(isOpen ? .green : .orange)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1)
                                    .background((isOpen ? Color.green : Color.orange).opacity(0.14), in: Capsule())
                            }
                            if !binding.titlePattern.isEmpty {
                                Text(binding.titlePattern)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }

                        Spacer()

                        VStack(alignment: .trailing, spacing: 2) {
                            Text(zoneLabel)
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            Text(displayName)
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }

                        Button(role: .destructive) {
                            coordinator.store.removeBinding(id: binding.id, topologyKey: topoKey)
                            coordinator.notifyStateChanged()
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                    }
                    .padding(.vertical, 4)
                }
            }

            HStack {
                Text(l10n.memoryLegend)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Spacer()
                Button(l10n.memoryClearAll, role: .destructive) {
                    coordinator.store.clearBindings(forTopologyKey: topoKey)
                    coordinator.notifyStateChanged()
                }
            }
            .padding(12)
        }
    }

    @ViewBuilder
    private func snapshotsTab(snapshots: [LayoutSnapshot], l10n: L10n) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                TextField(l10n.memorySnapshotInputPlaceholder, text: $viewModel.newSnapshotName)
                    .textFieldStyle(.roundedBorder)
                Button(l10n.memorySaveCurrentWorkspace) {
                    let trimmed = viewModel.newSnapshotName.trimmingCharacters(in: .whitespacesAndNewlines)
                    let fallback = l10n.pick("工作区 \(snapshots.count + 1)", "Workspace \(snapshots.count + 1)")
                    let name = trimmed.isEmpty ? fallback : trimmed
                    coordinator.saveSnapshot(named: name)
                    viewModel.newSnapshotName = ""
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 10)

            if snapshots.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "camera.on.rectangle")
                        .font(.system(size: 32))
                        .foregroundStyle(.secondary)
                    Text(l10n.memoryNoSnapshotsTitle)
                        .font(.headline)
                    Text(l10n.memoryNoSnapshotsSubtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
            } else {
                List {
                    ForEach(snapshots) { snapshot in
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(snapshot.name)
                                    .font(.system(size: 13, weight: .semibold))
                                Text(l10n.memorySnapshotMeta(
                                    count: snapshot.bindings.count,
                                    dateText: snapshot.createdAt.formatted(date: .abbreviated, time: .shortened)
                                ))
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button(l10n.memoryRestoreButton) {
                                coordinator.applySnapshot(snapshot)
                            }
                            .buttonStyle(.bordered)
                            Button(role: .destructive) {
                                coordinator.store.deleteSnapshot(id: snapshot.id)
                                coordinator.notifyStateChanged()
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
    }

    private func resolveZoneIndicesLabel(
        for binding: WindowZoneBinding,
        displays: [DisplayDescriptor],
        l10n: L10n
    ) -> String {
        let layout = coordinator.store.layout(byID: binding.layoutID)
            ?? displays.first(where: { $0.uuid == binding.displayUUID }).map { coordinator.activeLayout(for: $0) }
        if let layout {
            let indices = layout.zones
                .filter { binding.zoneIDs.contains($0.id) }
                .map { String($0.index) }
                .sorted()
            if !indices.isEmpty {
                return l10n.memoryZoneLabel(indices.joined(separator: "+"))
            }
        }
        return l10n.memoryRelativeRect
    }
}
