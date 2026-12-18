import KawarimiCore
import KawarimiHengeCore
import SwiftUI

/// Scenario browser. Lists `kawarimi-scenarios.json` entries fetched from `GET …/__kawarimi/scenarios`,
/// supports bulk enable/disable per scenario, and opens individual rows in the detail column on tap.
struct ScenarioBrowserView: View {
    let scenarios: [KawarimiScenario]
    let overrides: [MockOverride]
    let pathPrefix: String
    let selectedRowId: MockOverrideRowID?
    let isApplyingBulk: Bool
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
        if items.isEmpty {
            scenariosEmptyState
        } else {
            scenarioList
        }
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
                Section {
                    // A section header stays one line tall, so a wrapped description draws over the first case.
                    ScenarioSectionHeader(
                        item: item,
                        bulkState: item.bulkState,
                        isApplyingBulk: isApplyingBulk,
                        onEnable: { resetBody in
                            onEnableScenario(item.scenario, resetBody)
                        },
                        onDisable: {
                            onDisableScenario(item.scenario)
                        }
                    )
                    .listRowInsets(EdgeInsets(top: 12, leading: 16, bottom: 8, trailing: 16))
                    .listRowBackground(ExplorerPalette.surface)
                    .listRowSeparator(.hidden)
                    .buttonStyle(.borderless)

                    ForEach(item.caseItems) { caseItem in
                        ScenarioCaseRowView(
                            caseItem: caseItem,
                            isSelected: selectedRowId == caseItem.scenarioCase.rowId,
                            canNavigate: canNavigateToOverride(caseItem.scenarioCase.rowId),
                            onNavigateToOverride: onNavigateToOverride
                        )
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                        .listRowBackground(ExplorerListRowCardBackground())
                    }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(ExplorerPalette.surface)
    }
}

private struct ScenarioSectionHeader: View {
    let item: ScenarioBrowserItem
    let bulkState: ScenarioBulkState
    let isApplyingBulk: Bool
    let onEnable: (Bool) -> Void
    let onDisable: () -> Void

    private var canInteract: Bool {
        bulkState.targetCount > 0 && !isApplyingBulk
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 8) {
                Text(item.scenario.scenarioId)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)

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

            if let description = item.displayDescription {
                Text(description)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    #if os(macOS)
                    .help(description)
                    #endif
            }

            HStack(spacing: 6) {
                Text("initial: \(item.scenario.initial)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                if bulkState.targetCount > 0 {
                    Text("\(bulkState.enabledTargetCount)/\(bulkState.targetCount) enabled")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(
                            bulkState.isFullyEnabled ? ExplorerPalette.linkAccent : .secondary
                        )
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
