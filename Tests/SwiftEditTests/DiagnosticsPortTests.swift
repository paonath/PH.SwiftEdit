import Foundation
import Testing
@testable import SwiftEditCore

@Suite("DiagnosticsPortTests")
struct DiagnosticsPortTests {

    @Test("P1: events carry a severity matching their outcome", arguments: [
        (DiagnosticEvent.documentSaved, DiagnosticSeverity.info),
        (.logTailStarted, .debug),
        (.logTailStopped, .debug),
        (.recoveryManifestUnreadable, .warning),
        (.logFilesRevealFailed, .warning),
        (.documentSaveFailed, .error),
        (.documentOpenFailed, .error),
    ])
    func p1Severity(event: DiagnosticEvent, severity: DiagnosticSeverity) {
        #expect(event.severity == severity)
    }

    @Test("P1: a known extension maps to its closed kind", arguments: [
        ("notes.md", DiagnosticDocumentKind.markdown),
        ("a.yaml", .yaml),
        ("server.log", .log),
        ("readme.txt", .plainText),
        ("Makefile", .plainText),
    ])
    func p1KnownKind(name: String, kind: DiagnosticDocumentKind) {
        #expect(DiagnosticDocumentKind(url: URL(fileURLWithPath: "/tmp/\(name)")) == kind)
    }

    @Test("N1 [Security]: dotfiles and unknown extensions never expose the name", arguments: [
        (".env", DiagnosticDocumentKind.dotfile),
        (".secret.md", .dotfile),
        ("report.AcmeCorp", .other),
    ])
    func n1SensitiveNamesReduced(name: String, kind: DiagnosticDocumentKind) {
        #expect(DiagnosticDocumentKind(url: URL(fileURLWithPath: "/tmp/\(name)")) == kind)
    }

    @Test("N1 [Security]: an error keeps only its domain and code")
    func n1ErrorReducedToDomainAndCode() {
        let error = NSError(domain: "NSCocoaErrorDomain", code: 513, userInfo: [NSFilePathErrorKey: "/Users/x/secret.md"])

        let value = DiagnosticValue.error(DiagnosticErrorCode(error))

        #expect(value.description == "NSCocoaErrorDomain#513")
    }

    @Test("N1 [Security]: a domain that could hold a path is replaced")
    func n1UnsafeDomainReplaced() {
        let code = DiagnosticErrorCode(NSError(domain: "/Users/x/secret.md", code: 1))

        #expect(code.description == "unknown#1")
    }

    @Test("P1: values render as closed text", arguments: [
        (DiagnosticValue.count(3), "3"),
        (.kind(.markdown), "markdown"),
        (.outcome(.available), "available"),
    ])
    func p1ValueText(value: DiagnosticValue, text: String) {
        #expect(value.description == text)
    }

    @Test("P1: a plain version string is accepted")
    func p1Version() {
        #expect(DiagnosticVersion("0.1.10-beta2+abc")?.description == "0.1.10-beta2+abc")
    }

    @Test("N1 [Security]: a version that is not a version is rejected", arguments: [
        "", "/Users/x/a.md", "1.0 secret", String(repeating: "1", count: 33),
    ])
    func n1VersionRejected(text: String) {
        #expect(DiagnosticVersion(text) == nil)
    }
}
