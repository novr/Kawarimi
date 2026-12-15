import KawarimiCore
import KawarimiHengeCore
import SwiftUI

#if canImport(UIKit)
import UIKit
#endif
#if canImport(AppKit) && !os(iOS)
import AppKit
#endif

struct DetailColumnHeaderView: View {
    let model: DetailColumnHeaderModel
    let actions: DetailColumnHeaderActions
    let bindings: DetailColumnHeaderBindings

    @State private var isResponseStatusHelpExpanded = false
    @State private var isOptionsExpanded = false
    @State private var isEndpointInfoExpanded = false

    private var endpoint: any SpecEndpointProviding { model.endpointItem.endpoint }

    var body: some View {
        VStack(alignment: .leading, spacing: model.tightVertical ? 12 : 20) {
            if model.compactHierarchy {
                compactHeaderBody
            } else {
                operationIdSection
                rowIdSection
                tagsDocumentationSection
                parametersDocumentationSection
                requestBodiesDocumentationSection
                securityDocumentationSection
                detailTopChrome
                if model.showResponseBodyHeading {
                    responseBodyHeading
                }
            }
        }
        .padding(model.tightVertical ? 10 : 16)
        .padding(.bottom, 12)
    }

    @ViewBuilder
    private var compactHeaderBody: some View {
        unsavedBadgeIfNeeded
        responseStatusSection(collapsibleHelp: true)
        selectedResponseDocumentationSection
        if model.showResponseBodyHeading {
            compactResponseBodyCard
        }
        compactOptionsDisclosure
        compactEndpointInfoDisclosure
    }

