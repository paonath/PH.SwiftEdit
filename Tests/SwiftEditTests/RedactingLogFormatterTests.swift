import CocoaLumberjack
import Foundation
import Testing
@testable import SwiftEditCore
@testable import SwiftEditUI

@Suite("RedactingLogFormatterTests")
struct RedactingLogFormatterTests {

    @Test("P1: a reported event becomes one line with level, label, event and sorted metadata")
    func p1StructuredLine() {
        let log = DDLog()
        let capture = CapturingDDLogger(home: "/Users/x")
        log.add(capture, with: .all)
        let reporter = SwiftLogDiagnosticsReporter(
            logger: makePrivateLogger(label: "ph.swiftedit.app", log: log, level: .debug))

        reporter.report(.documentSaveFailed, metadata: [.kind: .kind(.markdown), .error: .error(DiagnosticErrorCode(NSError(domain: "D", code: 7)))])
        log.flushLog()

        #expect(capture.lines.count == 1)
        #expect(capture.lines.first?.hasSuffix(" ERROR [ph.swiftedit.app] document.save.failed error=D#7 kind=markdown") == true)
        #expect(capture.lines.first?.contains(#/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}/#) == true)
    }

    @Test("N1 [Security]: messages from a foreign logger or plain CocoaLumberjack are dropped")
    func n1ForeignMessageDropped() {
        let log = DDLog()
        let capture = CapturingDDLogger(home: "/Users/x")
        log.add(capture, with: .all)

        makePrivateLogger(label: "third.party", log: log, level: .debug).error("/Users/x/secret.md")
        log.log(asynchronous: false, message: DDLogMessage(
            format: "plain /Users/x/secret.md", formatted: "plain /Users/x/secret.md", level: .all, flag: .error,
            context: 0, file: "f", function: nil, line: 1, tag: nil, options: [], timestamp: nil))
        log.flushLog()

        #expect(capture.lines.isEmpty)
    }

    @Test("N1 [Security]: the home directory is replaced with a tilde")
    func n1HomeScrubbed() {
        let log = DDLog()
        let capture = CapturingDDLogger(home: "/Users/x")
        log.add(capture, with: .all)

        makePrivateLogger(label: "ph.swiftedit.test", log: log, level: .debug).info("at /Users/x/Documents")
        log.flushLog()

        #expect(capture.lines.first?.hasSuffix("at ~/Documents") == true)
    }
}
