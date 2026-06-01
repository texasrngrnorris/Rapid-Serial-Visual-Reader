//  BookPlayerView.swift
//  ReadSVP
//  Created by Alex Boris on 2/22/26.
import SwiftUI
import CoreData

struct BookPlayerView: View {
    @Environment(\.managedObjectContext) private var viewContext

    @ObservedObject var book: LibraryBook

    @State private var selectedChapterIndex: Int = 0
    @State private var lastWordIndex: Int = 0

    @State private var isShowingSettings = false
    @State private var isShowingChapters = false
    @State private var startPlayingWhenReady = false

    @State private var chapterText: String = ""
    @State private var isLoadingChapter = false
    @State private var chapterLoadError: String?

    @AppStorage("rsvp_wpm") private var wpm: Double = 300
    @AppStorage("rsvp_font_choice") private var fontChoiceRaw: String = RSVPFontChoice.systemMonospaced.rawValue
    @AppStorage("rsvp_text_color") private var textColorHex: String = "#FFFFFFFF"
    @AppStorage("rsvp_anchor_color") private var anchorColorHex: String = "#FF0000FF"
    @AppStorage("rsvp_background_color") private var backgroundColorHex: String = "#000000FF"
    @AppStorage("rsvp_fade_effect") private var fadeEffectEnabled: Bool = false
    @AppStorage("rsvp_fade_duration") private var fadeDuration: Double = 0.12
    @AppStorage("rsvp_pause_on_punctuation") private var pauseOnPunctuation: Bool = false
    @AppStorage("rsvp_punctuation_multiplier") private var punctuationMultiplier: Double = 2.0

