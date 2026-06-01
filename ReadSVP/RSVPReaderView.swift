//
//  RSVPReaderView.swift
//  ReadSVP
//

import SwiftUI
internal import UIKit

enum RSVPFontChoice: String, CaseIterable, Identifiable {
    case systemMonospaced
    case menlo
    case courierNew

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .systemMonospaced: return "System Mono"
        case .menlo: return "Menlo"
        case .courierNew: return "Courier New"
        }
    }

    func font(size: CGFloat, weight: Font.Weight = .medium) -> Font {
        switch self {
        case .systemMonospaced:
            return .system(size: size, weight: weight, design: .monospaced)
        case .menlo:
            return .custom("Menlo", size: size).weight(weight)
        case .courierNew:
            return .custom("Courier New", size: size).weight(weight)
        }
    }

    /// Exact advance width (points) for one character in this font at the given size.
    /// Used so the anchor stays at a fixed screen position.
    func monospaceAdvance(size: CGFloat) -> CGFloat {
        let uiFont: UIFont
        switch self {
        case .systemMonospaced:
            uiFont = .monospacedSystemFont(ofSize: size, weight: .medium)
        case .menlo:
            uiFont = UIFont(name: "Menlo", size: size) ?? .monospacedSystemFont(ofSize: size, weight: .medium)
        case .courierNew:
            uiFont = UIFont(name: "Courier New", size: size) ?? .monospacedSystemFont(ofSize: size, weight: .medium)
        }
        let attr = NSAttributedString(string: "n", attributes: [.font: uiFont])
        return attr.size().width
    }
}

/// Represents a single RSVP word with its anchor position.
struct RSVPWord {
    let text: String
    let anchorIndex: Int
    let leftCount: Int
    let rightCount: Int

    init(_ text: String) {
        self.text = text
        let anchor = Self.anchorIndex(forLength: text.count)
        anchorIndex = anchor
        leftCount = anchor
        rightCount = max(0, text.count - anchor - 1)
    }

    /// Shared anchor index logic — single source of truth used by both RSVPWord and RSVPAppearancePreview.
    static func anchorIndex(forLength n: Int) -> Int {
        if n <= 3 { return 0 }
        if n <= 5 { return 1 }
        if n <= 9 { return 2 }
        return 3
    }
}

/// Lightweight chapter model: stores text + word ranges. Yields RSVPWord on demand.
struct LazyChapterWords {
    private let text: String
    private let wordRanges: [Range<String.Index>]

    var wordCount: Int { wordRanges.count }

    init(text: String) {
        self.text = text
        var ranges: [Range<String.Index>] = []
        var idx = text.startIndex
        while idx < text.endIndex {
            while idx < text.endIndex, text[idx].isWhitespace { idx = text.index(after: idx) }
            if idx == text.endIndex { break }
            let start = idx
            idx = text.index(after: idx)
            while idx < text.endIndex, !text[idx].isWhitespace { idx = text.index(after: idx) }
            ranges.append(start..<idx)
        }
        wordRanges = ranges
    }

    func word(at index: Int) -> RSVPWord? {
        guard wordRanges.indices.contains(index) else { return nil }
        return RSVPWord(String(text[wordRanges[index]]))
    }
}

struct RSVPReaderView: View {
    let text: String
    let initialWordIndex: Int
    let onWordIndexChange: ((Int) -> Void)?
    /// Called when reader reaches the last word. Reply `true` if advancing to next chapter, `false` if no next chapter.
    let onReachedEnd: (((Bool) -> Void) -> Void)?
    /// Called when user skips back 15 from the first word; parent should go to previous chapter.
    let onStepBackPastStart: (() -> Void)?
    /// Called when user skips forward 15 past the end; parent should go to next chapter.
    let onStepForwardPastEnd: (() -> Void)?
    let showsPlaybackControls: Bool
    let accessoryView: AnyView?
    @Binding var startPlayingWhenReady: Bool