    @ViewBuilder
    private var operationIdSection: some View {
        VStack(alignment: .leading, spacing: model.tightVertical ? 6 : 8) {
            Text("OPERATION ID")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.secondary)
                .tracking(0.6)
            Text(endpoint.operationId)
                .font(.caption.monospaced())
                .foregroundStyle(.primary)
                .textSelection(.enabled)
        }
        .padding(model.tightVertical ? 10 : 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(ExplorerPalette.surfaceElevated)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(ExplorerPalette.groupedFieldStroke, lineWidth: 1)
                .allowsHitTesting(false)
        )
    }

    @ViewBuilder
    private var rowIdSection: some View {
        if let rowId = model.persistedRowId {
            VStack(alignment: .leading, spacing: model.tightVertical ? 6 : 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text("ROW ID")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.secondary)
                        .tracking(0.6)
                    Spacer()
                    Button {
                        copyRowIdToPasteboard(rowId)
                    } label: {
                        Label("Copy", systemImage: "doc.on.doc")
                    }
                    .buttonStyle(.borderless)
                    .font(.caption)
                }
                Text(rowId)
                    .font(.caption.monospaced())
                    .foregroundStyle(.primary)
                    .textSelection(.enabled)
            }
            .padding(model.tightVertical ? 10 : 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(ExplorerPalette.surfaceElevated)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(ExplorerPalette.groupedFieldStroke, lineWidth: 1)
                    .allowsHitTesting(false)
            )
        }
    }

    @ViewBuilder
    private var tagsDocumentationSection: some View {
        if let tags = TagsPresentation.displayTags(for: endpoint) {
            VStack(alignment: .leading, spacing: model.tightVertical ? 8 : 10) {
                Text("TAGS")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
                    .tracking(0.6)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(tags, id: \.self) { tag in
                            Text(tag)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.primary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule(style: .continuous)
                                        .fill(ExplorerPalette.subtleAccentFill)
                                )
                                .textSelection(.enabled)
                        }
                    }
                }
            }
            .padding(model.tightVertical ? 10 : 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(ExplorerPalette.surfaceElevated)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(ExplorerPalette.groupedFieldStroke, lineWidth: 1)
                    .allowsHitTesting(false)
            )
        }
    }

    @ViewBuilder
    private var parametersDocumentationSection: some View {
        if let lines = ParametersPresentation.displayLines(for: endpoint) {
            VStack(alignment: .leading, spacing: model.tightVertical ? 8 : 10) {
                Text("PARAMETERS")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
                    .tracking(0.6)
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.caption.monospaced())
                            .foregroundStyle(.primary)
                            .textSelection(.enabled)
                    }
                }
            }
            .padding(model.tightVertical ? 10 : 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(ExplorerPalette.surfaceElevated)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(ExplorerPalette.groupedFieldStroke, lineWidth: 1)
                    .allowsHitTesting(false)
            )
        }
    }

    @ViewBuilder
    private var requestBodiesDocumentationSection: some View {
        if let lines = RequestBodiesPresentation.displayLines(for: endpoint) {
            VStack(alignment: .leading, spacing: model.tightVertical ? 8 : 10) {
                Text("REQUEST BODY")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
                    .tracking(0.6)
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.caption.monospaced())
                            .foregroundStyle(.primary)
                            .textSelection(.enabled)
                    }
                }
            }
            .padding(model.tightVertical ? 10 : 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(ExplorerPalette.surfaceElevated)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(ExplorerPalette.groupedFieldStroke, lineWidth: 1)
                    .allowsHitTesting(false)
            )
        }
    }

    @ViewBuilder
    private var securityDocumentationSection: some View {
        if model.securityPresentation.hasContent {
            VStack(alignment: .leading, spacing: model.tightVertical ? 8 : 10) {
                Text("SECURITY")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
                    .tracking(0.6)
                if model.securityPresentation.requirementLines.isEmpty {
                    Text("No security requirement for this operation.")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                } else if model.securityPresentation.requirementLines.count == 1 {
                    Text(model.securityPresentation.requirementLines[0])
                        .font(.caption.monospaced())
                        .foregroundStyle(.primary)
                        .textSelection(.enabled)
                } else {
                    Text("Satisfy one of:")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(model.securityPresentation.requirementLines.enumerated()), id: \.offset) { _, line in
                            Text(line)
                                .font(.caption.monospaced())
                                .foregroundStyle(.primary)
                                .textSelection(.enabled)
                        }
                    }
                }
                if !model.securityPresentation.schemeDetails.isEmpty {
                    DisclosureGroup("Scheme definitions") {
                        VStack(alignment: .leading, spacing: 8) {
                            ForEach(model.securityPresentation.schemeDetails) { detail in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(detail.name)
                                        .font(.caption.weight(.semibold))
                                    Text(detail.summary)
                                        .font(.caption.monospaced())
                                        .foregroundStyle(.secondary)
                                    if let description = detail.description, !description.isEmpty {
                                        Text(description)
                                            .font(.caption2)
                                            .foregroundStyle(.tertiary)
                                    }
                                }
                            }
                        }
                        .padding(.top, 4)
                    }
                    .font(.caption.weight(.medium))
                }
            }
            .padding(model.tightVertical ? 10 : 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(ExplorerPalette.surfaceElevated)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(ExplorerPalette.groupedFieldStroke, lineWidth: 1)
                    .allowsHitTesting(false)
            )
        }
    }

    @ViewBuilder
    private var detailTopChrome: some View {
        unsavedBadgeIfNeeded
        responseStatusSection(collapsibleHelp: false)
        selectedResponseDocumentationSection
        responseDelaySection
        failureProfileSection
    }

    @ViewBuilder
    private var unsavedBadgeIfNeeded: some View {
        if model.hasUnsavedChanges {
            HStack {
                Text("Not saved")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.orange.opacity(0.15), in: Capsule())
                Spacer(minLength: 0)
            }
        }
    }

    private func responseStatusSection(collapsibleHelp: Bool) -> some View {
        VStack(alignment: .leading, spacing: model.tightVertical ? 6 : 8) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: model.tightVertical ? 4 : 6) {
                    HStack(spacing: 6) {
                        Text("RESPONSE STATUS")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.secondary)
                            .tracking(0.6)
                        if collapsibleHelp {
                            Button {
                                isResponseStatusHelpExpanded.toggle()
                            } label: {
                                Image(systemName: isResponseStatusHelpExpanded ? "info.circle.fill" : "info.circle")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .frame(minWidth: 28, minHeight: 28)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Toggle response status help")
                        }
                    }
                    if !collapsibleHelp || isResponseStatusHelpExpanded {
                        Text("P marks the row that is active on the server (primary mock). Selected chip is what you are editing. When no row is active, Spec is effective. Save sends the current chip: enabled rows become primary; disabled rows stay off and still persist JSON. Add creates another row. Long-press a chip to copy example id. Del removes the saved row for the current chip from the server, or clears an unsaved draft locally.")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .lineLimit(model.tightVertical ? 4 : nil)
                    }
                }
                Spacer(minLength: 0)
                HStack(spacing: 10) {
                    Button(action: actions.onPresentAddCustom) {
                        Image(systemName: "plus.circle.fill")
                            .font(.title3)
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(Color.accentColor)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add response row")

                    Button(action: actions.onDisableCurrentMock) {
                        Image(systemName: "minus.circle.fill")
                            .font(.title3)
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(model.canRemoveCurrentMockRow ? Color.orange : Color.secondary.opacity(0.35))
                    }
                    .buttonStyle(.plain)
                    .disabled(!model.canRemoveCurrentMockRow)
                    .accessibilityLabel("Remove saved row, or clear unsaved draft")

                    Button(action: actions.onRemoveDisabledOverrides) {
                        Image(systemName: "trash.circle.fill")
                            .font(.title3)
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(model.disabledOverridesCount > 0 ? Color.orange : Color.secondary.opacity(0.35))
                    }
                    .buttonStyle(.plain)
                    .disabled(model.disabledOverridesCount == 0)
                    .accessibilityLabel("Remove all disabled rows for this operation")
                }
                .padding(.top, 2)
            }
            responseStatusChipStrip
        }
    }

    private var responseDelaySection: some View {
        VStack(alignment: .leading, spacing: model.tightVertical ? 6 : 8) {
            Text("RESPONSE DELAY")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.secondary)
                .tracking(0.6)
            Text("Optional delay in milliseconds before the mock response is returned. Leave empty for no delay.")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .lineLimit(model.tightVertical ? 2 : nil)
            TextField("ms", text: bindings.delayMsText)
                .font(.body.monospacedDigit())
                .textFieldStyle(.roundedBorder)
                #if os(iOS)
                .keyboardType(.numberPad)
                #endif
                .frame(maxWidth: 120)
                .focused(bindings.focus, equals: .delayMs)
        }
    }

    private var failureProfileSection: some View {
        VStack(alignment: .leading, spacing: model.tightVertical ? 6 : 8) {
            Text("FAILURE PROFILE")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.secondary)
                .tracking(0.6)
            Text("Optional failure simulation. Hang never returns a response and overrides delay. Connection close aborts before a mock response.")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .lineLimit(model.tightVertical ? 3 : nil)
            Picker("Failure profile", selection: failureModeSelection) {
                Text("None").tag("")
                Text("Hang").tag(MockFailureMode.hang.rawValue)
                Text("Connection close").tag(MockFailureMode.connectionClose.rawValue)
            }
            .pickerStyle(.menu)
            .frame(maxWidth: 240, alignment: .leading)
        }
    }

    private var compactResponseBodyCard: some View {
        let preview = DetailColumnLayoutCore.jsonPreview(body: bindings.mock.wrappedValue.body)
        return VStack(alignment: .leading, spacing: 10) {
            responseBodyHeading

            VStack(alignment: .leading, spacing: 8) {
                if let onOpenJsonEditor = actions.onOpenJsonEditor {
                    Button(action: onOpenJsonEditor) {
                        VStack(alignment: .leading, spacing: 8) {
                            if preview.isEmpty {
                                Text("Empty body")
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            } else {
                                Text(preview.previewText)
                                    .font(.caption.monospaced())
                                    .foregroundStyle(Color.white.opacity(0.9))
                                    .lineLimit(5)
                                    .multilineTextAlignment(.leading)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(Color(red: 0.1, green: 0.11, blue: 0.13))
                                    )
                            }

                            HStack {
                                Label(
                                    DetailColumnLayoutCore.jsonEditButtonTitle(lineCount: preview.lineCount),
                                    systemImage: "curlybraces"
                                )
                                .font(.subheadline.weight(.semibold))
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(ExplorerPalette.subtleAccentFill)
                            )
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(DetailColumnLayoutCore.jsonEditButtonTitle(lineCount: preview.lineCount))
                } else if !preview.isEmpty {
                    Text(preview.previewText)
                        .font(.caption.monospaced())
                        .foregroundStyle(Color.white.opacity(0.9))
                        .lineLimit(5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color(red: 0.1, green: 0.11, blue: 0.13))
                        )
                }

                if let msg = model.validationMessage {
                    Text(msg)
                        .font(.caption)
                        .foregroundStyle(EditorValidation.isJsonErrorMessage(msg) ? .red : .secondary)
                }
            }
        }
        .padding(model.tightVertical ? 10 : 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(ExplorerPalette.surfaceElevated)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(ExplorerPalette.groupedFieldStroke, lineWidth: 1)
                .allowsHitTesting(false)
        )
    }

    private var compactOptionsDisclosure: some View {
        let summary = DetailColumnLayoutCore.optionsSummary(
            delayMs: bindings.mock.wrappedValue.delayMs,
            failureMode: bindings.mock.wrappedValue.failureMode
        )
        return DisclosureGroup(isExpanded: $isOptionsExpanded) {
            VStack(alignment: .leading, spacing: model.tightVertical ? 12 : 16) {
                responseDelaySection
                failureProfileSection
            }
            .padding(.top, 10)
        } label: {
            HStack(spacing: 8) {
                Text("Options")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Spacer(minLength: 0)
                if let summary {
                    Text(summary)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .tint(.secondary)
        .padding(model.tightVertical ? 10 : 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(ExplorerPalette.surfaceElevated)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(ExplorerPalette.groupedFieldStroke, lineWidth: 1)
                .allowsHitTesting(false)
        )
    }

    private var compactEndpointInfoDisclosure: some View {
        DisclosureGroup(isExpanded: $isEndpointInfoExpanded) {
            VStack(alignment: .leading, spacing: model.tightVertical ? 10 : 12) {
                operationIdSection
                rowIdSection
                tagsDocumentationSection
                parametersDocumentationSection
                requestBodiesDocumentationSection
                securityDocumentationSection
            }
            .padding(.top, 10)
        } label: {
            HStack(spacing: 8) {
                Text("Endpoint info")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Spacer(minLength: 0)
                Text(endpoint.operationId)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .tint(.secondary)
        .padding(model.tightVertical ? 10 : 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(ExplorerPalette.surfaceElevated)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(ExplorerPalette.groupedFieldStroke, lineWidth: 1)
                .allowsHitTesting(false)
        )
    }

    private var failureModeSelection: Binding<String> {
        Binding(
            get: { bindings.mock.wrappedValue.failureMode?.rawValue ?? "" },
            set: { raw in
                bindings.mock.wrappedValue.failureMode = raw.isEmpty ? nil : MockFailureMode(rawValue: raw)
            }
        )
    }

    @ViewBuilder
    private var selectedResponseDocumentationSection: some View {
        if let doc = model.selectedResponseDocumentation {
            VStack(alignment: .leading, spacing: model.tightVertical ? 6 : 8) {
                Text("SELECTED RESPONSE")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
                    .tracking(0.6)
                if let summary = doc.summary {
                    Text(summary)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                if let description = doc.description {
                    Text(description)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
            }
            .padding(model.tightVertical ? 10 : 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(ExplorerPalette.surfaceElevated)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(ExplorerPalette.groupedFieldStroke, lineWidth: 1)
                    .allowsHitTesting(false)
            )
        }
    }

    @ViewBuilder
    private var responseBodyHeading: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Text("RESPONSE BODY")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
                    .tracking(0.6)
                Text("JSON payload to be returned.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(model.tightVertical ? 2 : nil)
            }
            Spacer(minLength: 8)
            HStack(spacing: 4) {
                Image(systemName: "curlybraces")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(ExplorerPalette.linkAccent)
                TextField("application/json", text: bindings.contentTypeText)
                    .font(.caption.monospaced())
                    .multilineTextAlignment(.trailing)
                    .textFieldStyle(.plain)
                    .frame(maxWidth: 140)
                    .focused(bindings.focus, equals: .contentType)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                Capsule(style: .continuous)
                    .fill(ExplorerPalette.subtleAccentFill)
            )
        }
    }

    private var responseStatusChipStrip: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                ForEach(model.chipOptions) { opt in
                    responseStatusChipButton(opt)
                }
            }
            .fixedSize(horizontal: true, vertical: false)

            VStack(alignment: .leading, spacing: 6) {
                ForEach(model.chipOptions) { opt in
                    responseStatusListRowButton(opt)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(model.tightVertical ? 6 : 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(ExplorerPalette.chipStripTray)
        )
    }

    private func responseStatusChipButton(_ opt: ResponseChip) -> some View {
        let selected = responseChipIsSelected(opt)
        let primaryHere = chipMatchesServerPrimary(opt)
        let specEffective = opt.isSpec && specChipIsServerEffective
        return Button {
            actions.onApplyChip(opt)
        } label: {
            HStack(spacing: 6) {
                if primaryHere {
                    Text("P")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Color.green)
                        .accessibilityLabel("Primary on server")
                }
                Text(opt.label)
                    .font(.subheadline.weight(selected ? .semibold : .regular))
                    .foregroundStyle(
                        selected
                            ? ExplorerPalette.chipSelectedLabel
                            : (opt.isInactive ? Color.secondary.opacity(0.75) : Color.secondary)
                    )
                    .lineLimit(1)
            }
            .padding(.horizontal, model.tightVertical ? 10 : 14)
            .padding(.vertical, model.tightVertical ? 7 : 10)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(selected ? ExplorerPalette.chipSelectedFill : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        specEffective ? Color.accentColor.opacity(0.85) : ExplorerPalette.groupedFieldStroke,
                        lineWidth: specEffective ? 2 : 1
                    )
                    .allowsHitTesting(false)
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityHint(primaryHere ? "Primary mock on server" : "")
        .contextMenu {
            Button {
                copyChipExampleIdToPasteboard(opt)
            } label: {
                Label("Copy example ID", systemImage: "doc.on.doc")
            }
        }
    }

    private func responseStatusListRowButton(_ opt: ResponseChip) -> some View {
        let selected = responseChipIsSelected(opt)
        let primaryHere = chipMatchesServerPrimary(opt)
        let specEffective = opt.isSpec && specChipIsServerEffective
        return Button {
            actions.onApplyChip(opt)
        } label: {
            HStack(spacing: 6) {
                if primaryHere {
                    Text("P")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Color.green)
                        .accessibilityLabel("Primary on server")
                }
                Text(opt.label)
                    .font(.subheadline.weight(selected ? .semibold : .regular))
                    .foregroundStyle(
                        selected
                            ? ExplorerPalette.chipSelectedLabel
                            : (opt.isInactive ? Color.secondary.opacity(0.75) : Color.secondary)
                    )
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 8)
                if selected {
                    Image(systemName: "checkmark")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(ExplorerPalette.chipSelectedLabel)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, model.tightVertical ? 10 : 12)
            .padding(.vertical, model.tightVertical ? 7 : 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(selected ? ExplorerPalette.chipSelectedFill : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        specEffective ? Color.accentColor.opacity(0.85) : ExplorerPalette.groupedFieldStroke,
                        lineWidth: specEffective ? 2 : 1
                    )
                    .allowsHitTesting(false)
            )
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityHint(primaryHere ? "Primary mock on server" : "")
        .contextMenu {
            Button {
                copyChipExampleIdToPasteboard(opt)
            } label: {
                Label("Copy example ID", systemImage: "doc.on.doc")
            }
        }
    }

    private func responseChipIsSelected(_ opt: ResponseChip) -> Bool {
        ResponseChips.chipIsSelected(
            option: opt,
            mock: bindings.mock.wrappedValue,
            endpoint: endpoint,
            pinnedNumberedResponseChip: model.pinnedNumberedResponseChip
        )
    }

    private func chipMatchesServerPrimary(_ opt: ResponseChip) -> Bool {
        guard !opt.isSpec, let p = model.primaryOverride else { return false }
        guard opt.statusCode == p.statusCode,
              MockExamplePresentation.exampleIdsEqual(opt.exampleId, p.exampleId) else { return false }

        if let chipIdx = opt.specResponseListIndex,
           let wantIdx = OverrideListQueries.specResponseListIndexForPrimaryBadge(primary: p, endpoint: endpoint) {
            return chipIdx == wantIdx
        }
        return true
    }

    private var specChipIsServerEffective: Bool {
        model.primaryOverride == nil
    }

    private func copyRowIdToPasteboard(_ rowId: String) {
        #if canImport(UIKit) && !os(watchOS)
        UIPasteboard.general.string = rowId
        #elseif canImport(AppKit) && !os(iOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(rowId, forType: .string)
        #endif
    }

    private func copyChipExampleIdToPasteboard(_ opt: ResponseChip) {
        let text: String
        if opt.isSpec {
            text = KawarimiExampleIds.defaultResponseMapKey
        } else {
            text = KawarimiExampleIds.responseMapLookupKey(forOverrideExampleId: opt.exampleId)
        }
        #if canImport(UIKit) && !os(watchOS)
        UIPasteboard.general.string = text
        #elseif canImport(AppKit) && !os(iOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
    }
}
