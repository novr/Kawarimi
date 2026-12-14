import Foundation
import KawarimiCore

// Bottom actions stay in safeAreaInset; header and JSON editor split the remaining height.
// Tall JSON scrolls inside the editor chrome (min height only); header scrolls in its own ScrollView.
// Never apply layoutPriority(0) to the header pane alone—it collapses to zero height.

/// Detail column layout metrics (unit-tested on Linux CI; no SwiftUI).
package enum DetailColumnLayoutCore {
    package struct JsonPreview: Equatable, Sendable {
        package let lineCount: Int
        package let previewText: String
        package let isEmpty: Bool
    }

    package static let editorLineHeight: Double = 18
    package static let editorContentVerticalPadding: Double = 8

    package static func useCompactDetailHierarchy(
        horizontalIsCompact: Bool,
        verticalIsCompact: Bool,
        platformIsIOS: Bool
    ) -> Bool {
        platformIsIOS && (horizontalIsCompact || verticalIsCompact)
    }

    package static func optionsSummary(delayMs: Int?, failureMode: MockFailureMode?) -> String? {
        var parts: [String] = []
        if let delayMs {
            parts.append("\(delayMs)ms")
        }
        if let failureMode {
            switch failureMode {
            case .hang:
                parts.append("Hang")
            case .connectionClose:
                parts.append("Connection close")
            }
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    package static func jsonPreview(body: String?, maxLines: Int = 4) -> JsonPreview {
        let raw = body ?? ""
        if raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return JsonPreview(lineCount: 0, previewText: "", isEmpty: true)
        }
        let lines = raw.split(separator: "\n", omittingEmptySubsequences: false)
        let limit = max(1, maxLines)
        let head = lines.prefix(limit).map(String.init).joined(separator: "\n")
        let previewText = lines.count > limit ? head + "\n…" : head
        return JsonPreview(lineCount: lines.count, previewText: previewText, isEmpty: false)
    }

    package static func jsonEditButtonTitle(lineCount: Int) -> String {
        guard lineCount > 0 else { return "Edit JSON" }
        return lineCount == 1 ? "Edit JSON (1 line)" : "Edit JSON (\(lineCount) lines)"
    }

    package static func bottomToolbarHeight(tightVertical: Bool) -> Double {
        tightVertical ? 76 : 92
    }

    package static func minDisplayLines(tightVertical: Bool) -> Int {
        tightVertical ? 4 : 8
    }

    package static func jsonEditorMinBodyHeight(tightVertical: Bool) -> Double {
        let minLines = Double(minDisplayLines(tightVertical: tightVertical))
        let verticalPad: Double = tightVertical ? 16 : 24
        return minLines * editorLineHeight + verticalPad
    }

    package static func jsonLineCount(body: String?) -> Int {
        let text = body ?? ""
        if text.isEmpty { return 1 }
        return max(1, text.split(separator: "\n", omittingEmptySubsequences: false).count)
    }

    package static func editorLineCount(bodyLineCount: Int, tightVertical: Bool) -> Int {
        max(bodyLineCount, minDisplayLines(tightVertical: tightVertical))
    }

    package static func editorContentHeight(
        lineCount: Int,
        lineHeight: Double = editorLineHeight,
        verticalPadding: Double = editorContentVerticalPadding
    ) -> Double {
        Double(lineCount) * lineHeight + verticalPadding
    }

    package static func editorLineNumbersText(lineCount: Int) -> String {
        let n = max(lineCount, 1)
        guard n > 1 else { return "1" }
        var text = ""
        text.reserveCapacity(n * (Int(log10(Double(n))) + 2))
        for i in 1...n {
            if i > 1 { text.append("\n") }
            text.append(String(i))
        }
        return text
    }
}
