//  EPUBParser.swift
//  ReadSVP
//  Created by Alex Boris on 2/22/26.

import EPUBKit
import Foundation
internal import UIKit

/// EPUB parsing and chapter loading. All public methods that open or use the document cache
/// (listChapterTitles, loadChapterText) must be called from the MainActor to avoid races on the static cache.
class EPUBParser {
    /// Reuse one document per path so we don't reopen the EPUB for each chapter (avoids parse failures on second open). MainActor-only.
    private static var documentCachePath: String?
    private static var documentCache: EPUBDocument?

    static func listChapterTitles(_ path: String) throws -> [String] {
        let url = URL(fileURLWithPath: path)
        guard let epub = EPUBDocument(url: url) else {
            throw NSError(domain: "EPUBKit", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to parse EPUB"])
        }

        var pathToTitle: [String: String] = [:]
        collectTitles(from: epub.tableOfContents, into: &pathToTitle)

        var titles: [String] = []
        var chapterIndex = 0
        for spineItem in epub.spine.items {
            guard let manifestItem = epub.manifest.items[spineItem.idref],
                  manifestItem.mediaType == .xHTML else {
                continue
            }
            let title = resolveTitle(for: manifestItem.path, pathToTitle: pathToTitle, chapterIndex: chapterIndex)
            titles.append(title)
            chapterIndex += 1
        }
        return titles
    }

    /// Must be called from MainActor. Reuses a single EPUBDocument per path to avoid "Failed to parse EPUB" on non-first chapters.
    static func loadChapterText(_ path: String, chapterIndex: Int) throws -> String {
        let cacheURL = try cachedChapterURL(epubPath: path, chapterIndex: chapterIndex)
        if let cached = try? String(contentsOf: cacheURL, encoding: .utf8), !cached.isEmpty {
            return cached
        }

        let url = URL(fileURLWithPath: path)
        let epub: EPUBDocument
        if documentCachePath == path, let cached = documentCache {
            epub = cached
        } else {
            documentCache = nil
            documentCachePath = nil
            guard let opened = EPUBDocument(url: url) else {
                throw NSError(domain: "EPUBKit", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to parse EPUB"])
            }
            epub = opened
            documentCache = opened
            documentCachePath = path
        }

        let xhtmlItems = epub.spine.items.compactMap { spineItem -> EPUBManifestItem? in
            guard let item = epub.manifest.items[spineItem.idref], item.mediaType == .xHTML else { return nil }
            return item
        }

        guard xhtmlItems.indices.contains(chapterIndex) else {
            throw NSError(domain: "EPUBKit", code: 5, userInfo: [NSLocalizedDescriptionKey: "Chapter index out of range"])
        }

        let manifestItem = xhtmlItems[chapterIndex]
        let contentURL = epub.contentDirectory.appendingPathComponent(manifestItem.path)
        let htmlData = try Data(contentsOf: contentURL)
        let plainText = try htmlToPlainText(htmlData)
        let text = plainText.replacingOccurrences(of: "\n", with: " ")

        try? text.write(to: cacheURL, atomically: true, encoding: .utf8)
        return text
    }

    private static func collectTitles(from toc: EPUBTableOfContents, into map: inout [String: String]) {
        if let path = toc.item {
            let key = path.components(separatedBy: "#").first ?? path
            map[key] = toc.label
            if let lastComponent = path.split(separator: "/").last.map(String.init) {
                let baseKey = lastComponent.components(separatedBy: "#").first ?? lastComponent
                if map[baseKey] == nil { map[baseKey] = toc.label }
            }
        }
        toc.subTable?.forEach { collectTitles(from: $0, into: &map) }
    }

    private static func resolveTitle(for path: String, pathToTitle: [String: String], chapterIndex: Int) -> String {
        if let title = pathToTitle[path] { return title }
        let lastComponent = (path as NSString).lastPathComponent
        if let title = pathToTitle[lastComponent] { return title }
        return "Chapter \(chapterIndex + 1)"
    }

    private static func htmlToPlainText(_ data: Data) throws -> String {
        let options: [NSAttributedString.DocumentReadingOptionKey: Any] = [
            .documentType: NSAttributedString.DocumentType.html,
            .characterEncoding: String.Encoding.utf8.rawValue
        ]
        let attributed = try NSAttributedString(data: data, options: options, documentAttributes: nil)
        return attributed.string
    }

    private static func cachedChapterURL(epubPath: String, chapterIndex: Int) throws -> URL {
        let fm = FileManager.default
        let caches = try fm.url(for: .cachesDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let dir = caches.appendingPathComponent("ReadSVPTextCache", isDirectory: true)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)

        let key = "\(epubPath)-\(chapterIndex)".data(using: .utf8) ?? Data()
        let hash = key.reduce(into: UInt64(14695981039346656037)) { acc, byte in
            acc ^= UInt64(byte)
            acc &*= 1099511628211
        }
        return dir.appendingPathComponent(String(format: "%016llx.txt", hash))
    }
}
