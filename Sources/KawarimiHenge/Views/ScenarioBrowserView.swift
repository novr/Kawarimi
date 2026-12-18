import KawarimiCore
import KawarimiHengeCore
import SwiftUI

struct OpenedScenario: Hashable {
    var scenarioId: String
}

enum ScenarioDrilldown {
    /// Push `OpenedScenario` on the enclosing untyped `NavigationStack` (split sidebar).
    case parentStack
    /// Compact layout already owns a typed path. The parent pushes `CompactRoute.scenario`.
    case compact((String) -> Void)
}

/// Scenario browser. The Scenarios tab lists one row per scenario; opening a row shows that scenario's cases.
struct ScenarioBrowserView: View {
    let scenarios: [KawarimiScenario]
    let overrides: [MockOverride]
    let pathPrefix: String
    let selectedRowId: MockOverrideRowID?
    let isApplyingBulk: Bool
    let drilldown: ScenarioDrilldown
    let canNavigateToOverride: (MockOverrideRowID) -> Bool
    let onNavigateToOverride: (MockOverrideRowID) -> Void
    let onEnableScenario: (KawarimiScenario, Bool) -> Void
    let onDisableScenario: (KawarimiScenario) -> Void

    private var items: [ScenarioBrowserItem] {
        ScenarioBrowserPresentation.items(
            from: scenarios,
            overrides: overrides,
            pathPrefix: pathPrefix
        )
    }

    var body: some View {
        Group {
            if items.isEmpty {
                scenariosEmptyState
            } else {
                scenarioList
            }
        }
        .modifier(ScenarioStackDestination(
            drilldown: drilldown,
            scenarios: scenarios,
            overrides: overrides,
            pathPrefix: pathPrefix,
            selectedRowId: selectedRowId,
            isApplyingBulk: isApplyingBulk,
            canNavigateToOverride: canNavigateToOverride,
            onNavigateToOverride: onNavigateToOverride,
            onEnableScenario: onEnableScenario,
            onDisableScenario: onDisableScenario
        ))
    }

