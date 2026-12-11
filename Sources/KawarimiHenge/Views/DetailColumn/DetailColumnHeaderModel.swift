import KawarimiCore
import KawarimiHengeCore
import SwiftUI

struct DetailColumnHeaderModel {
    let endpointItem: SpecEndpointItem
    let securityPresentation: EndpointSecurityPresentation
    let chipOptions: [ResponseChip]
    let primaryOverride: MockOverride?
    let pinnedNumberedResponseChip: Bool
    let hasUnsavedChanges: Bool
    let tightVertical: Bool
    let compactHierarchy: Bool
    let showResponseBodyHeading: Bool
    let validationMessage: String?
    let selectedResponseDocumentation: ResponseDocumentation?
    let canRemoveCurrentMockRow: Bool
    let disabledOverridesCount: Int
    let persistedRowId: String?
}

struct DetailColumnHeaderActions {
    let onApplyChip: (ResponseChip) -> Void
    let onDisableCurrentMock: () -> Void
    let onRemoveDisabledOverrides: () -> Void
    let onPresentAddCustom: () -> Void
    let onOpenJsonEditor: (() -> Void)?
}

struct DetailColumnHeaderBindings {
    var mock: Binding<MockOverride>
    var contentTypeText: Binding<String>
    var delayMsText: Binding<String>
    var focus: FocusState<DetailColumnFocusField?>.Binding
}
