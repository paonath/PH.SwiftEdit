import Foundation

/// Severity of a diagnostic event.
public enum DiagnosticSeverity: Sendable, Equatable {
    case debug, info, warning, error
}

/// Closed set of reportable events. The raw value is the only text written to the log (`SEC-006`).
public enum DiagnosticEvent: String, Sendable, CaseIterable {
    case appLaunched = "app.launched"
    case documentOpened = "document.opened"
    case documentOpenFailed = "document.open.failed"
    case documentSaved = "document.saved"
    case documentSaveFailed = "document.save.failed"
    case recoveryRestoreCompleted = "recovery.restore.completed"
    case recoveryManifestUnreadable = "recovery.manifest.unreadable"
    case logTailStarted = "logtail.started"
    case logTailStopped = "logtail.stopped"
    case updateCheckCompleted = "update.check.completed"
    case logFilesRevealFailed = "logfiles.reveal.failed"
    case pluginStarted = "plugin.started"
    case pluginStopped = "plugin.stopped"
    case pluginCrashed = "plugin.crashed"
    case pluginRestarted = "plugin.restarted"
    case pluginAutoDisabled = "plugin.autodisabled"
    case pluginTimeout = "plugin.timeout"
    case pluginProtocolError = "plugin.protocol.error"
    case pluginLogDropped = "plugin.log.dropped"

    public var severity: DiagnosticSeverity {
        switch self {
        case .logTailStarted, .logTailStopped:
            return .debug
        case .recoveryManifestUnreadable, .logFilesRevealFailed, .pluginTimeout, .pluginProtocolError, .pluginLogDropped:
            return .warning
        case .documentOpenFailed, .documentSaveFailed, .pluginCrashed, .pluginAutoDisabled:
            return .error
        case .appLaunched, .documentOpened, .documentSaved, .recoveryRestoreCompleted, .updateCheckCompleted,
             .pluginStarted, .pluginStopped, .pluginRestarted:
            return .info
        }
    }
}

/// Closed set of metadata keys.
public enum DiagnosticKey: String, Sendable {
    case count, kind, outcome, error, version, plugin
}

/// A plugin identifier: `[a-z0-9.-]{3,64}`, not starting with a dot, so it cannot carry a path.
public struct DiagnosticPluginID: Sendable, Equatable, CustomStringConvertible {
    public let description: String

    public init?(_ text: String) {
        guard text.wholeMatch(of: /[a-z0-9\-][a-z0-9.\-]{2,63}/) != nil else { return nil }
        description = text
    }
}

/// Coarse document category: the only file-derived information that may be logged (`SEC-006`).
public enum DiagnosticDocumentKind: String, Sendable {
    case markdown, yaml, json, html, log, plainText, dotfile, other

    /// Hidden files are always `.dotfile`; an unrecognised extension is `.other`, so no part of the name survives.
    public init(url: URL) {
        let name = url.lastPathComponent
        guard !name.hasPrefix(".") else {
            self = .dotfile
            return
        }
        switch DocumentLanguage.resolve(filename: name) {
        case .markdown: self = .markdown
        case .yaml: self = .yaml
        case .json: self = .json
        case .html: self = .html
        case .log: self = .log
        case .plainText: self = ["", "txt"].contains(url.pathExtension.lowercased()) ? .plainText : .other
        }
    }
}

/// Result of a manual update check.
public enum DiagnosticUpdateOutcome: String, Sendable {
    case upToDate, noReleases, available, failed
}

/// An error reduced to its domain and code: descriptions and `userInfo` may contain paths and are discarded.
public struct DiagnosticErrorCode: Sendable, Equatable, CustomStringConvertible {
    public let domain: String
    public let code: Int

    public init(_ error: any Error) {
        let bridged = error as NSError
        let isSafe = bridged.domain.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "._-".contains($0)) }
        domain = isSafe ? bridged.domain : "unknown"
        code = bridged.code
    }

    public var description: String { "\(domain)#\(code)" }
}

/// An application version; rejects anything longer than 32 characters or outside `[0-9A-Za-z.+-]`.
public struct DiagnosticVersion: Sendable, Equatable, CustomStringConvertible {
    public let description: String

    public init?(_ text: String) {
        let isVersion = (1...32).contains(text.count)
            && text.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || ".+-".contains($0)) }
        guard isVersion else { return nil }
        description = text
    }
}

/// A metadata value that cannot carry a path, a file name or document text.
public enum DiagnosticValue: Sendable, Equatable, CustomStringConvertible {
    case count(Int)
    case kind(DiagnosticDocumentKind)
    case outcome(DiagnosticUpdateOutcome)
    case error(DiagnosticErrorCode)
    case version(DiagnosticVersion)
    case plugin(DiagnosticPluginID)

    public var description: String {
        switch self {
        case .count(let count): return String(count)
        case .kind(let kind): return kind.rawValue
        case .outcome(let outcome): return outcome.rawValue
        case .error(let code): return code.description
        case .version(let version): return version.description
        case .plugin(let plugin): return plugin.description
        }
    }
}

/// Diagnostic port of `SwiftEditCore` (`AR-002`); the backend lives in `SwiftEditUI`.
public protocol DiagnosticsReporting: Sendable {
    func report(_ event: DiagnosticEvent, metadata: [DiagnosticKey: DiagnosticValue])
}

/// Default reporter for tests and callers that do not log.
public struct NoopDiagnosticsReporter: DiagnosticsReporting {
    public init() {}
    public func report(_ event: DiagnosticEvent, metadata: [DiagnosticKey: DiagnosticValue]) {}
}

public extension DiagnosticsReporting {
    func report(_ event: DiagnosticEvent) {
        report(event, metadata: [:])
    }

    /// Reports an event about a document: only its closed kind and, on failure, the error domain and code (`SEC-006`).
    func report(_ event: DiagnosticEvent, document url: URL, error: (any Error)? = nil) {
        var metadata: [DiagnosticKey: DiagnosticValue] = [.kind: .kind(DiagnosticDocumentKind(url: url))]
        if let error {
            metadata[.error] = .error(DiagnosticErrorCode(error))
        }
        report(event, metadata: metadata)
    }
}
