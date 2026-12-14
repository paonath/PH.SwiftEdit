import AppKit
import Darwin
import Foundation
import SwiftUI
import Testing
@testable import SwiftEditCore
@testable import SwiftEditUI

/// A per-test directory holding the real files of this suite.
private struct HeavyWorkspace {
    let root: URL

    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("SwiftEditHeavy-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    func write(_ text: String, named name: String) throws -> URL {
        let url = root.appendingPathComponent(name)
        try text.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    /// A sparse file that reports `byteSize` bytes to the file system.
    func makeFile(named name: String, byteSize: UInt64) throws -> URL {
        let url = root.appendingPathComponent(name)
        try Data().write(to: url)
        let handle = try FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        try handle.truncate(atOffset: byteSize)
        return url
    }

    @MainActor
    func makeModel() -> SwiftEditWorkbenchModel {
        SwiftEditWorkbenchModel(
            preferencesStore: InMemoryKeyValueStore(),
            recentFilesStore: InMemoryKeyValueStore(),
            recoveryDirectoryURL: root.appendingPathComponent("recovery", isDirectory: true),
            fileSystem: LocalFileSystemAdapter()
        )
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }
}

/// Heavy documents and wall-clock budgets (`TEST-001`, `TEST-003`). Local and debug runs only: CI sets
/// `SWIFTEDIT_RELEASE_PIPELINE=1` and skips the whole suite. Run it with `swift test --no-parallel`.
@Suite("HeavyDocumentAndTimingTests", .serialized, .enabled(if: ReleasePipelineTestGate.shouldRunE2EUIAndStressTests))
@MainActor
struct HeavyDocumentAndTimingTests {
    private nonisolated static let line = "2026-12-14 INFO plain text line\n"

    private nonisolated static func text(mebibytes: Int) -> String {
        String(repeating: line, count: mebibytes * 1024 * 1024 / line.utf8.count + 1)
    }

    private nonisolated static func numberedLines(_ count: Int, _ render: (Int) -> String) -> String {
        (0..<count).map(render).joined(separator: "\n")
    }

    private static func elapsed(_ work: () throws -> Void) rethrows -> Duration {
        let clock = ContinuousClock()
        let start = clock.now
        try work()
        return clock.now - start
    }

    private static func threadCPUMilliseconds(_ work: () -> Void) -> Double {
        let start = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
        work()
        return Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - start) / 1_000_000.0
    }

    @Test(
        "P4: real 3 MiB, 12 MiB and 100,000-line files open in their load mode within budget",
        arguments: [
            (text(mebibytes: 3), false),
            (text(mebibytes: 12), true),
            (numberedLines(100_000) { "line \($0)" }, false),
        ]
    )
    func p4HeavyFilesOpenInTheirLoadMode(content: String, isDegraded: Bool) async throws {
        let workspace = try HeavyWorkspace()
        defer { workspace.remove() }
        let url = try workspace.write(content, named: "heavy.txt")
        let model = workspace.makeModel()

        let clock = ContinuousClock()
        let start = clock.now
        await model.openFileAsync(at: url, withinScope: workspace.root)
        let openTime = clock.now - start

        #expect(model.activeDocumentSession?.isDegradedPlainText == isDegraded)
        #expect(model.activeDocumentSession?.text.utf8.count == content.utf8.count)
        #expect(openTime < .seconds(5), "open took \(openTime)")
        workspace.remove()
        #expect(!FileManager.default.fileExists(atPath: workspace.root.path))
    }