    private var scenariosEmptyState: some View {
        VStack(spacing: 8) {
            Image(systemName: "list.bullet.rectangle")
                .font(.largeTitle)
                .foregroundStyle(.tertiary)
            Text("No scenarios loaded")
                .font(.headline)
                .foregroundStyle(.secondary)
            Text("Add a `kawarimi-scenarios.json` beside `kawarimi.json` and reload.")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .multilineTextAlignment(.center)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var scenarioList: some View {
        List {
            ForEach(items) { item in
                ScenarioIndexRow(
                    item: item,
                    isApplyingBulk: isApplyingBulk,
                    drilldown: drilldown,
                    onEnableScenario: onEnableScenario,
                    onDisableScenario: onDisableScenario
                )
                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                .listRowBackground(ExplorerListRowCardBackground())
                .listRowSeparator(.hidden)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(ExplorerPalette.surface)
        .listRowSeparator(.hidden)
    }
}

private struct ScenarioStackDestination: ViewModifier {
    let drilldown: ScenarioDrilldown
    let scenarios: [KawarimiScenario]
    let overrides: [MockOverride]
    let pathPrefix: String
    let selectedRowId: MockOverrideRowID?
    let isApplyingBulk: Bool
    let canNavigateToOverride: (MockOverrideRowID) -> Bool
    let onNavigateToOverride: (MockOverrideRowID) -> Void
    let onEnableScenario: (KawarimiScenario, Bool) -> Void
    let onDisableScenario: (KawarimiScenario) -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        switch drilldown {
        case .parentStack:
            content.navigationDestination(for: OpenedScenario.self) { opened in
                ScenarioDetailView(
                    scenarioId: opened.scenarioId,
                    scenarios: scenarios,
                    overrides: overrides,
                    pathPrefix: pathPrefix,
                    selectedRowId: selectedRowId,
                    isApplyingBulk: isApplyingBulk,
                    canNavigateToOverride: canNavigateToOverride,
                    onNavigateToOverride: onNavigateToOverride,
                    onEnableScenario: onEnableScenario,
                    onDisableScenario: onDisableScenario
                )
            }
        case .compact:
            content
        }
    }
}

struct ScenarioDetailView: View {
    let scenarioId: String
    let scenarios: [KawarimiScenario]
    let overrides: [MockOverride]
    let pathPrefix: String
    let selectedRowId: MockOverrideRowID?
    let isApplyingBulk: Bool
    let canNavigateToOverride: (MockOverrideRowID) -> Bool
    let onNavigateToOverride: (MockOverrideRowID) -> Void
    let onEnableScenario: (KawarimiScenario, Bool) -> Void
    let onDisableScenario: (KawarimiScenario) -> Void

    private var item: ScenarioBrowserItem? {
        ScenarioBrowserPresentation.items(
            from: scenarios,
            overrides: overrides,
            pathPrefix: pathPrefix
        ).first { $0.id == scenarioId }
    }

    var body: some View {
        if let item {
            List {
                Section {
                    ScenarioDetailSummary(
                        item: item,
                        isApplyingBulk: isApplyingBulk,
                        onEnableScenario: onEnableScenario,
                        onDisableScenario: onDisableScenario
                    )
                    .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 8, trailing: 16))
                    .listRowBackground(ExplorerPalette.surface)
                    .listRowSeparator(.hidden)

                    ForEach(item.caseItems) { caseItem in
                        ScenarioCaseRowView(
                            caseItem: caseItem,
                            isSelected: selectedRowId == caseItem.scenarioCase.rowId,
                            canNavigate: canNavigateToOverride(caseItem.scenarioCase.rowId),
                            onNavigateToOverride: onNavigateToOverride
                        )
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                        .listRowBackground(ExplorerListRowCardBackground())
                        .listRowSeparator(.hidden)
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(ExplorerPalette.surface)
            .navigationTitle(item.scenario.scenarioId)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
        } else {
            ContentUnavailableView("Scenario unavailable", systemImage: "list.bullet.rectangle")
                .navigationTitle(scenarioId)
        }
    }
}

private struct ScenarioIndexRow: View {
    let item: ScenarioBrowserItem
    let isApplyingBulk: Bool
    let drilldown: ScenarioDrilldown
    let onEnableScenario: (KawarimiScenario, Bool) -> Void
    let onDisableScenario: (KawarimiScenario) -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            openControl
            ScenarioBulkControls(
                bulkState: item.bulkState,
                isApplyingBulk: isApplyingBulk,
                onEnable: { onEnableScenario(item.scenario, $0) },
                onDisable: { onDisableScenario(item.scenario) }
            )
        }
        .padding(.vertical, 4)
        .buttonStyle(.borderless)
    }

    @ViewBuilder
    private var openControl: some View {
        switch drilldown {
        case .parentStack:
            NavigationLink(value: OpenedScenario(scenarioId: item.id)) {
                summary
            }
            .buttonStyle(.plain)
        case .compact(let open):
            Button {
                open(item.id)
            } label: {
                summary
            }
            .buttonStyle(.plain)
        }
    }

    private var summary: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.scenario.scenarioId)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if let description = item.displayDescription {
                    Text(description)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        #if os(macOS)
                        .help(description)
                        #endif
                }
                if item.bulkState.targetCount > 0 {
                    Text("\(item.bulkState.enabledTargetCount)/\(item.bulkState.targetCount) enabled")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(
                            item.bulkState.isFullyEnabled ? ExplorerPalette.linkAccent : .secondary
                        )
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
    }
}

private struct ScenarioDetailSummary: View {
    let item: ScenarioBrowserItem
    let isApplyingBulk: Bool
    let onEnableScenario: (KawarimiScenario, Bool) -> Void
    let onDisableScenario: (KawarimiScenario) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let description = item.displayDescription {
                Text(description)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    #if os(macOS)
                    .help(description)
                    #endif
            }
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("initial: \(item.scenario.initial)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    if item.bulkState.targetCount > 0 {
                        Text("\(item.bulkState.enabledTargetCount)/\(item.bulkState.targetCount) enabled")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(
                                item.bulkState.isFullyEnabled ? ExplorerPalette.linkAccent : .secondary
                            )
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                ScenarioBulkControls(
                    bulkState: item.bulkState,
                    isApplyingBulk: isApplyingBulk,
                    onEnable: { onEnableScenario(item.scenario, $0) },
                    onDisable: { onDisableScenario(item.scenario) }
                )
            }
        }
        .buttonStyle(.borderless)
    }
}