    @State private var wordModel: LazyChapterWords?
    @State private var currentIndex: Int = 0
    @State private var isPlaying: Bool = false
    @State private var timer: Timer?

    @Binding private var wpm: Double
    @Binding private var backgroundColor: Color
    @Binding private var textColor: Color
    @Binding private var anchorColor: Color
    @Binding private var fontChoice: RSVPFontChoice
    @Binding private var fadeEffectEnabled: Bool
    @Binding private var fadeDuration: Double
    @Binding private var pauseOnPunctuation: Bool
    @Binding private var punctuationMultiplier: Double

    private static let targetCharCount: CGFloat = 14
    private let anchorGuideHeight: CGFloat = 16
    private let anchorGuideGap: CGFloat = 20

    private var secondsPerWord: TimeInterval {
        60.0 / max(wpm, 1)
    }

    init(
        text: String,
        initialWordIndex: Int = 0,
        onWordIndexChange: ((Int) -> Void)? = nil,
        onReachedEnd: (((Bool) -> Void) -> Void)? = nil,
        onStepBackPastStart: (() -> Void)? = nil,
        onStepForwardPastEnd: (() -> Void)? = nil,
        showsPlaybackControls: Bool = true,
        accessoryView: AnyView? = nil,
        startPlayingWhenReady: Binding<Bool> = .constant(false),
        wpm: Binding<Double> = .constant(300),
        backgroundColor: Binding<Color> = .constant(.black),
        textColor: Binding<Color> = .constant(.white),
        anchorColor: Binding<Color> = .constant(.red),
        fontChoice: Binding<RSVPFontChoice> = .constant(.systemMonospaced),
        fadeEffectEnabled: Binding<Bool> = .constant(false),
        fadeDuration: Binding<Double> = .constant(0.12),
        pauseOnPunctuation: Binding<Bool> = .constant(false),
        punctuationMultiplier: Binding<Double> = .constant(2.0)
    ) {
        self.text = text
        self.initialWordIndex = initialWordIndex
        self.onWordIndexChange = onWordIndexChange
        self.onReachedEnd = onReachedEnd
        self.onStepBackPastStart = onStepBackPastStart
        self.onStepForwardPastEnd = onStepForwardPastEnd
        self.showsPlaybackControls = showsPlaybackControls
        self.accessoryView = accessoryView
        _startPlayingWhenReady = startPlayingWhenReady
        _wpm = wpm
        _backgroundColor = backgroundColor
        _textColor = textColor
        _anchorColor = anchorColor
        _fontChoice = fontChoice
        _fadeEffectEnabled = fadeEffectEnabled
        _fadeDuration = fadeDuration
        _pauseOnPunctuation = pauseOnPunctuation
        _punctuationMultiplier = punctuationMultiplier
    }

    private static func controlsHeight(for geometry: GeometryProxy) -> CGFloat {
        min(220, max(140, geometry.size.height * 0.32))
    }

