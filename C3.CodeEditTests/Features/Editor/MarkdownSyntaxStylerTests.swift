//
//  MarkdownSyntaxStylerTests.swift
//  C3.CodeEditTests
//
//  Created by C3.CodeEdit on 02.01.27.
//

import AppKit
import CodeEditSourceEditor
import Testing
@testable import C3CodeEdit

@Suite
struct MarkdownSyntaxStylerTests {
    private let baseFont = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)
    private let theme = EditorTheme(
        text: .init(color: .white),
        insertionPoint: .systemBlue,
        invisibles: .init(color: .darkGray),
        background: .black,
        lineHighlight: .darkGray,
        selection: .gray,
        keywords: .init(color: .systemPink),
        commands: .init(color: .systemTeal),
        types: .init(color: .systemCyan),
        attributes: .init(color: .systemOrange),
        variables: .init(color: .systemBlue),
        values: .init(color: .systemPurple),
        numbers: .init(color: .systemYellow),
        strings: .init(color: .systemRed),
        characters: .init(color: .systemYellow),
        comments: .init(color: .systemGray)
    )

    @Test
    func headingsUseLargerSerifFontAndAccentColor() {
        let storage = NSTextStorage(string: "# Title\n## Subtitle\n### Section\n")
        MarkdownSyntaxStyler.apply(to: storage, baseFont: baseFont, theme: theme)

        let h1Font = storage.attribute(.font, at: 2, effectiveRange: nil) as? NSFont
        let h2Font = storage.attribute(.font, at: 11, effectiveRange: nil) as? NSFont
        let h3Font = storage.attribute(.font, at: 24, effectiveRange: nil) as? NSFont
        let h2Color = storage.attribute(.foregroundColor, at: 11, effectiveRange: nil) as? NSColor

        #expect((h1Font?.pointSize ?? 0) > (h2Font?.pointSize ?? 0))
        #expect((h2Font?.pointSize ?? 0) > (h3Font?.pointSize ?? 0))
        #expect((h3Font?.pointSize ?? 0) > baseFont.pointSize)
        #expect(h2Color == theme.attributes.color)
    }

    @Test
    func emphasisAndBoldApplyFontTraits() {
        let text = "**bold** and *italic* and ***both***"
        let storage = NSTextStorage(string: text)
        MarkdownSyntaxStyler.apply(to: storage, baseFont: baseFont, theme: theme)

        let boldFont = storage.attribute(.font, at: 2, effectiveRange: nil) as? NSFont
        let italicFont = storage.attribute(.font, at: 14, effectiveRange: nil) as? NSFont
        let bothFont = storage.attribute(.font, at: 29, effectiveRange: nil) as? NSFont

        let manager = NSFontManager.shared
        #expect(boldFont.map { manager.traits(of: $0).contains(.boldFontMask) } == true)
        #expect(italicFont.map { manager.traits(of: $0).contains(.italicFontMask) } == true)
        #expect(bothFont.map { manager.traits(of: $0).contains(.boldFontMask) } == true)
        #expect(bothFont.map { manager.traits(of: $0).contains(.italicFontMask) } == true)
    }

    @Test
    func linksColorLabelAndUnderlineURL() {
        let text = "See [CodeEdit](https://github.com/CodeEditApp/CodeEdit) now"
        let storage = NSTextStorage(string: text)
        MarkdownSyntaxStyler.apply(to: storage, baseFont: baseFont, theme: theme)

        let nsText = text as NSString
        let labelIndex = nsText.range(of: "CodeEdit").location
        let urlIndex = nsText.range(of: "https://github.com").location

        let labelColor = storage.attribute(.foregroundColor, at: labelIndex, effectiveRange: nil) as? NSColor
        let urlColor = storage.attribute(.foregroundColor, at: urlIndex, effectiveRange: nil) as? NSColor
        let underline = storage.attribute(.underlineStyle, at: urlIndex, effectiveRange: nil) as? Int

        #expect(labelColor == theme.characters.color)
        #expect(urlColor == theme.characters.color)
        #expect(underline == NSUnderlineStyle.single.rawValue)
    }

    @Test
    func inlineCodePreventsNestedEmphasis() {
        let text = "Use `**not bold**` here"
        let storage = NSTextStorage(string: text)
        MarkdownSyntaxStyler.apply(to: storage, baseFont: baseFont, theme: theme)

        let index = (text as NSString).range(of: "not bold").location
        let font = storage.attribute(.font, at: index, effectiveRange: nil) as? NSFont
        let color = storage.attribute(.foregroundColor, at: index, effectiveRange: nil) as? NSColor

        #expect(font.map { NSFontManager.shared.traits(of: $0).contains(.boldFontMask) } == false)
        #expect(color != theme.text.color)
    }

    @Test
    func fencedCodeBlockPreservesInjectedAttributes() {
        let text = "```swift\nlet x = 1\n```\n"
        let storage = NSTextStorage(string: text)
        let letRange = (text as NSString).range(of: "let")
        storage.addAttribute(.foregroundColor, value: theme.keywords.color, range: letRange)

        MarkdownSyntaxStyler.apply(to: storage, baseFont: baseFont, theme: theme)

        let letColor = storage.attribute(.foregroundColor, at: letRange.location, effectiveRange: nil) as? NSColor
        let fenceColor = storage.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor

        #expect(letColor == theme.keywords.color)
        #expect(fenceColor == theme.comments.color)
    }

    @Test
    func htmlBlockPreservesTreeSitterAttributes() {
        let text = "<p align=\"center\">\n## Heading\n"
        let storage = NSTextStorage(string: text)
        let tagRange = NSRange(location: 1, length: 1)
        storage.addAttribute(.foregroundColor, value: theme.keywords.color, range: tagRange)

        MarkdownSyntaxStyler.apply(to: storage, baseFont: baseFont, theme: theme)

        let tagColor = storage.attribute(.foregroundColor, at: 1, effectiveRange: nil) as? NSColor
        let headingColor = storage.attribute(.foregroundColor, at: 22, effectiveRange: nil) as? NSColor

        #expect(tagColor == theme.keywords.color)
        #expect(headingColor == theme.attributes.color)
    }

    @Test
    func listMarkersAndBlockquotesAreStyled() {
        let text = "- Item\n> Quoted text\n"
        let storage = NSTextStorage(string: text)
        MarkdownSyntaxStyler.apply(to: storage, baseFont: baseFont, theme: theme)

        let dashColor = storage.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
        let quoteMarkerColor = storage.attribute(.foregroundColor, at: 7, effectiveRange: nil) as? NSColor
        let quoteTextFont = storage.attribute(.font, at: 10, effectiveRange: nil) as? NSFont

        #expect(dashColor == theme.attributes.color)
        #expect(quoteMarkerColor == theme.attributes.color)
        #expect(quoteTextFont.map { NSFontManager.shared.traits(of: $0).contains(.italicFontMask) } == true)
    }

    @Test
    func rangeScopedApplyRestoresHeadingWithoutTouchingOutsideLines() {
        let text = "# Top\n\n## Middle\n\nPlain\n"
        let storage = NSTextStorage(string: text)
        MarkdownSyntaxStyler.apply(to: storage, baseFont: baseFont, theme: theme)

        let nsText = text as NSString
        let middleRange = nsText.range(of: "## Middle")
        let plainRange = nsText.range(of: "Plain")

        // Simulate Highlighter overwriting the visible heading line with default plain attributes.
        storage.setAttributes([.font: baseFont, .foregroundColor: theme.text.color], range: middleRange)
        storage.addAttribute(.foregroundColor, value: theme.numbers.color, range: plainRange)

        MarkdownSyntaxStyler.apply(to: storage, in: middleRange, baseFont: baseFont, theme: theme)

        let restoredFont = storage.attribute(.font, at: middleRange.location + 3, effectiveRange: nil) as? NSFont
        let restoredColor = storage.attribute(
            .foregroundColor,
            at: middleRange.location + 3,
            effectiveRange: nil
        ) as? NSColor
        let untouchedColor = storage.attribute(
            .foregroundColor,
            at: plainRange.location,
            effectiveRange: nil
        ) as? NSColor

        #expect((restoredFont?.pointSize ?? 0) > baseFont.pointSize)
        #expect(restoredColor == theme.attributes.color)
        #expect(untouchedColor == theme.numbers.color)
    }

    @Test
    func rangeScopedApplyRespectsPrecedingFenceState() {
        let text = "```swift\nlet value = 1\n```\n## After\n"
        let storage = NSTextStorage(string: text)
        let nsText = text as NSString
        let letRange = nsText.range(of: "let")
        let afterRange = nsText.range(of: "## After")
        storage.addAttribute(.foregroundColor, value: theme.keywords.color, range: letRange)

        MarkdownSyntaxStyler.apply(to: storage, in: letRange, baseFont: baseFont, theme: theme)
        let letColor = storage.attribute(.foregroundColor, at: letRange.location, effectiveRange: nil) as? NSColor
        #expect(letColor == theme.keywords.color)

        MarkdownSyntaxStyler.apply(to: storage, in: afterRange, baseFont: baseFont, theme: theme)
        let afterFont = storage.attribute(.font, at: afterRange.location + 3, effectiveRange: nil) as? NSFont
        let afterColor = storage.attribute(
            .foregroundColor,
            at: afterRange.location + 3,
            effectiveRange: nil
        ) as? NSColor
        #expect((afterFont?.pointSize ?? 0) > baseFont.pointSize)
        #expect(afterColor == theme.attributes.color)
    }
}
