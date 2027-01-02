//
//  MarkdownSyntaxStyler.swift
//  C3.CodeEdit
//
//  Created by C3.CodeEdit on 02.01.27.
//

import AppKit
import CodeEditSourceEditor

/// Applies TextMate-style formatting and syntax coloring to Markdown text storage.
enum MarkdownSyntaxStyler {
    fileprivate struct StyleContext {
        let storage: NSTextStorage
        let baseFont: NSFont
        let headingColor: NSColor
        let delimiterColor: NSColor
        let linkColor: NSColor
        let inlineCodeColor: NSColor
        let quoteTextColor: NSColor
        let textColor: NSColor
        let limit: Int
    }

    private struct LineContext {
        let text: String
        let offset: Int
        let defaultFont: NSFont
        let protectedRanges: [NSRange]
    }

    private static let atxHeadingRegex = makeRegex(#"^([ ]{0,3})(#{1,6})([ \t]+)(.*?)(?:[ \t]+#+)?[ \t]*$"#)
    private static let setextUnderlineRegex = makeRegex(#"^[ ]{0,3}(=+|-+)[ \t]*$"#)
    private static let fenceRegex = makeRegex(#"^[ ]{0,3}(`{3,}|~{3,})"#)
    private static let thematicBreakRegex = makeRegex(#"^[ ]{0,3}(?:(\*[ \t]*){3,}|(-[ \t]*){3,}|(_[ \t]*){3,})$"#)
    private static let listMarkerRegex = makeRegex(#"^([ ]{0,7})([-+*]|\d+[.)])([ \t]+)"#)
    private static let blockquoteRegex = makeRegex(#"^([ ]{0,3}(?:>[ \t]?)+)(.*)$"#)
    private static let htmlBlockLineRegex = makeRegex(#"^[ ]{0,3}</?[A-Za-z][^>]*>?"#)
    private static let inlineCodeRegex = makeRegex(#"(`+)([^\n`]+?)\1"#)
    private static let linkRegex = makeRegex(#"(!?\[)([^\[\]\n]+)(\]\()([^\s\)\n]+(?:\s+"[^"]*")?)(\))"#)
    private static let autolinkRegex = makeRegex(#"<((?:https?|mailto):[^>\s]+)>"#)
    private static let boldItalicRegex = makeRegex(#"(\*\*\*|___)(?=\S)([^\n]*?\S)\1"#)
    private static let boldRegex = makeRegex(#"(\*\*|__)(?=\S)([^\n]*?\S)\1"#)
    private static let italicStarRegex = makeRegex(#"(?<!\*)\*(?=\S)([^\*\n]*?\S)\*(?!\*)"#)
    private static let italicUnderscoreRegex = makeRegex(#"(?<![A-Za-z0-9_])_(?=\S)([^_\n]*?\S)_(?![A-Za-z0-9_])"#)

    /// Applies TextMate-style Markdown attributes to the given text storage.
    ///
    /// Lines inside fenced code blocks and HTML block lines are left untouched so
    /// Tree-sitter's injected highlighting remains intact.
    static func apply(to textStorage: NSTextStorage, baseFont: NSFont, theme: EditorTheme) {
        apply(
            to: textStorage,
            in: NSRange(location: 0, length: textStorage.length),
            baseFont: baseFont,
            theme: theme
        )
    }

    /// Applies TextMate-style Markdown attributes to the lines overlapping `targetRange`.
    ///
    /// Scans fence delimiters preceding `targetRange` so fenced code block state stays accurate
    /// without mutating attributes outside the line-expanded range.
    static func apply(to textStorage: NSTextStorage, in targetRange: NSRange, baseFont: NSFont, theme: EditorTheme) {
        let limit = textStorage.length
        guard limit > 0, targetRange.location != NSNotFound else { return }

        let clampedStart = min(max(targetRange.location, 0), limit)
        let clampedEnd = min(max(clampedStart + max(targetRange.length, 0), clampedStart), limit)
        let fullString = textStorage.string as NSString
        let expandedRange = fullString.lineRange(
            for: NSRange(location: clampedStart, length: clampedEnd - clampedStart)
        )

        let context = StyleContext(
            storage: textStorage,
            baseFont: baseFont,
            headingColor: theme.attributes.color,
            delimiterColor: theme.comments.color,
            linkColor: theme.characters.color,
            inlineCodeColor: theme.text.color.blended(withFraction: 0.25, of: theme.characters.color)
                ?? theme.commands.color,
            quoteTextColor: theme.text.color.withAlphaComponent(0.85),
            textColor: theme.text.color,
            limit: limit
        )

        var fenceState = scanFenceState(in: fullString, upTo: expandedRange.location)
        var lineStart = expandedRange.location

        while lineStart < expandedRange.upperBound {
            let lineRange = fullString.lineRange(for: NSRange(location: lineStart, length: 0))
            let contentRange = trimmedLineEndingRange(in: fullString, lineRange: lineRange)
            let lineText = contentRange.length > 0 ? fullString.substring(with: contentRange) : ""

            if handleFenceIfPresent(lineText, range: contentRange, state: &fenceState, context: context) {
                lineStart = lineRange.upperBound
                continue
            }
            if fenceState == nil, !isHTMLBlockLine(lineText) {
                styleLine(lineText, range: contentRange, context: context)
            }
            lineStart = lineRange.upperBound
        }
    }

    // MARK: - Block Styling

    private static func scanFenceState(in string: NSString, upTo endOffset: Int) -> (char: Character, length: Int)? {
        var fenceState: (char: Character, length: Int)?
        var lineStart = 0
        while lineStart < endOffset {
            let lineRange = string.lineRange(for: NSRange(location: lineStart, length: 0))
            let contentRange = trimmedLineEndingRange(in: string, lineRange: lineRange)
            if contentRange.length > 0 {
                updateFenceState(string.substring(with: contentRange), state: &fenceState)
            }
            lineStart = lineRange.upperBound
        }
        return fenceState
    }

    @discardableResult
    private static func updateFenceState(
        _ lineText: String,
        state: inout (char: Character, length: Int)?
    ) -> Bool {
        guard let fence = parseFence(in: lineText) else { return false }
        if state == nil {
            state = fence
        } else if let active = state, fence.char == active.char && fence.length >= active.length {
            state = nil
        }
        return true
    }

    private static func handleFenceIfPresent(
        _ lineText: String,
        range: NSRange,
        state: inout (char: Character, length: Int)?,
        context: StyleContext
    ) -> Bool {
        guard updateFenceState(lineText, state: &state) else { return false }
        resetBase(range, color: context.delimiterColor, context: context)
        return true
    }

    private static func styleLine(_ lineText: String, range: NSRange, context: StyleContext) {
        resetBase(range, color: context.textColor, context: context)
        guard range.length > 0 else { return }

        if let headingMatch = firstMatch(atxHeadingRegex, in: lineText) {
            let level = min(max(headingMatch.range(at: 2).length, 1), 6)
            let font = headingFont(level: level, baseFont: context.baseFont)
            context.storage.addAttributes([.font: font, .foregroundColor: context.headingColor], range: range)
            styleInline(lineText, offset: range.location, defaultFont: font, context: context)
            return
        }

        if matches(setextUnderlineRegex, in: lineText) || matches(thematicBreakRegex, in: lineText) {
            context.storage.addAttribute(.foregroundColor, value: context.headingColor, range: range)
            return
        }

        styleBlockPrefixes(lineText, offset: range.location, context: context)
        styleInline(lineText, offset: range.location, defaultFont: context.baseFont, context: context)
    }

    private static func styleBlockPrefixes(_ lineText: String, offset: Int, context: StyleContext) {
        if let listMatch = firstMatch(listMarkerRegex, in: lineText) {
            let marker = offsetRange(listMatch.range(at: 2), by: offset, limit: context.limit)
            if marker.length > 0 {
                context.storage.addAttribute(.foregroundColor, value: context.headingColor, range: marker)
            }
        }
        if let quoteMatch = firstMatch(blockquoteRegex, in: lineText) {
            let marker = offsetRange(quoteMatch.range(at: 1), by: offset, limit: context.limit)
            let body = offsetRange(quoteMatch.range(at: 2), by: offset, limit: context.limit)
            if marker.length > 0 {
                context.storage.addAttribute(.foregroundColor, value: context.headingColor, range: marker)
            }
            if body.length > 0 {
                let italic = convertFont(context.baseFont, toHaveTrait: .italicFontMask)
                context.storage.addAttributes([.font: italic, .foregroundColor: context.quoteTextColor], range: body)
            }
        }
    }

    // MARK: - Inline Styling

    private static func styleInline(_ lineText: String, offset: Int, defaultFont: NSFont, context: StyleContext) {
        let protected = styleInlineCode(lineText, offset: offset, defaultFont: defaultFont, context: context)
        let line = LineContext(text: lineText, offset: offset, defaultFont: defaultFont, protectedRanges: protected)

        applyTrait(boldItalicRegex, trait: [.boldFontMask, .italicFontMask], line: line, context: context)
        applyTrait(boldRegex, trait: .boldFontMask, line: line, context: context)
        applyTrait(italicStarRegex, trait: .italicFontMask, line: line, context: context)
        applyTrait(italicUnderscoreRegex, trait: .italicFontMask, line: line, context: context)

        styleLinks(line: line, context: context)
        styleAutolinks(line: line, context: context)
    }

    private static func styleInlineCode(
        _ lineText: String,
        offset: Int,
        defaultFont: NSFont,
        context: StyleContext
    ) -> [NSRange] {
        guard let inlineCodeRegex else { return [] }
        let fullRange = NSRange(location: 0, length: (lineText as NSString).length)
        var protected: [NSRange] = []
        for match in inlineCodeRegex.matches(in: lineText, range: fullRange) {
            protected.append(match.range)
            let absolute = offsetRange(match.range, by: offset, limit: context.limit)
            if absolute.length > 0 {
                context.storage.addAttributes(
                    [.font: defaultFont, .foregroundColor: context.inlineCodeColor],
                    range: absolute
                )
            }
        }
        return protected
    }

    private static func styleLinks(line: LineContext, context: StyleContext) {
        guard let linkRegex else { return }
        let fullRange = NSRange(location: 0, length: (line.text as NSString).length)
        for match in linkRegex.matches(in: line.text, range: fullRange) {
            guard !intersectsAny(match.range, line.protectedRanges) else { continue }
            for rel in [match.range(at: 1), match.range(at: 3), match.range(at: 5)] {
                let abs = offsetRange(rel, by: line.offset, limit: context.limit)
                if abs.length > 0 {
                    context.storage.addAttribute(.foregroundColor, value: context.delimiterColor, range: abs)
                }
            }
            let label = offsetRange(match.range(at: 2), by: line.offset, limit: context.limit)
            if label.length > 0 {
                context.storage.addAttribute(.foregroundColor, value: context.linkColor, range: label)
            }
            applyUnderline(offsetRange(match.range(at: 4), by: line.offset, limit: context.limit), context: context)
        }
    }

    private static func styleAutolinks(line: LineContext, context: StyleContext) {
        guard let autolinkRegex else { return }
        let fullRange = NSRange(location: 0, length: (line.text as NSString).length)
        for match in autolinkRegex.matches(in: line.text, range: fullRange) {
            guard !intersectsAny(match.range, line.protectedRanges) else { continue }
            applyUnderline(offsetRange(match.range(at: 1), by: line.offset, limit: context.limit), context: context)
            let full = offsetRange(match.range, by: line.offset, limit: context.limit)
            if full.length >= 2 {
                let open = NSRange(location: full.location, length: 1)
                let close = NSRange(location: full.upperBound - 1, length: 1)
                context.storage.addAttribute(.foregroundColor, value: context.delimiterColor, range: open)
                context.storage.addAttribute(.foregroundColor, value: context.delimiterColor, range: close)
            }
        }
    }

    private static func applyTrait(
        _ regex: NSRegularExpression?,
        trait: NSFontTraitMask,
        line: LineContext,
        context: StyleContext
    ) {
        guard let regex else { return }
        let fullRange = NSRange(location: 0, length: (line.text as NSString).length)
        for match in regex.matches(in: line.text, range: fullRange) {
            guard !intersectsAny(match.range, line.protectedRanges) else { continue }
            let absolute = offsetRange(match.range, by: line.offset, limit: context.limit)
            guard absolute.length > 0 else { continue }
            context.storage.enumerateAttribute(.font, in: absolute, options: []) { value, subrange, _ in
                if let existingFont = value as? NSFont {
                    let converted = convertFont(existingFont, toHaveTrait: trait)
                    context.storage.addAttribute(.font, value: converted, range: subrange)
                }
            }
            if match.numberOfRanges >= 3 {
                let openLen = match.range(at: 1).length
                if openLen > 0, absolute.length > openLen * 2 {
                    let open = NSRange(location: absolute.location, length: openLen)
                    let close = NSRange(location: absolute.upperBound - openLen, length: openLen)
                    context.storage.addAttribute(.foregroundColor, value: context.delimiterColor, range: open)
                    context.storage.addAttribute(.foregroundColor, value: context.delimiterColor, range: close)
                }
            }
        }
    }
}

// MARK: - Helpers

private extension MarkdownSyntaxStyler {
    static func resetBase(_ range: NSRange, color: NSColor, context: StyleContext) {
        guard range.length > 0 else { return }
        context.storage.addAttributes([.font: context.baseFont, .foregroundColor: color], range: range)
        context.storage.removeAttribute(.underlineStyle, range: range)
        context.storage.removeAttribute(.underlineColor, range: range)
    }

    static func applyUnderline(_ range: NSRange, context: StyleContext) {
        guard range.length > 0 else { return }
        context.storage.addAttributes(
            [
                .foregroundColor: context.linkColor,
                .underlineStyle: NSUnderlineStyle.single.rawValue,
                .underlineColor: context.linkColor
            ],
            range: range
        )
    }

    static func isHTMLBlockLine(_ lineText: String) -> Bool {
        matches(htmlBlockLineRegex, in: lineText) && !matches(autolinkRegex, in: lineText)
    }

    static func headingFont(level: Int, baseFont: NSFont) -> NSFont {
        let scales: [CGFloat] = [1.75, 1.55, 1.35, 1.20, 1.10, 1.05]
        let size = (baseFont.pointSize * scales[min(max(level - 1, 0), scales.count - 1)]).rounded()
        if let georgia = NSFont(name: "Georgia", size: size) {
            return georgia
        }
        let descriptor = baseFont.fontDescriptor.withDesign(.serif) ?? baseFont.fontDescriptor
        return NSFont(descriptor: descriptor, size: size) ?? .systemFont(ofSize: size)
    }

    static func convertFont(_ font: NSFont, toHaveTrait trait: NSFontTraitMask) -> NSFont {
        let manager = NSFontManager.shared
        var result = font
        if trait.contains(.boldFontMask) { result = manager.convert(result, toHaveTrait: .boldFontMask) }
        if trait.contains(.italicFontMask) { result = manager.convert(result, toHaveTrait: .italicFontMask) }
        return result
    }

    static func parseFence(in lineText: String) -> (char: Character, length: Int)? {
        guard let match = firstMatch(fenceRegex, in: lineText), match.numberOfRanges >= 2 else { return nil }
        let marker = (lineText as NSString).substring(with: match.range(at: 1))
        return marker.first.map { ($0, marker.count) }
    }

    static func trimmedLineEndingRange(in string: NSString, lineRange: NSRange) -> NSRange {
        var end = lineRange.upperBound
        while end > lineRange.location {
            let char = string.character(at: end - 1)
            if char == 0x0A || char == 0x0D { end -= 1 } else { break }
        }
        return NSRange(location: lineRange.location, length: end - lineRange.location)
    }

    static func offsetRange(_ range: NSRange, by offset: Int, limit: Int) -> NSRange {
        guard range.location != NSNotFound, range.length > 0 else { return NSRange(location: 0, length: 0) }
        let start = min(max(range.location + offset, 0), limit)
        let end = min(max(start + range.length, start), limit)
        return NSRange(location: start, length: end - start)
    }

    static func intersectsAny(_ range: NSRange, _ protectedRanges: [NSRange]) -> Bool {
        protectedRanges.contains { NSIntersectionRange($0, range).length > 0 }
    }

    static func matches(_ regex: NSRegularExpression?, in text: String) -> Bool {
        firstMatch(regex, in: text) != nil
    }

    static func firstMatch(_ regex: NSRegularExpression?, in text: String) -> NSTextCheckingResult? {
        guard let regex else { return nil }
        return regex.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length))
    }

    static func makeRegex(_ pattern: String) -> NSRegularExpression? {
        try? NSRegularExpression(pattern: pattern, options: [])
    }
}
