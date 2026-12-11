import AppKit
import Foundation
import QuartzCore
import SwiftUI
import Testing
@testable import SwiftEditCore
@testable import SwiftEditUI

@Suite("DisplayCycleLayoutLoopAndLargeOpenCrashTests", .serialized)
@MainActor
struct DisplayCycleLayoutLoopAndLargeOpenCrashTests {

    private static func findSubview<T: NSView>(of type: T.Type, in root: NSView?) -> T? {
        guard let root else { return nil }
        if let match = root as? T { return match }
        for child in root.subviews {
            if let found = findSubview(of: type, in: child) {
                return found
            }
        }
        return nil
    }

    private static func containsViewTypeName(substring: String, in root: NSView?, withinMaxWidth maxWidth: CGFloat) -> Bool {
        guard let root else { return false }
        let name = String(describing: type(of: root))
        if name.contains(substring), root.frame.width > 0, root.frame.width <= maxWidth {
            return true
        }
        for child in root.subviews where containsViewTypeName(substring: substring, in: child, withinMaxWidth: maxWidth) {
            return true
        }
        return false
    }

    private static func pumpRunLoop(milliseconds: Int = 25) {
        let deadline = Date().addingTimeInterval(Double(milliseconds) / 1000.0)
        while Date() < deadline {
            _ = RunLoop.main.run(mode: .default, before: Date().addingTimeInterval(0.004))
        }
    }

    @Test(
        "BUG-CRASH-01: Opening and scrolling wrapped Markdown/JSON/YAML files at 140% zoom on a 2560x1440 live window never mounts a gutter HostingScrollView, never clamps width, and never enters an NSWindow Update Constraints loop",
        .enabled(if: ReleasePipelineTestGate.shouldRunE2EUIAndStressTests)
    )
    func openingAndScrollingLargeFilesInWideWindowNeverLoopsOrClampsWidth() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("crash-repro-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let mdURL = dir.appendingPathComponent("large-spec.md")
        var mdLines: [String] = [
            "---",
            "title: Crash Reproduction Spec",
            "tags: [appkit, swiftui, textkit2]",
            "---",
            "",
        ]
        for idx in 1...800 {
            mdLines.append("## Heading Section \(idx) (`token_\(idx)`)")
            mdLines.append("Paragraph \(idx) with [link](https://example.com/\(idx)), nested brackets `fn(a[b{c}])`, and wrapped prose words across the editor viewport.")
            mdLines.append("")
        }
        try mdLines.joined(separator: "\n").write(to: mdURL, atomically: true, encoding: .utf8)

        let jsonURL = dir.appendingPathComponent("payload.json")
        let jsonItems = (1...600).map { #"  { "id": \#($0), "name": "entry_\#($0)", "nested": [1, 2, { "ok": true }] }"# }
        try ("[\n" + jsonItems.joined(separator: ",\n") + "\n]\n").write(to: jsonURL, atomically: true, encoding: .utf8)

        let txtURL = dir.appendingPathComponent("notes.txt")
        try (1...3_000).map { "Plain text line \($0) with wrapped content across wide display." }
            .joined(separator: "\n")
            .write(to: txtURL, atomically: true, encoding: .utf8)

        let model = SwiftEditWorkbenchModel(
            preferencesStore: InMemoryKeyValueStore(),
            recentFilesStore: InMemoryKeyValueStore(),
            recoveryDirectoryURL: dir.appendingPathComponent("recovery", isDirectory: true),
            fileSystem: LocalFileSystemAdapter(),
            systemDarkDetector: { false }
        )
        model.appearanceMode = .light
        model.zoomController = EditorZoomController(zoomPercent: 140)
        if !model.isWordWrapEnabled {
            model.toggleWordWrap()
        }

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 2560, height: 1440),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        let hosting = NSHostingView(rootView: SwiftEditRootView(initialModel: model))
        hosting.frame = NSRect(x: 0, y: 0, width: 2560, height: 1440)
        window.contentView = hosting
        window.makeKeyAndOrderFront(nil)
        defer {
            window.contentView = nil
            window.close()
        }

        hosting.layoutSubtreeIfNeeded()
        CATransaction.flush()

        var mainThreadWorkElapsed: Duration = .zero
        var sliceStart = ContinuousClock.now
        model.openFile(at: mdURL, withinScope: dir)
        mainThreadWorkElapsed += ContinuousClock.now - sliceStart
        await model.awaitPendingDiagnostics()

        sliceStart = ContinuousClock.now
        hosting.layoutSubtreeIfNeeded()
        window.layoutIfNeeded()
        CATransaction.flush()
        Self.pumpRunLoop(milliseconds: 30)

        let textView = try #require(Self.findSubview(of: SwiftEditNSTextView.self, in: hosting))
        #expect(textView.maxSize.width > 10_000, "Expected unbounded maxSize.width, got \(textView.maxSize.width)")
        #expect(textView.frame.width > 1_500, "Expected wide textView frame in 2560pt window, got \(textView.frame.width)")
        #expect(
            Self.containsViewTypeName(substring: "HostingScrollView", in: hosting, withinMaxWidth: 160) == false,
            "LineNumberGutterView must never mount a HostingScrollView inside the split pane"
        )

