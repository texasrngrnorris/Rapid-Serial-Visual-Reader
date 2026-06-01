//  Persistence.swift
//  ReadSVP
//  Created by Alex Boris on 2/22/26.

import CoreData

struct PersistenceController {
    static let shared = PersistenceController()

    /// In-memory store with one book seeded from bundled minimal.epub. Use when launch argument "-ReadSVP_UITestSeed" is set.
    private static var _uitest: PersistenceController?
    static func uitest() -> PersistenceController {
        if _uitest == nil {
            _uitest = PersistenceController(inMemory: true, seedForUITest: true)
        }
        return _uitest!
    }

    @MainActor
    static let preview: PersistenceController = {
        let result = PersistenceController(inMemory: true)
        let viewContext = result.container.viewContext
        // Create sample library data for previews (no Item entities).
        let book = LibraryBook(context: viewContext)
        book.id = UUID()
        book.title = "Sample Book"
        book.author = "Author"
        book.filePath = "/tmp/sample.epub"
        book.addedAt = Date()
        book.lastChapterIndex = 0
        book.lastWordIndex = 0
        book.completed = false
        for i in 0..<3 {
            let ch = BookChapter(context: viewContext)
            ch.id = UUID()
            ch.index = Int16(i)
            ch.title = "Chapter \(i + 1)"
            ch.content = nil
            ch.book = book
            book.mutableOrderedSetValue(forKey: "chapters").add(ch)
        }
        try? viewContext.save()
        return result
    }()

    let container: NSPersistentContainer

    init(inMemory: Bool = false, seedForUITest: Bool = false) {
        container = NSPersistentContainer(name: "ReadSVP")
        if inMemory, let firstDescription = container.persistentStoreDescriptions.first {
            firstDescription.url = URL(fileURLWithPath: "/dev/null")
        }
        let containerRef = container
        container.loadPersistentStores(completionHandler: { (storeDescription, error) in
            if let error = error as NSError? {
                print("ReadSVP Core Data: failed to load store \(storeDescription.url?.absoluteString ?? ""): \(error), \(error.userInfo)")
                return
            }
            if seedForUITest {
                Self.seedUITestLibrary(container: containerRef)
            }
        })
        container.viewContext.automaticallyMergesChangesFromParent = true
    }

    /// Copies bundled minimal.epub to Documents/Library and creates one LibraryBook with one chapter for UI testing.
    private static func seedUITestLibrary(container: NSPersistentContainer) {
        guard let sourceURL = Bundle.main.url(forResource: "minimal", withExtension: "epub", subdirectory: "TestResources")
            ?? Bundle.main.url(forResource: "minimal", withExtension: "epub") else { return }
        let fm = FileManager.default
        guard let documentsDir = fm.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let libraryDir = documentsDir.appendingPathComponent("Library", isDirectory: true)
        try? fm.createDirectory(at: libraryDir, withIntermediateDirectories: true)
        let destURL = libraryDir.appendingPathComponent("test-seed-\(UUID().uuidString).epub")
        try? fm.copyItem(at: sourceURL, to: destURL)
        let destPath = destURL.path

        DispatchQueue.main.async {
            let ctx = container.viewContext
            let book = LibraryBook(context: ctx)
            book.id = UUID()
            book.title = "Test Book"
            book.author = "Test Author"
            book.filePath = destPath
            book.addedAt = Date()
            book.lastChapterIndex = 0
            book.lastWordIndex = 0
            book.completed = false
        for i in 0..<2 {
            let ch = BookChapter(context: ctx)
            ch.id = UUID()
            ch.index = Int16(i)
            ch.title = "Chapter \(i + 1)"
            ch.content = nil
            ch.book = book
            book.mutableOrderedSetValue(forKey: "chapters").add(ch)
        }
            try? ctx.save()
        }
    }
}