    var body: some View {
        let chapters = book.chaptersArray
        let chapter = chapters.indices.contains(selectedChapterIndex) ? chapters[selectedChapterIndex] : nil
        let chapterTitle = chapter?.title ?? "Chapter \(selectedChapterIndex + 1)"

        RSVPReaderView(
            text: chapterText,
            initialWordIndex: lastWordIndex,
            onWordIndexChange: { newIndex in
                lastWordIndex = newIndex
                persistProgressIfNeeded(newIndex: newIndex)
                markCompletedIfFinished(newIndex: newIndex)
            },
            onReachedEnd: { reply in
                let hasNext = (selectedChapterIndex + 1) < chapters.count
                if hasNext { advanceToNextChapterIfAvailable(chapters: chapters) }
                reply(hasNext)
            },
            onStepBackPastStart: { stepBackToPreviousChapter(chapters: chapters) },
            onStepForwardPastEnd: { stepForwardToNextChapter(chapters: chapters) },
            showsPlaybackControls: true,
            accessoryView: AnyView(chapterMenu(title: chapterTitle, chapters: chapters)),
            startPlayingWhenReady: $startPlayingWhenReady,
            wpm: $wpm,
            backgroundColor: backgroundColorBinding,
            textColor: textColorBinding,
            anchorColor: anchorColorBinding,
            fontChoice: fontChoiceBinding,
            fadeEffectEnabled: $fadeEffectEnabled,
            fadeDuration: $fadeDuration,
            pauseOnPunctuation: $pauseOnPunctuation,
            punctuationMultiplier: $punctuationMultiplier
        )
        .id(chapterText.isEmpty ? "empty" : "loaded-\(selectedChapterIndex)")
        .navigationTitle(book.title ?? "Untitled")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    isShowingSettings = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                }
                .accessibilityLabel("Playback Settings")
            }
        }
        .sheet(isPresented: $isShowingSettings) {
            NavigationView {
                Form {
                    Section("Playback") {
                        HStack {
                            Text("Speed (wpm)")
                            Spacer()
                            HStack(spacing: 12) {
                                Button { wpm = max(100, min(1000, wpm) - 25) } label: {
                                    Image(systemName: "minus.circle.fill")
                                        .font(.title2)
                                }
                                .buttonStyle(.borderless)
                                TextField("WPM", value: Binding(
                                    get: { wpm },
                                    set: { wpm = min(1000, max(100, $0)) }
                                ), format: .number)
                                    .keyboardType(.numberPad)
                                    .multilineTextAlignment(.center)
                                    .frame(width: 72)
                                Button { wpm = min(1000, max(100, wpm) + 25) } label: {
                                    Image(systemName: "plus.circle.fill")
                                        .font(.title2)
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                        Toggle("Fade effect", isOn: $fadeEffectEnabled)
                        if fadeEffectEnabled {
                            HStack {
                                Text("Fade duration")
                                Spacer()
                                Text("\(String(format: "%.0f", fadeDuration * 1000)) ms")
                                    .foregroundColor(.secondary)
                                Slider(value: $fadeDuration, in: 0.05...0.35, step: 0.01)
                                    .frame(width: 120)
                            }
                        }
                        Toggle("Pause on punctuation", isOn: $pauseOnPunctuation)
                        if pauseOnPunctuation {
                            Stepper("Pause multiplier: \(String(format: "%.1f", punctuationMultiplier))×", value: $punctuationMultiplier, in: 1.0...4.0, step: 0.5)
                        }
                    }

                    Section("Appearance") {
                        Picker("Font", selection: fontChoiceBinding) {
                            ForEach(RSVPFontChoice.allCases) { choice in
                                Text(choice.displayName).tag(choice)
                            }
                        }

                        ColorPicker("Text Color", selection: textColorBinding)
                        ColorPicker("Anchor Color", selection: anchorColorBinding)
                        ColorPicker("Background", selection: backgroundColorBinding)

                        RSVPAppearancePreview(
                            fontChoice: fontChoiceBinding.wrappedValue,
                            textColor: textColorBinding.wrappedValue,
                            anchorColor: anchorColorBinding.wrappedValue,
                            backgroundColor: backgroundColorBinding.wrappedValue
                        )
                    }
                }
                .navigationTitle("Settings")
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) {
                        Button("Done") { isShowingSettings = false }
                    }
                }
            }
        }
        .sheet(isPresented: $isShowingChapters) {
            chapterPickerSheet(chapters: book.chaptersArray)
        }
        .onAppear {
            selectedChapterIndex = Int(book.lastChapterIndex)
            lastWordIndex = Int(book.lastWordIndex)
            Task { await loadChapterIfNeeded(chapters: chapters) }
        }
        .onChange(of: selectedChapterIndex) { _, _ in
            Task { await loadChapterIfNeeded(chapters: chapters) }
        }
        .onDisappear {
            persistProgress(forceSave: true)
        }
        .alert("Chapter failed to load", isPresented: Binding(get: {
            chapterLoadError != nil
        }, set: { newValue in
            if !newValue { chapterLoadError = nil }
        })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(chapterLoadError ?? "Unknown error")
        }
        .overlay(alignment: .center) {
            if isLoadingChapter {
                VStack(spacing: 12) {
                    ProgressView()
                    Text("Loading chapter…")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(20)
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 16))
            }
        }
    }

    private func selectChapter(_ index: Int) {
        selectedChapterIndex = index
        lastWordIndex = 0
        book.lastChapterIndex = Int16(index)
        book.lastWordIndex = 0
        try? viewContext.save()
    }

    private func persistProgressIfNeeded(newIndex: Int) {
        // Avoid saving CoreData on every tick.
        if newIndex > 0, newIndex % 25 == 0 {
            persistProgress(forceSave: true)
        }
    }

    private func persistProgress(forceSave: Bool) {
        book.lastChapterIndex = Int16(selectedChapterIndex)
        book.lastWordIndex = Int32(lastWordIndex)
        if forceSave {
            try? viewContext.save()
        }
    }

    private func markCompletedIfFinished(newIndex: Int) {
        let chapters = book.chaptersArray
        guard !chapters.isEmpty, selectedChapterIndex == chapters.count - 1 else { return }
        let wordCount = chapterText.split(whereSeparator: \.isWhitespace).filter { !$0.isEmpty }.count
        guard wordCount > 0, newIndex >= wordCount - 1 else { return }
        book.completed = true
        try? viewContext.save()
    }

    private var fontChoiceBinding: Binding<RSVPFontChoice> {
        Binding(
            get: { RSVPFontChoice(rawValue: fontChoiceRaw) ?? .systemMonospaced },
            set: { fontChoiceRaw = $0.rawValue }
        )
    }

    private var textColorBinding: Binding<Color> {
        Binding(
            get: { Color(hexRGBA: textColorHex) ?? .white },
            set: { textColorHex = $0.hexRGBAString() ?? "#FFFFFFFF" }
        )
    }

    private var anchorColorBinding: Binding<Color> {
        Binding(
            get: { Color(hexRGBA: anchorColorHex) ?? .red },
            set: { anchorColorHex = $0.hexRGBAString() ?? "#FF0000FF" }
        )
    }

    private var backgroundColorBinding: Binding<Color> {
        Binding(
            get: { Color(hexRGBA: backgroundColorHex) ?? .black },
            set: { backgroundColorHex = $0.hexRGBAString() ?? "#000000FF" }
        )
    }

    private func chapterMenu(title: String, chapters: [BookChapter]) -> some View {
        Button {
            isShowingChapters = true
        } label: {
            HStack(spacing: 6) {
                Text(title)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .font(.subheadline.weight(.medium))
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
            }
            .foregroundStyle(textColorBinding.wrappedValue)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial)
            .clipShape(Capsule())
        }
        .padding(.bottom, 8)
    }

    private func chapterPickerSheet(chapters: [BookChapter]) -> some View {
        List {
            ForEach(chapters) { ch in
                let idx = Int(ch.index)
                Button {
                    selectChapter(idx)
                    isShowingChapters = false
                } label: {
                    HStack {
                        Text(ch.title ?? "Chapter \(idx + 1)")
                            .foregroundStyle(.primary)
                        Spacer()
                        if idx == selectedChapterIndex {
                            Image(systemName: "checkmark")
                                .foregroundStyle(.tint)
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .frame(height: min(280, CGFloat(chapters.count) * 44 + 24))
        .presentationDetents([.height(min(280, CGFloat(chapters.count) * 44 + 24))])
        .presentationDragIndicator(.visible)
    }

    private static func chapterHasContent(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        return trimmed.split(whereSeparator: \.isWhitespace).contains { !$0.isEmpty }
    }

    /// Skip back 15 from first word: go to previous chapter at max(0, wordCount - 15).
    private func stepBackToPreviousChapter(chapters: [BookChapter]) {
        guard selectedChapterIndex > 0 else { return }
        let prevIndex = selectedChapterIndex - 1
        Task { @MainActor in
            await loadChapterAtIndex(chapters: chapters, index: prevIndex) { loaded in
                let wordCount = loaded.split(whereSeparator: \.isWhitespace).filter { !$0.isEmpty }.count
                lastWordIndex = max(0, wordCount - 15)
            }
        }
    }

    /// Skip forward 15 past end: go to next chapter at the beginning (first word).
    private func stepForwardToNextChapter(chapters: [BookChapter]) {
        guard selectedChapterIndex + 1 < chapters.count else { return }
        let nextIndex = selectedChapterIndex + 1
        Task { @MainActor in
            await loadChapterAtIndex(chapters: chapters, index: nextIndex) { _ in
                lastWordIndex = 0
            }
        }
    }

    /// Load chapter at index and run the given block with the loaded text (to set lastWordIndex etc.).
    @MainActor
    private func loadChapterAtIndex(chapters: [BookChapter], index: Int, then: (String) -> Void) async {
        guard chapters.indices.contains(index), let epubPath = book.filePath else { return }
        let ch = chapters[index]
        do {
            let loaded: String
            if let stored = ch.content.flatMap({ $0.isEmpty ? nil : $0 }) {
                loaded = stored
            } else {
                loaded = try EPUBParser.loadChapterText(epubPath, chapterIndex: index)
            }
            guard Self.chapterHasContent(loaded) else { return }
            selectedChapterIndex = index
            then(loaded)
            chapterText = loaded
        } catch {
            chapterLoadError = error.localizedDescription
        }
    }

    /// Called when reader reaches the last word of the current chapter. Loads next chapter and continues playback. Skips empty chapters.
    private func advanceToNextChapterIfAvailable(chapters: [BookChapter]) {
        guard chapters.indices.contains(selectedChapterIndex + 1), let epubPath = book.filePath else { return }

        Task { @MainActor in
            isLoadingChapter = true
            defer { isLoadingChapter = false }
            var tryIndex = selectedChapterIndex + 1
            while tryIndex < chapters.count {
                let ch = chapters[tryIndex]
                do {
                    let loaded: String
                    if let stored = ch.content.flatMap({ $0.isEmpty ? nil : $0 }) {
                        loaded = stored
                    } else {
                        loaded = try EPUBParser.loadChapterText(epubPath, chapterIndex: tryIndex)
                    }
                    guard Self.chapterHasContent(loaded) else {
                        tryIndex += 1
                        continue
                    }
                    selectedChapterIndex = tryIndex
                    lastWordIndex = 0
                    chapterText = loaded
                    startPlayingWhenReady = true
                    return
                } catch {
                    tryIndex += 1
                    if tryIndex >= chapters.count {
                        chapterLoadError = error.localizedDescription
                    }
                }
            }
        }
    }

    @MainActor
    private func loadChapterIfNeeded(chapters: [BookChapter]) async {
        guard !chapters.isEmpty, let epubPath = book.filePath else {
            chapterText = ""
            return
        }
        isLoadingChapter = true
        defer { isLoadingChapter = false }

        var tryIndex = selectedChapterIndex
        while tryIndex < chapters.count {
            let selected = chapters[tryIndex]
            do {
                let loaded: String
                if let stored = selected.content, !stored.isEmpty {
                    loaded = stored
                } else {
                    loaded = try EPUBParser.loadChapterText(epubPath, chapterIndex: tryIndex)
                }
                guard Self.chapterHasContent(loaded) else {
                    tryIndex += 1
                    continue
                }
                selectedChapterIndex = tryIndex
                lastWordIndex = 0
                chapterText = loaded
                return
            } catch {
                tryIndex += 1
                if tryIndex >= chapters.count {
                    chapterText = ""
                    chapterLoadError = error.localizedDescription
                }
            }
        }
        chapterText = ""
    }
}