    var body: some View {
        GeometryReader { geometry in
            let controlsH = Self.controlsHeight(for: geometry)
            // Font sizing uses the full height minus controls so word size is
            // stable whether controls are visible or not.
            let availableWidth = min(geometry.size.width - 32, 520)
            let verticalSpace = geometry.size.height - controlsH - 48
            let sizeByWidth = (availableWidth - 16) / Self.targetCharCount
            let sizeByHeight = verticalSpace / 2.2
            let fontSize = min(96, max(24, floor(min(sizeByWidth, sizeByHeight))))

            ZStack(alignment: .bottom) {
                // ── Reading area: always fills the full screen ──────────────
                ZStack {
                    backgroundColor

                    GeometryReader { contentGeo in
                        let contentCenterX = contentGeo.size.width / 2

                        Group {
                            if let currentWord {
                                fixedAnchorWordView(word: currentWord, fontSize: fontSize, centerX: contentCenterX)
                                    .animation(fadeEffectEnabled ? .easeInOut(duration: fadeDuration) : nil, value: currentIndex)
                            } else {
                                Color.clear
                            }
                        }
                        .frame(width: contentGeo.size.width, height: contentGeo.size.height)
                    }
                    .padding(.vertical)
                }
                .cornerRadius(16)
                .padding(.horizontal)
                // Full-screen tap to pause — no controls in the layout to steal touches.
                .contentShape(Rectangle())
                .onTapGesture {
                    if isPlaying { togglePlay() }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                // ── Controls: overlaid at the bottom, never affect layout ───
                if showsPlaybackControls && !isPlaying {
                    VStack(spacing: 0) {
                        if let accessoryView {
                            accessoryView
                        }
                        controls
                    }
                    .frame(height: controlsH)
                    .background(backgroundColor)
                    .transition(
                        .asymmetric(
                            insertion: .opacity.combined(with: .scale(scale: 0.96, anchor: .bottom)),
                            removal:   .opacity.combined(with: .scale(scale: 0.96, anchor: .bottom))
                        )
                    )
                }
            }
            // Spring for insertion; slight delay on removal so accidental double-taps
            // don't flash the controls in and out.
            .animation(
                isPlaying
                    ? .spring(response: 0.3, dampingFraction: 0.85).delay(0.15)
                    : .spring(response: 0.3, dampingFraction: 0.85),
                value: isPlaying
            )
        }
        .background(backgroundColor.ignoresSafeArea())
        .onChange(of: wpm) { _, _ in
            if isPlaying { start() }
        }
        .onAppear {
            prepareForNewText(text, initialWordIndex: initialWordIndex)
            if startPlayingWhenReady {
                startPlayingWhenReady = false
                isPlaying = true
                start()
            }
        }
        .onChange(of: text) { _, newText in
            prepareForNewText(newText, initialWordIndex: initialWordIndex)
        }
        .onChange(of: currentIndex) { _, newValue in
            onWordIndexChange?(newValue)
        }
        .onDisappear {
            stop()
        }
    }

    private var currentWord: RSVPWord? {
        wordModel?.word(at: currentIndex)
    }

    // MARK: - Controls

    private var controls: some View {
        VStack(spacing: 16) {
            HStack(spacing: 24) {
                Button(action: stepBack15) {
                    Image(systemName: "gobackward.15")
                        .font(.title2)
                        .foregroundColor(.white)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Skip back 15 words")

                Button(action: togglePlay) {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 32))
                        .foregroundColor(.white)
                        .frame(width: 64, height: 64)
                        .background(Color.accentColor)
                        .clipShape(Circle())
                }
                .accessibilityLabel(isPlaying ? "Pause" : "Play")

                Button(action: stepForward15) {
                    Image(systemName: "goforward.15")
                        .font(.title2)
                        .foregroundColor(.white)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Skip forward 15 words")
            }

            progressBar

            HStack(spacing: 20) {
                Button {
                    wpm = max(100, wpm - 25)
                    if isPlaying { start() }
                } label: {
                    Image(systemName: "minus.circle.fill")
                        .font(.title2)
                        .foregroundColor(.white)
                }
                Text("\(Int(wpm)) wpm")
                    .foregroundColor(.white.opacity(0.9))
                    .font(.subheadline.weight(.medium))
                    .frame(minWidth: 80)
                Button {
                    wpm = min(1000, wpm + 25)
                    if isPlaying { start() }
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title2)
                        .foregroundColor(.white)
                }
            }
        }
        .padding()
    }

