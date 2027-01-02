//
//  MarkdownTextViewCoordinator.swift
//  C3.CodeEdit
//
//  Created by C3.CodeEdit on 02.01.27.
//

import AppKit
import CodeEditSourceEditor

/// Coordinates TextMate-style Markdown styling alongside Tree-sitter highlighting.
final class MarkdownTextViewCoordinator: NSObject, TextViewCoordinator, NSTextStorageDelegate {
    private weak var controller: TextViewController?
    private var isApplyingStyles = false
    private var isStylePassScheduled = false

    func prepareCoordinator(controller: TextViewController) {
        self.controller = controller
        guard isMarkdown(controller) else { return }
        controller.textView.addStorageDelegate(self)
        scheduleStylePass()
    }

    func controllerDidAppear(controller: TextViewController) {
        self.controller = controller
        guard isMarkdown(controller) else { return }
        scheduleStylePass()
    }

    func textViewDidChangeText(controller: TextViewController) {
        self.controller = controller
        guard isMarkdown(controller) else { return }
        scheduleStylePass()
    }

    func destroy() {
        controller?.textView.removeStorageDelegate(self)
        controller = nil
    }

    func textStorage(
        _ textStorage: NSTextStorage,
        didProcessEditing editedMask: NSTextStorageEditActions,
        range editedRange: NSRange,
        changeInLength delta: Int
    ) {
        guard !isApplyingStyles,
              let controller,
              isMarkdown(controller) else {
            return
        }
        if editedMask.contains(.editedCharacters) {
            scheduleStylePass()
        } else if editedMask.contains(.editedAttributes) {
            applyStyles(in: editedRange)
        }
    }

    private func isMarkdown(_ controller: TextViewController) -> Bool {
        let id = controller.language.id
        return id == .markdown || id == .markdownInline
    }

    private func scheduleStylePass() {
        guard !isStylePassScheduled else { return }
        isStylePassScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.isStylePassScheduled = false
            self.applyStyles()
        }
    }

    private func applyStyles(in targetRange: NSRange? = nil) {
        guard !isApplyingStyles,
              let controller,
              isMarkdown(controller),
              let textStorage = controller.textView.textStorage else {
            return
        }

        isApplyingStyles = true
        defer { isApplyingStyles = false }

        let baseFont = controller.font
        let theme = controller.configuration.appearance.theme

        textStorage.beginEditing()
        if let targetRange {
            MarkdownSyntaxStyler.apply(to: textStorage, in: targetRange, baseFont: baseFont, theme: theme)
        } else {
            MarkdownSyntaxStyler.apply(to: textStorage, baseFont: baseFont, theme: theme)
        }
        textStorage.endEditing()

        if targetRange == nil {
            controller.textView.layoutManager.invalidateLayoutForRect(controller.textView.visibleRect)
        }
    }
}
