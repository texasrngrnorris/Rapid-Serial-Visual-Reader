//  LibraryView.swift
//  ReadSVP
//  Created by Alex Boris on 2/22/26.

import SwiftUI
import CoreData
import UniformTypeIdentifiers
import EPUBKit

enum LibrarySort: String, CaseIterable, Identifiable {
    case recent
    case title
    case author

    var id: String { rawValue }

    var label: String {
        switch self {
        case .recent: return "Recent"
        case .title: return "Title"
        case .author: return "Author"
        }
    }
}

private let libraryFetchRequest: NSFetchRequest<LibraryBook> = {
    let r = NSFetchRequest<LibraryBook>(entityName: "LibraryBook")
    r.sortDescriptors = [NSSortDescriptor(keyPath: \LibraryBook.addedAt, ascending: false)]
    r.fetchBatchSize = 24
    return r
}()

struct LibraryView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @Binding var appearance: AppAppearance

    @FetchRequest(fetchRequest: libraryFetchRequest)
    private var books: FetchedResults<LibraryBook>

    @State private var sort: LibrarySort = .recent
    @State private var searchText: String = ""

    @State private var isImporting = false
    @State private var importErrorMessage: String?
    @State private var importProgressText: String?
    @State private var bookToDelete: LibraryBook?
    @State private var isShowingAppearance = false

    var body: some View {
        NavigationView {
            List {
                if !filteredBooks.isEmpty {
                    ForEach(filteredBooks) { book in
                        NavigationLink(destination: BookPlayerView(book: book)) {
                            LibraryBookRow(book: book)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                bookToDelete = book
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "books.vertical")
                            .font(.system(size: 40))
                            .foregroundStyle(.secondary)
                        Text("No books yet")
                            .font(.headline)
                        Text("Tap + to import an EPUB into your library.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text("Only EPUB is supported. For AZW3 or other formats, convert to EPUB first (e.g. with Calibre on desktop).")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                            .padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity, minHeight: 220)
                    .listRowSeparator(.hidden)
                }
            }
            .navigationTitle("Library")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Picker("Sort", selection: $sort) {
                        ForEach(LibrarySort.allCases) { option in
                            Text(option.label).tag(option)
                        }
                    }
                    .pickerStyle(.menu)
                }

                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 16) {
                        Button {
                            isShowingAppearance = true
                        } label: {
                            Image(systemName: "circle.lefthalf.filled")
                        }
                        .accessibilityLabel("Appearance")

                        Button {
                            isImporting = true
                        } label: {
                            Image(systemName: "plus")
                        }
                        .accessibilityLabel("Add Book")
                    }
                }
            }
            .sheet(isPresented: $isShowingAppearance) {
                NavigationView {
                    Form {
                        Section("Appearance") {
                            Picker("Theme", selection: $appearance) {
                                ForEach(AppAppearance.allCases) { option in
                                    Text(option.label).tag(option)
                                }
                            }
                            .pickerStyle(.segmented)
                        }
                    }
                    .navigationTitle("Appearance")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .navigationBarTrailing) {
                            Button("Done") { isShowingAppearance = false }
                        }
                    }
                }
            }
            .searchable(text: $searchText, prompt: "Search title or author")
            .fileImporter(
                isPresented: $isImporting,
                allowedContentTypes: [UTType(filenameExtension: "epub") ?? .data],
                allowsMultipleSelection: false
            ) { result in
                Task {
                    do {
                        let urls = try result.get()
                        guard let sourceURL = urls.first else { return }
                        importProgressText = "Importing…"
                        try await importEPUB(from: sourceURL)
                        importProgressText = nil
                    } catch {
                        importProgressText = nil
                        importErrorMessage = error.localizedDescription
                    }
                }
            }
            .alert("Import failed", isPresented: Binding(get: {
                importErrorMessage != nil
            }, set: { newValue in
                if !newValue { importErrorMessage = nil }
            })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(importErrorMessage ?? "Unknown error")
            }
            .overlay(alignment: .center) {
                if let importProgressText {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text(importProgressText)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(20)
                    .background(.ultraThinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                }
            }
            .alert("Delete book?", isPresented: Binding(get: { bookToDelete != nil }, set: { if !$0 { bookToDelete = nil } })) {
                Button("Cancel", role: .cancel) { bookToDelete = nil }
                Button("Delete", role: .destructive) {
                    if let book = bookToDelete {
                        deleteBook(book)
                        bookToDelete = nil
                    }
                }
            } message: {
                Text("This will remove the book from your library. Your original ebook file is not deleted.")
            }
        }
    }

    private func deleteBook(_ book: LibraryBook) {
        viewContext.delete(book)
        try? viewContext.save()
    }

    private var filteredBooks: [LibraryBook] {
        let base = books.filter { book in
            if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return true
            }
            let q = searchText.lowercased()
            let title = (book.title ?? "").lowercased()
            let author = (book.author ?? "").lowercased()
            return title.contains(q) || author.contains(q)
        }

        switch sort {
        case .recent:
            return base
        case .title:
            return base.sorted { ($0.title ?? "").localizedCaseInsensitiveCompare($1.title ?? "") == .orderedAscending }
        case .author:
            return base.sorted { ($0.author ?? "").localizedCaseInsensitiveCompare($1.author ?? "") == .orderedAscending }
        }
    }

    private func importEPUB(from sourceURL: URL) async throws {
        let didStartAccessing = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if didStartAccessing { sourceURL.stopAccessingSecurityScopedResource() }
        }

        let fileManager = FileManager.default
        let documentsDir = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
        let libraryDir = documentsDir.appendingPathComponent("Library", isDirectory: true)
        try fileManager.createDirectory(at: libraryDir, withIntermediateDirectories: true)

        let ext = sourceURL.pathExtension.isEmpty ? "epub" : sourceURL.pathExtension
        let baseName = sourceURL.deletingPathExtension().lastPathComponent
        let destinationURL = libraryDir.appendingPathComponent("\(baseName)-\(UUID().uuidString).\(ext)")
        try fileManager.copyItem(at: sourceURL, to: destinationURL)

        // Heavy work off the main thread: parse metadata + chapter titles only.
        let (title, author, chapterTitles) = try await Task.detached(priority: .userInitiated) {
            let epub = EPUBDocument(url: destinationURL)
            let resolvedTitle = epub?.title ?? baseName
            let resolvedAuthor = epub?.author
            let titles = try await EPUBParser.listChapterTitles(destinationURL.path)
            return (resolvedTitle, resolvedAuthor, titles)
        }.value

        await MainActor.run {
            let book = LibraryBook(context: viewContext)
            book.id = UUID()
            book.title = title
            book.author = author
            book.filePath = destinationURL.path
            book.addedAt = Date()
            book.lastChapterIndex = 0
            book.lastWordIndex = 0
            book.completed = false

            let chapterSet = book.mutableOrderedSetValue(forKey: "chapters")
            for (i, chapterTitle) in chapterTitles.enumerated() {
                let ch = BookChapter(context: viewContext)
                ch.id = UUID()
                ch.index = Int16(i)
                ch.title = chapterTitle
                ch.content = nil
                ch.book = book
                chapterSet.add(ch)
            }

            try? viewContext.save()
        }
    }
}

// MARK: - Library book row with cover placeholder and progress to the right
private struct LibraryBookRow: View {
    let book: LibraryBook

    private var progressPercent: Int? {
        let chapters = book.chaptersArray
        if chapters.isEmpty { return nil }
        if book.completed == true { return 100 }
        let p = (Int(book.lastChapterIndex) + 1) * 100 / chapters.count
        return min(100, max(0, p))
    }

    private var isComplete: Bool { progressPercent == 100 }

    var body: some View {
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 6)
                .fill(Color(.tertiarySystemFill))
                .frame(width: 48, height: 60)
                .overlay {
                    Image(systemName: "book.closed.fill")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                }
            VStack(alignment: .leading, spacing: 4) {
                Text(book.title ?? "Untitled")
                    .font(.headline)
                Text(book.author ?? "Unknown Author")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if let percent = progressPercent {
                    Text("\(percent)%")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(isComplete ? Color(red: 0.2, green: 0.15, blue: 0) : .secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(isComplete ? Color(red: 1, green: 0.84, blue: 0) : Color(.quaternaryLabel), in: Capsule())
                } else {
                    Text("Not started")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
    }
}