    private var progressBar: some View {
        let total = wordCount
        let progress = total > 0 ? Double(currentIndex + 1) / Double(total) : 0.0
        let remainingSeconds = Double(max(0, total - currentIndex - 1)) * secondsPerWord
        let timeText = formatTime(remainingSeconds)

        return VStack(spacing: 6) {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.white.opacity(0.25))
                        .frame(height: 6)
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.white.opacity(0.9))
                        .frame(width: max(0, g.size.width * progress), height: 6)
                }
            }
            .frame(height: 6)
            HStack {
                Text("\(currentIndex + 1) / \(total)")
                    .font(.caption)
                    .foregroundColor(.white.opacity(0.8))
                Spacer()
                if !timeText.isEmpty {
                    Text("\(timeText) left")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.8))
                }
            }
        }
    }

    private func formatTime(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "" }
        let s = Int(seconds.rounded())
        let m = s / 60
        let sec = s % 60
        if m > 0 { return "\(m):\(sec < 10 ? "0" : "")\(sec)" }
        return "0:\(sec < 10 ? "0" : "")\(sec)"
    }

    // MARK: - Playback

    private func togglePlay() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        isPlaying.toggle()
        if isPlaying { start() } else { stop() }
    }

    private func start() {
        stop()
        scheduleNextWord()
    }

    private func delayForWord(at index: Int) -> TimeInterval {
        var delay = secondsPerWord
        if pauseOnPunctuation, let word = wordModel?.word(at: index)?.text, !word.isEmpty {
            let last = word[word.index(before: word.endIndex)]
            if [".", "!", "?", ";", ",", ":"].contains(last) {
                delay *= punctuationMultiplier
            }
        }
        return max(0.05, delay)
    }

    private func scheduleNextWord() {
        guard isPlaying, wordCount > 0 else { return }
        let delay = delayForWord(at: currentIndex)
        // Note: self is a struct copy inside the closure — no retain cycle risk.
        timer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { _ in
            advance()
            if isPlaying { scheduleNextWord() }
        }
        if let t = timer { RunLoop.main.add(t, forMode: .common) }
    }

    private func stop() {
        timer?.invalidate()
        timer = nil
    }

    private var wordCount: Int { wordModel?.wordCount ?? 0 }

    private func advance() {
        guard wordCount > 0 else { return }
        if currentIndex < wordCount - 1 {
            currentIndex += 1
        } else {
            if let onReachedEnd {
                onReachedEnd { hasNextChapter in
                    if !hasNextChapter { isPlaying = false }
                    stop()
                }
            } else {
                isPlaying = false
                stop()
            }
        }
    }

    private func stepBack15() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        guard wordCount > 0 else { return }
        if currentIndex >= 15 { currentIndex -= 15; return }
        if currentIndex > 0 { currentIndex = 0; return }
        onStepBackPastStart?()
    }

    private func stepForward15() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        guard wordCount > 0 else { return }
        if currentIndex + 15 < wordCount { currentIndex += 15; return }
        if currentIndex < wordCount - 1 { currentIndex = wordCount - 1; return }
        onStepForwardPastEnd?()
    }

    /// FIX: LazyChapterWords is built on a background task to avoid blocking the main thread
    /// on long chapters, then published back on MainActor.
    private func prepareForNewText(_ newText: String, initialWordIndex: Int) {
        stop()
        isPlaying = false
        guard !newText.isEmpty else {
            wordModel = nil
            currentIndex = 0
            return
        }
        Task.detached(priority: .userInitiated) {
            let model = await LazyChapterWords(text: newText)
            let index = await min(max(0, initialWordIndex), max(0, model.wordCount - 1))
            await MainActor.run {
                wordModel = model
                currentIndex = index
            }
        }
    }

    // MARK: - Layout

    /// Pins the anchor character to exactly centerX within the content area.
    /// centerX comes from a GeometryReader placed *inside* the padded ZStack,
    /// so it reflects the true rendered width — no inset arithmetic needed.
    private func fixedAnchorWordView(word: RSVPWord, fontSize: CGFloat, centerX: CGFloat) -> some View {
        let advance = fontChoice.monospaceAdvance(size: fontSize)
        // How far the center of the anchor glyph sits from the word's leading edge.
        let anchorCenterInWord = (CGFloat(word.leftCount) + 0.5) * advance
        // Shift the word left so anchorCenterInWord lands exactly on centerX.
        let offsetX = centerX - anchorCenterInWord

        return ZStack(alignment: .leading) {
            Color.clear.frame(maxWidth: .infinity)
            wordView(for: word)
                .font(fontChoice.font(size: fontSize))
                .offset(x: offsetX)
        }
    }

    private func wordView(for word: RSVPWord) -> some View {
        let chars = Array(word.text)
        // Empty word guard: bail out before reaching segments.
        guard !chars.isEmpty else { return AnyView(Color.clear) }

        let (leftSegment, anchorChar, rightSegment) = segments(for: word)

        return AnyView(
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(leftSegment)
                    .foregroundColor(textColor)

                // Inlined AnchorGlyphView — was only used here so no reason for a separate struct.
                ZStack {
                    VStack(spacing: 0) {
                        Rectangle()
                            .fill(textColor.opacity(0.75))
                            .frame(width: 2, height: anchorGuideHeight)
                        Color.clear
                            .frame(height: anchorGuideGap)
                        Rectangle()
                            .fill(textColor.opacity(0.75))
                            .frame(width: 2, height: anchorGuideHeight)
                    }
                    Text(anchorChar)
                        .foregroundColor(anchorColor)
                }

                Text(rightSegment)
                    .foregroundColor(textColor)
            }
            .fixedSize(horizontal: true, vertical: false)
        )
    }

    private func segments(for word: RSVPWord) -> (String, String, String) {
        let chars = Array(word.text)
        let anchorIndex = min(max(word.anchorIndex, 0), chars.count - 1)
        return (
            String(chars.prefix(anchorIndex)),
            String(chars[anchorIndex]),
            String(chars.suffix(from: anchorIndex + 1))
        )
    }
}

