//
//  ReadSVPTests.swift
//  ReadSVPTests
//

import Testing
@testable import ReadSVP
internal import Foundation

// MARK: - RSVPWord (anchor / ORP)

struct RSVPWordTests {

    @Test("Anchor index: 1–3 letters use first character")
    static func anchorFirstLetter() throws {
        let a = RSVPWord("I")
        #expect(a.anchorIndex == 0)
        #expect(a.leftCount == 0)
        #expect(a.rightCount == 0)

        let go = RSVPWord("go")
        #expect(go.anchorIndex == 0)

        let the = RSVPWord("the")
        #expect(the.anchorIndex == 0)
    }

    @Test("Anchor index: 4–5 letters use second character")
    static func anchorSecondLetter() throws {
        let word = RSVPWord("word")
        #expect(word.anchorIndex == 1)
        #expect(word.leftCount == 1)
        #expect(word.rightCount == 2)

        let hello = RSVPWord("hello")
        #expect(hello.anchorIndex == 1)
    }

    @Test("Anchor index: 6–9 letters use third character")
    static func anchorThirdLetter() throws {
        let reading = RSVPWord("reading")
        #expect(reading.anchorIndex == 2)
        #expect(reading.leftCount == 2)
        #expect(reading.rightCount == 4)
    }

    @Test("Anchor index: 10+ letters use fourth character")
    static func anchorFourthLetter() throws {
        let presentation = RSVPWord("presentation")
        #expect(presentation.anchorIndex == 3)
        #expect(presentation.leftCount == 3)
        #expect(presentation.rightCount == 8)
    }
}

// MARK: - LazyChapterWords

struct LazyChapterWordsTests {

    @Test("Empty string has zero words")
    static func emptyString() throws {
        let model = LazyChapterWords(text: "")
        #expect(model.wordCount == 0)
        #expect(model.word(at: 0) == nil)
    }

    @Test("Single word")
    static func singleWord() throws {
        let model = LazyChapterWords(text: "Hello")
        #expect(model.wordCount == 1)
        #expect(model.word(at: 0)?.text == "Hello")
        #expect(model.word(at: 1) == nil)
    }

    @Test("Multiple words and spaces")
    static func multipleWords() throws {
        let model = LazyChapterWords(text: "  Hello   world  ")
        #expect(model.wordCount == 2)
        #expect(model.word(at: 0)?.text == "Hello")
        #expect(model.word(at: 1)?.text == "world")
        #expect(model.word(at: 2) == nil)
    }

    @Test("Sentence with punctuation")
    static func sentence() throws {
        let model = LazyChapterWords(text: "This is a test.")
        #expect(model.wordCount == 5)
        #expect(model.word(at: 0)?.text == "This")
        #expect(model.word(at: 4)?.text == "test.")
    }
}

// MARK: - Chapter content helper (mirrors BookPlayerView logic for testing)

struct ChapterHasContentTests {

    private static func chapterHasContent(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        return trimmed.split(whereSeparator: \.isWhitespace).contains { !$0.isEmpty }
    }

    @Test("Empty or whitespace is not content")
    static func emptyNotContent() throws {
        #expect(Self.chapterHasContent("") == false)
        #expect(Self.chapterHasContent("   ") == false)
        #expect(Self.chapterHasContent("\n\t") == false)
    }

    @Test("Text with words is content")
    static func hasContent() throws {
        #expect(Self.chapterHasContent("Hello") == true)
        #expect(Self.chapterHasContent("  Hello world  ") == true)
    }
}