    @Test("N5: a real file of 64 MiB + 1 byte is rejected and creates no tab")
    func n5OversizedFileIsRejected() async throws {
        let workspace = try HeavyWorkspace()
        defer { workspace.remove() }
        let byteSize = DocumentLoader.maxAllowedFileBytes + 1
        let url = try workspace.makeFile(named: "huge.txt", byteSize: byteSize)
        let model = workspace.makeModel()
        let tabsBefore = model.sessionsByID.count

        await model.openFileAsync(at: url, withinScope: workspace.root)

        #expect(throws: DomainError.fileTooLarge(byteCount: byteSize)) {
            _ = try DocumentLoader(fileSystem: LocalFileSystemAdapter()).load(from: url, withinScope: workspace.root)
        }
        #expect(model.sessionsByID.count == tabsBefore)
        #expect(model.statusBannerMessage?.hasPrefix("Open failed") == true)
    }

    @Test("P8 timing: caret resolution on 10,000 lines < 16 ms and typing on 20,000 lines < 50 ms")
    func p8CaretAndTypingBudgets() throws {
        let workspace = try HeavyWorkspace()
        defer { workspace.remove() }
        let lines10k = Self.numberedLines(10_000) { "line \($0) (val + \($0))" }
        let lines20k = Self.numberedLines(20_000) { "Line \($0) plain markdown text" } + "\n"
        let topology = try #require(SearchDiffAndBracketEngine.scanTopology(in: DocumentSession(text: lines10k).snapshot).completedValue)
        let model = workspace.makeModel()
        model.newUntitledTab()

        let caretMs = Self.threadCPUMilliseconds { _ = SearchDiffAndBracketEngine.resolveActivePair(in: topology, caretLocation: 10) }
        let typeMs = Self.threadCPUMilliseconds { model.handleEditorTextChanged(lines20k) }
        let gutter = LineNumberGutterProjection.evaluate(text: lines10k, caretLocation: 100, fontSizePoints: 13)

        #expect(caretMs < 16.0)
        #expect(typeMs < 50.0)
        #expect(gutter.lineCount == 10_000)
    }

    @Test("P9 timing: 5,000 replacements and a 4,000-line Myers diff stay under 500 ms each")
    func p9BatchEditAndDiffBudgets() throws {
        let initialText = Self.numberedLines(5_000) { "row \($0) 🚀 alpha token" }
        var session = DocumentSession(text: initialText)
        let snapshot = session.snapshot
        let lhs = Self.numberedLines(4_000) { "line-\($0) common payload" }
        let rhs = Self.numberedLines(4_000) { $0 % 20 == 10 ? "line-\($0) MODIFIED payload" : "line-\($0) common payload" }

        var edits: [TextEdit] = []
        let searchTime = Self.elapsed {
            edits = DocumentSearchEngine.replaceAll(query: "alpha", with: "OMEGA", in: snapshot).completedValue ?? []
        }
        let applyTime = try Self.elapsed { _ = try session.applyTextEdits(edits, expectedRevision: snapshot.revision) }
        let diffTime = Self.elapsed {
            _ = SearchDiffAndBracketEngine.computeMyersDiff(lhs: DocumentSession(text: lhs).snapshot, rhs: DocumentSession(text: rhs).snapshot)
        }

        #expect(edits.count == 5_000)
        #expect(searchTime < .milliseconds(500))
        #expect(applyTime < .milliseconds(500))
        #expect(diffTime < .milliseconds(500))
    }

    @Test("P10 timing: 2,000-item preview and adversarial inline lines stay under 500 ms")
    func p10MarkdownEngineBudgets() {
        let ordered = (1...2_000).map { "\($0). Item \($0)" }.joined(separator: "\n")
        let hostileLine = String(repeating: "[", count: 1_500) + String(repeating: "**", count: 500) + " end"
        let hostile = DocumentSession(text: hostileLine + "\n" + hostileLine).snapshot

        let previewTime = Self.elapsed {
            _ = MarkdownPreviewProjector.project(snapshot: DocumentSession(text: ordered).snapshot, showPreview: true)
        }
        let hostileTime = Self.elapsed {
            _ = MarkdownSyntaxHighlighter.spans(snapshot: hostile, visibleRange: TextRange(location: 0, length: hostile.text.utf16.count))
            _ = MarkdownLintAndFormatEngine.lint(snapshot: hostile, profile: .allConstructs)
        }

        #expect(previewTime < .milliseconds(500))
        #expect(hostileTime < .milliseconds(500))
    }

    @Test("BUG-HANG-02 timing: the 100,000-line gutter fallback mounts and lays out in < 100 ms")
    func gutterFallbackLayoutBudget() {
        _ = NSApplication.shared
        let palette = PurpleThemePalette.resolve(appearance: .light, systemPrefersDark: false)
        let projection = LineNumberGutterProjection(lineCount: 100_000, activeLine: 50_000, fontSizePoints: 18.2)
        let store = GutterViewportStore(metrics: GutterViewportMetrics(scrollOffsetY: 12_000, visibleLines: []))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 80, height: 900), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer {
            window.contentView = nil
            window.close()
        }

        var hosting: NSView?
        let layoutTime = Self.elapsed {
            let view = NSHostingView(rootView: LineNumberGutterView(projection: projection, palette: palette, viewportStore: store, width: 68))
            view.frame = NSRect(x: 0, y: 0, width: 80, height: 900)
            window.contentView = view
            view.layoutSubtreeIfNeeded()
            window.displayIfNeeded()
            hosting = view
        }

        #expect(layoutTime < .milliseconds(100), "100k-line gutter fallback stalled main thread for \(layoutTime)")
        #expect(!Self.hasNarrowHostingScrollView(in: hosting))
    }

    @Test("BUG-HANG-03 timing: 50 status-bar metric reads on a 550 KiB Markdown file finish in < 50 ms")
    func statusBarMetricsBudget() throws {
        let workspace = try HeavyWorkspace()
        defer { workspace.remove() }
        let paragraph = "SwiftEdit renders GitHub-Flavored Markdown with high-contrast typography, città accented words, and zero-network security.\n"
        let url = try workspace.write(String(repeating: paragraph, count: 4_500), named: "book.md")
        let model = workspace.makeModel()
        model.openFile(at: url, withinScope: workspace.root)

        var words = 0
        let readTime = Self.elapsed { words = Self.readStatusBarMetrics(of: model, times: 50) }

        #expect(words > 50_000)
        #expect(readTime < .milliseconds(50), "50 status-bar metric reads stalled main thread for \(readTime)")
    }

    @Test("BUG-HANG-05 timing: gutter metrics on a scrolled 30,000-line file are captured in < 25 ms")
    func gutterViewportCaptureBudget() {
        let scrollView = NSScrollView(frame: NSRect(x: 0, y: 0, width: 600, height: 400))
        let textView = SwiftEditNSTextView(usingTextLayoutManager: true)
        textView.frame = NSRect(x: 0, y: 0, width: 600, height: 40_000)
        textView.isVerticallyResizable = true
        let text = Self.numberedLines(30_000) { "line \($0) payload text" }
        textView.string = text
        scrollView.documentView = textView
        let lineIndex = MarkdownLineIndex(text: text)
        scrollView.contentView.scroll(to: NSPoint(x: 0, y: 500))
        scrollView.reflectScrolledClipView(scrollView.contentView)

        var visibleLines = 0
        let captureTime = Self.elapsed {
            visibleLines = TextKit2EditorView.Coordinator.captureGutterViewportMetrics(
                in: scrollView, textView: textView, cachedLineIndex: lineIndex
            ).visibleLines.count
        }

        #expect(visibleLines <= TextKit2EditorView.Coordinator.maxGutterLineMetrics)
        #expect(captureTime < .milliseconds(25), "captureGutterViewportMetrics walked unlaid-out tail for \(captureTime)")
    }

    private static func readStatusBarMetrics(of model: SwiftEditWorkbenchModel, times: Int) -> Int {
        var words = 0
        for caret in 0..<times {
            model.handleSelectionChanged(SwiftEditCore.TextRange(location: caret * 10, length: 0))
            words = model.activeEnrichedStatusBarMetrics.markdownWordCount ?? 0
        }
        return words
    }

    private static func hasNarrowHostingScrollView(in root: NSView?) -> Bool {
        guard let root else { return false }
        let isNarrowScrollHost = String(describing: type(of: root)).contains("HostingScrollView")
            && root.frame.width > 0 && root.frame.width <= 100
        return isNarrowScrollHost || root.subviews.contains { hasNarrowHostingScrollView(in: $0) }
    }
}