private struct ScenarioBulkControls: View {
    let bulkState: ScenarioBulkState
    let isApplyingBulk: Bool
    let onEnable: (Bool) -> Void
    let onDisable: () -> Void

    private var canInteract: Bool {
        bulkState.targetCount > 0 && !isApplyingBulk
    }

    var body: some View {
        HStack(spacing: 4) {
            Button {
                if bulkState.isFullyEnabled {
                    onDisable()
                } else {
                    onEnable(false)
                }
            } label: {
                Text(bulkState.isFullyEnabled ? "Disable" : "Enable")
                    .font(.caption2.weight(.semibold))
            }
            .buttonStyle(.bordered)
            .controlSize(.mini)
            .disabled(!canInteract)

            Menu {
                Button("Enable (Keep Body)") {
                    onEnable(false)
                }
                Button("Enable & Reset Body") {
                    onEnable(true)
                }
                Divider()
                Button("Disable", role: .destructive) {
                    onDisable()
                }
                .disabled(!bulkState.anyResolvableEnabled)
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.caption)
            }
            #if os(macOS)
            .menuStyle(.borderlessButton)
            #endif
            .fixedSize()
            .disabled(!canInteract)
            .help("Scenario bulk override actions")
        }
    }
}

private struct ScenarioCaseRowView: View {
    let caseItem: ScenarioCaseItem
    let isSelected: Bool
    let canNavigate: Bool
    let onNavigateToOverride: (MockOverrideRowID) -> Void

    private var scenarioCase: KawarimiScenarioCase { caseItem.scenarioCase }

    var body: some View {
        Button {
            onNavigateToOverride(scenarioCase.rowId)
        } label: {
            caseRowContent
        }
        .buttonStyle(.plain)
        .disabled(!canNavigate)
        .help(
            canNavigate
                ? "Show override \(scenarioCase.rowId.rawValue) in the detail column"
                : "No matching override for this rowId"
        )
    }

    private var caseRowContent: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    if caseItem.isOverrideEnabled {
                        Circle()
                            .fill(.green)
                            .frame(width: 6, height: 6)
                            .accessibilityLabel("Enabled")
                    }
                    Text(scenarioCase.kawarimiId)
                        .font(.system(.caption, design: .monospaced).weight(.semibold))
                        .foregroundStyle(canNavigate ? .primary : .tertiary)
                    if caseItem.hasCustomBody {
                        Image(systemName: "doc.text")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .accessibilityLabel("Custom body")
                            .help("Has custom body")
                    }
                    if let next = scenarioCase.next {
                        Image(systemName: "arrow.right")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                        Text(next)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.secondary)
                    } else {
                        Image(systemName: "stop.fill")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
                HStack(spacing: 4) {
                    Text(scenarioCase.endpoint.method.uppercased())
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(HTTPMethodBadgeColor.fill(for: .init(scenarioCase.endpoint.method.uppercased()) ?? .get))
                                .opacity(canNavigate ? 1 : 0.45)
                        )
                    Text(scenarioCase.endpoint.path)
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .trailing, spacing: 3) {
                Text(scenarioCase.rowId.rawValue.prefix(8) + "…")
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .help("rowId: \(scenarioCase.rowId.rawValue)")
                if !canNavigate {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                } else if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption2)
                        .foregroundStyle(ExplorerPalette.linkAccent)
                } else {
                    Image(systemName: "sidebar.right")
                        .font(.caption2)
                        .foregroundStyle(ExplorerPalette.linkAccent)
                }
            }
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 8)
        .contentShape(Rectangle())
        .opacity(canNavigate ? 1 : 0.7)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isSelected ? ExplorerPalette.linkAccent.opacity(0.12) : .clear)
        )
    }
}