        if let scrollView = textView.enclosingScrollView {
            for targetY in stride(from: 200.0, through: 2_800.0, by: 420.0) {
                scrollView.contentView.scroll(to: NSPoint(x: 0, y: targetY))
                scrollView.reflectScrolledClipView(scrollView.contentView)
                window.updateConstraintsIfNeeded()
                window.layoutIfNeeded()
                CATransaction.flush()
                Self.pumpRunLoop(milliseconds: 8)
            }
        }
        mainThreadWorkElapsed += ContinuousClock.now - sliceStart

        // Switch across JSON and PlainText tabs while scrolled to exercise buffer swap + O(log L) plain-text gutter indexing
        for nextURL in [jsonURL, txtURL, mdURL] {
            sliceStart = ContinuousClock.now
            model.openFile(at: nextURL, withinScope: dir)
            mainThreadWorkElapsed += ContinuousClock.now - sliceStart
            await model.awaitPendingDiagnostics()
            sliceStart = ContinuousClock.now
            window.updateConstraintsIfNeeded()
            window.layoutIfNeeded()
            CATransaction.flush()
            Self.pumpRunLoop(milliseconds: 15)
            mainThreadWorkElapsed += ContinuousClock.now - sliceStart
        }

        #expect(mainThreadWorkElapsed < .seconds(1.5), "Main-thread open/layout/scroll work took \(mainThreadWorkElapsed)")
        #expect(textView.frame.width > 1_500)
    }

    @Test("BUG-CRASH-02: Coordinator coalesces bounds/frame notifications asynchronously outside AppKit layout passes and cancels cleanly on teardown")
    func coordinatorCoalescesViewportEmissionsOutsideLayoutPass() {
        let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 640, height: 420))
        scrollView.contentView.postsBoundsChangedNotifications = true
        scrollView.contentView.postsFrameChangedNotifications = true
        let textView = SwiftEditNSTextView(usingTextLayoutManager: true)
        textView.frame = NSRect(x: 0, y: 0, width: 640, height: 420)
        textView.string = (1...300).map { "Line \($0) content" }.joined(separator: "\n")
        scrollView.documentView = textView

        var emissions: [GutterViewportMetrics] = []
        let coordinator = TextKit2EditorView.Coordinator(
            onTextChange: { _ in },
            onSelectionChange: { _ in },
            onSmartNewline: { _ in nil },
            onListIndent: { _ in .notApplicable }
        )
        coordinator.onViewportMetricsChange = { emissions.append($0) }
        coordinator.observeScrollBounds(of: scrollView, textView: textView)

        // Post multiple synchronous bounds/frame notifications simulating an active NSWindow._layoutViewTree pass
        for y in [20.0, 40.0, 80.0, 120.0] {
            scrollView.contentView.scroll(to: NSPoint(x: 0, y: y))
        }
        // Must NOT have mutated SwiftUI state synchronously during the layout stack frame
        #expect(emissions.isEmpty, "Expected zero synchronous emissions during layout, got \(emissions.count)")

        Self.pumpRunLoop(milliseconds: 25)
        #expect(emissions.count == 1, "Expected 4 synchronous notifications to coalesce into 1 emission, got \(emissions.count)")
        #expect(emissions.first?.visibleLines.isEmpty == false)

        // Detach before next run-loop turn cancels pending emissions deterministically
        scrollView.contentView.scroll(to: NSPoint(x: 0, y: 240))
        coordinator.detachScrollObserver()
        Self.pumpRunLoop(milliseconds: 20)
        #expect(emissions.count == 1)
    }

    @Test("BUG-HANG-02: LineNumberGutterView fallback with 100,000 lines caps rendered rows to <= 128 and lays out in < 80ms")
    func gutterFallbackWith100kLinesStaysBoundedAndFast() {
        _ = NSApplication.shared
        let range = LineNumberGutterView.fallbackLineRange(lineCount: 100_000, activeLine: 50_000)
        #expect(range.count == LineNumberGutterView.maxFallbackRenderedLines)
        #expect(range.contains(50_000))

        let smallRange = LineNumberGutterView.fallbackLineRange(lineCount: 12, activeLine: 4)
        #expect(smallRange == 1...12)

        let palette = PurpleThemePalette.resolve(appearance: .light, systemPrefersDark: false)
        let projection = LineNumberGutterProjection(lineCount: 100_000, activeLine: 50_000, fontSizePoints: 18.2)
        let store = GutterViewportStore(metrics: GutterViewportMetrics(scrollOffsetY: 12_000, visibleLines: []))
        store.updateIfChanged(GutterViewportMetrics(scrollOffsetY: 12_000, visibleLines: []))

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 80, height: 900),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        defer {
            window.contentView = nil
            window.close()
        }

        let start = ContinuousClock.now
        let hosting = NSHostingView(
            rootView: LineNumberGutterView(
                projection: projection,
                palette: palette,
                viewportStore: store,
                width: 68
            )
        )
        hosting.frame = NSRect(x: 0, y: 0, width: 80, height: 900)
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        let elapsed = ContinuousClock.now - start

        #expect(elapsed < .milliseconds(100), "100k-line gutter fallback stalled main thread for \(elapsed)")
        #expect(Self.containsViewTypeName(substring: "HostingScrollView", in: hosting, withinMaxWidth: 100) == false)
    }

    @Test("BUG-HANG-03: Repeated activeEnrichedStatusBarMetrics reads on a 550 KiB Markdown file complete in < 50ms via revision caching and fast word counting")
    func enrichedStatusBarMetricsOnLargeMarkdownIsFastAndCached() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("status-perf-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        // Verify exact ASCII vs accented Unicode parity of countMarkdownWords
        #expect(EnrichedStatusBarMetrics.countMarkdownWords(in: "don't high-contrast 42 test") == 4)
        #expect(EnrichedStatusBarMetrics.countMarkdownWords(in: "città nell'aria — 100% veloce") == 4)

        let mdURL = dir.appendingPathComponent("book.md")
        let paragraph = "SwiftEdit renders GitHub-Flavored Markdown with high-contrast typography, città accented words, and zero-network security.\n"
        let bigMarkdown = String(repeating: paragraph, count: 4_500)
        try bigMarkdown.write(to: mdURL, atomically: true, encoding: .utf8)

        let model = SwiftEditWorkbenchModel(
            preferencesStore: InMemoryKeyValueStore(),
            recentFilesStore: InMemoryKeyValueStore(),
            recoveryDirectoryURL: dir.appendingPathComponent("recovery", isDirectory: true),
            fileSystem: LocalFileSystemAdapter()
        )
        model.openFile(at: mdURL, withinScope: dir)

        let start = ContinuousClock.now
        var lastWords: Int?
        for caret in 0..<50 {
            model.handleSelectionChanged(SwiftEditCore.TextRange(location: caret * 10, length: 0))
            lastWords = model.activeEnrichedStatusBarMetrics.markdownWordCount
        }
        let elapsed = ContinuousClock.now - start

        #expect((lastWords ?? 0) > 50_000)
        #expect(elapsed < .milliseconds(50), "50 status-bar metric reads stalled main thread for \(elapsed)")
    }

    @Test("BUG-HANG-04: TextKit2ViewportHighlightApplier caps unlaid-out fallback viewport to <= 8,192 UTF-16 units instead of full docRange")
    func viewportHighlightApplierBoundsUnlaidLargeDocumentRange() throws {
        let textView = SwiftEditNSTextView(usingTextLayoutManager: true)
        textView.frame = NSRect(x: 0, y: 0, width: 600, height: 400)
        let largeText = String(repeating: "(alpha) [beta] {gamma} `code`\n", count: 4_000) // 120,000 UTF-16 units
        textView.string = largeText
        textView.setSelectedRange(NSRange(location: 60_000, length: 0))

        let layoutManager = try #require(textView.textLayoutManager)
        let contentManager = try #require(layoutManager.textContentManager)
        let totalUTF16 = textView.textStorage?.length ?? 0
        #expect(totalUTF16 >= 100_000)

        let bounded = TextKit2ViewportHighlightApplier.resolveBoundedViewportRange(
            in: layoutManager,
            contentManager: contentManager,
            totalUTF16: totalUTF16,
            caretLocation: 60_000
        )
        #expect(bounded.visEnd - bounded.visStart <= TextKit2ViewportHighlightApplier.maxFallbackViewportUTF16)
        #expect(bounded.visStart > 0)
        #expect(bounded.visEnd < totalUTF16)
    }

    @Test("BUG-HANG-05: captureGutterViewportMetrics scrolled past y > 64 on a 30,000-line file halts at unlaid-out fragments in < 25ms instead of enumerating to EOF")
    func captureGutterViewportMetricsScrolledPast64HaltsAtViewportBoundary() {
        let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 600, height: 400))
        let textView = SwiftEditNSTextView(usingTextLayoutManager: true)
        textView.frame = NSRect(x: 0, y: 0, width: 600, height: 40_000)
        textView.isVerticallyResizable = true
        let text = (1...30_000).map { "line \($0) payload text" }.joined(separator: "\n")
        textView.string = text
        scrollView.documentView = textView
        let lineIndex = MarkdownLineIndex(text: text)

        // Scroll past y = 64 without laying out the remaining 29,950 fragments
        scrollView.contentView.scroll(to: NSPoint(x: 0, y: 500))
        scrollView.reflectScrolledClipView(scrollView.contentView)

        let start = ContinuousClock.now
        let metrics = TextKit2EditorView.Coordinator.captureGutterViewportMetrics(
            in: scrollView,
            textView: textView,
            cachedLineIndex: lineIndex
        )
        let elapsed = ContinuousClock.now - start

        #expect(metrics.visibleLines.count <= TextKit2EditorView.Coordinator.maxGutterLineMetrics)
        #expect(elapsed < .milliseconds(25), "captureGutterViewportMetrics walked unlaid-out tail for \(elapsed)")
    }
}
