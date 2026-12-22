import HTTPTypes
import KawarimiCore
import KawarimiHengeCore
import SwiftUI

#if canImport(UIKit)
import UIKit
#endif
#if canImport(AppKit) && !os(iOS)
import AppKit
#endif

struct ExplorerListHeader: View {
    let meta: any SpecMetaProviding
    let horizontalMargin: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("AVAILABLE ENDPOINTS")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.secondary)
                .tracking(0.6)
            Text("API: \(meta.title) v\(meta.version)")
                .font(.caption)
                .foregroundStyle(.tertiary)
            if let overview = MetaPresentation.apiDescription(for: meta) {
                Text(overview)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
        .textCase(nil)
        .frame(maxWidth: .infinity, alignment: .leading)
        .listRowInsets(EdgeInsets(top: 8, leading: horizontalMargin, bottom: 4, trailing: horizontalMargin))
    }
}

struct ExplorerTopInset: View {
    let serverURL: String
    @Binding var searchText: String
    let explorerTightVertical: Bool
    let horizontalMargin: CGFloat
    let onReloadFromDisk: () -> Void
    let isReloadingFromDisk: Bool
    let reloadNoticeMessage: String?
    let onRequestResetAll: () -> Void
    var showsInlineSearch: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: explorerTightVertical ? 8 : 12) {
                serverStatusCard
                if showsInlineSearch {
                    searchField
                }
            }
            .padding(.horizontal, horizontalMargin)
            .padding(.top, explorerTightVertical ? 4 : 8)
            .padding(.bottom, explorerTightVertical ? 6 : 10)
            Divider()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Rectangle().fill(ExplorerPalette.surface))
    }

    private var serverStatusCard: some View {
        VStack(alignment: .leading, spacing: explorerTightVertical ? 8 : 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "network")
                    .font(.body.weight(.medium))
                    .foregroundStyle(ExplorerPalette.linkAccent)
                Text(serverURL)
                    .font(.body.monospaced())
                    .foregroundStyle(ExplorerPalette.linkAccent)
                    .lineLimit(explorerTightVertical ? 2 : 3)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
                Spacer(minLength: 0)
            }
            .padding(explorerTightVertical ? 8 : 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(ExplorerPalette.surfaceElevated)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(ExplorerPalette.groupedFieldStroke, lineWidth: 1)
                    .allowsHitTesting(false)
            )

            Button {
                onReloadFromDisk()
            } label: {
                Label("Reload kawarimi.json", systemImage: "arrow.clockwise.doc")
                    .font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(explorerTightVertical ? .small : .regular)
            .disabled(isReloadingFromDisk)

            Button {
                onRequestResetAll()
            } label: {
                Label("Reset all overrides", systemImage: "arrow.counterclockwise")
                    .font(.subheadline.weight(.medium))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(.secondary)
            .controlSize(explorerTightVertical ? .small : .regular)
            .disabled(isReloadingFromDisk)

            if let reloadNoticeMessage {
                Text(reloadNoticeMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField("Search endpoints, methods, or descriptions", text: $searchText)
                .textFieldStyle(.plain)
        }
        .padding(explorerTightVertical ? 8 : 12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(ExplorerPalette.surfaceElevated)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(ExplorerPalette.groupedFieldStroke, lineWidth: 1)
                .allowsHitTesting(false)
        )
    }
}

struct EndpointRowView: View {
    let item: SpecEndpointItem
    let statusCode: Int
    let exampleCaption: String?
    let hasUnsavedDraft: Bool
    /// True when the server has two or more `isEnabled` overrides for this OpenAPI operation (ambiguous primary).
    let showMultipleActiveMocksWarning: Bool
    let showChevron: Bool

    private var endpoint: any SpecEndpointProviding { item.endpoint }

    private var rowPathForeground: Color {
        #if os(macOS)
        Color(nsColor: .labelColor)
        #else
        Color(UIColor.label)
        #endif
    }

    private var rowCaptionTertiaryForeground: Color {
        #if os(macOS)
        Color(nsColor: .tertiaryLabelColor)
        #else
        Color(UIColor.tertiaryLabel)
        #endif
    }

    private var rowSecondaryForeground: Color {
        #if os(macOS)
        Color(nsColor: .secondaryLabelColor)
        #else
        Color(UIColor.secondaryLabel)
        #endif
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text(endpoint.method.rawValue.uppercased())
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(HTTPMethodBadgeColor.fill(for: endpoint.method), in: RoundedRectangle(cornerRadius: 6, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                Text(endpoint.path)
                    .font(.system(.body, design: .monospaced))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .foregroundStyle(rowPathForeground)
                if let exampleCaption {
                    Text(exampleCaption)
                        .font(.caption2)
                        .foregroundStyle(rowCaptionTertiaryForeground)
                        .lineLimit(1)
                }
                if let tags = TagsPresentation.displayTags(for: endpoint) {
                    Text(tags.joined(separator: " · "))
                        .font(.caption2)
                        .foregroundStyle(rowSecondaryForeground)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 8) {
                if showMultipleActiveMocksWarning {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                        .help("Multiple enabled mocks exist for this operation; server uses the first after server ordering.")
                        .accessibilityLabel("Warning: multiple enabled mocks for this operation")
                }
                if hasUnsavedDraft {
                    Text("Unsaved")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.orange)
                }
                Group {
                    if statusCode == -1 {
                        Text(ResponseChip.specChipLabel)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(rowSecondaryForeground)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .accessibilityLabel(ResponseChip.specChipLabel)
                            .accessibilityHint(ResponseChip.specChipAccessibilityHint)
                    } else {
                        Text("\(statusCode)")
                            .font(.caption.monospaced().weight(.semibold))
                            .foregroundStyle(rowPathForeground)
                            .accessibilityLabel("Primary mock status \(statusCode)")
                    }
                }
                .frame(minWidth: statusCode == -1 ? 128 : 52, alignment: .trailing)
                if showChevron {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(rowCaptionTertiaryForeground)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }
}