// MARK: - Appearance Preview

/// Live preview of font and colors for the Settings appearance section.
struct RSVPAppearancePreview: View {
    let fontChoice: RSVPFontChoice
    let textColor: Color
    let anchorColor: Color
    let backgroundColor: Color

    private let sampleWord = "reading"
    private let previewFontSize: CGFloat = 28
    private let guideHeight: CGFloat = 10
    private let guideGap: CGFloat = 12

    var body: some View {
        let chars = Array(sampleWord)
        // FIX: uses shared anchorIndex(forLength:) instead of duplicated logic.
        let anchorIdx = RSVPWord.anchorIndex(forLength: chars.count)
        let leftPart = String(chars.prefix(anchorIdx))
        let anchorChar = String(chars[anchorIdx])
        let rightPart = String(chars.suffix(from: anchorIdx + 1))

        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(leftPart).foregroundColor(textColor)
            ZStack {
                VStack(spacing: 0) {
                    Rectangle().fill(textColor.opacity(0.75)).frame(width: 2, height: guideHeight)
                    Color.clear.frame(height: guideGap)
                    Rectangle().fill(textColor.opacity(0.75)).frame(width: 2, height: guideHeight)
                }
                Text(anchorChar).foregroundColor(anchorColor)
            }
            Text(rightPart).foregroundColor(textColor)
        }
        .font(fontChoice.font(size: previewFontSize))
        .fixedSize(horizontal: true, vertical: false)
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(backgroundColor)
        .cornerRadius(12)
        .padding(.vertical, 8)
    }
}

// MARK: - Preview

struct RSVPReaderView_Previews: PreviewProvider {
    static var previews: some View {
        RSVPReaderView(text: "This is a sample sentence to demonstrate rapid serial visual presentation reading. It should be long enough to show off the dynamic text layout and animations. It can also contain, for instance, various punctuation types to confirm that the text layout handles them correctly. Well, is it working? How can we be sure?! We will need to test; then check results of tests to confirm splitting does indeed work.")
            .preferredColorScheme(.dark)
    }
}
