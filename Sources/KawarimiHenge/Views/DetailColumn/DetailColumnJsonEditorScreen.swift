import KawarimiCore
import KawarimiHengeCore
import SwiftUI

struct DetailColumnJsonEditorScreen: View {
    let endpointTitle: String
    @Binding var mock: MockOverride
    let validationMessage: String?
    let errorMessage: String?
    let hasUnsavedChanges: Bool
    let onValidate: () -> Void
    let onFormat: () -> Void
    let onSave: () -> Void

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @FocusState private var detailFocus: DetailColumnFocusField?
    @State private var confirmResetUnused = false

    private var tightVertical: Bool {
        #if os(iOS)
        verticalSizeClass == .compact
        #else
        false
        #endif
    }

    private var bodyTextBinding: Binding<String> {
        Binding(
            get: { mock.body ?? "" },
            set: { newValue in
                mock.body = newValue.isEmpty ? nil : newValue
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(endpointTitle)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer(minLength: 0)
                if hasUnsavedChanges {
                    Text("Not saved")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.orange.opacity(0.15), in: Capsule())
                }
            }
            .padding(.horizontal, tightVertical ? 10 : 16)
            .padding(.top, 8)

            DetailColumnJsonEditorView(
                bodyText: bodyTextBinding,
                validationMessage: validationMessage,
                tightVertical: tightVertical,
                focus: $detailFocus
            )

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .padding(.horizontal, tightVertical ? 10 : 16)
                    .padding(.bottom, 6)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(ExplorerPalette.surface)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            DetailColumnBottomToolbarView(
                tightVertical: tightVertical,
                showJsonTools: true,
                showReset: false,
                onValidate: onValidate,
                onFormat: onFormat,
                onSave: onSave,
                confirmResetEndpoint: $confirmResetUnused
            )
        }
        .navigationTitle("Response JSON")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") {
                    detailFocus = nil
                }
            }
        }
        #endif
    }
}
