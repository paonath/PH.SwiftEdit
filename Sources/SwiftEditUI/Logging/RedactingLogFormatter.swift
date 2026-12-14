import CocoaLumberjack
import CocoaLumberjackSwiftLogBackend
import Foundation

/// Fail-closed file formatter (`SEC-006`): only messages from `ph.swiftedit.` swift-log loggers are written,
/// and the home directory is replaced with `~` as defence in depth behind the closed `DiagnosticValue` types.
final class RedactingLogFormatter: NSObject, DDLogFormatter, Sendable {
    static let labelPrefix = "ph.swiftedit."

    private let home: String

    init(home: String = NSHomeDirectory()) {
        self.home = home
    }

    /// - Returns: `timestamp LEVEL [label] message key=value…` with keys sorted, or `nil` to drop the message.
    func format(message logMessage: DDLogMessage) -> String? {
        guard let info = logMessage.swiftLogInfo, info.logger.label.hasPrefix(Self.labelPrefix) else { return nil }
        let time = logMessage.timestamp.formatted(
            Date.ISO8601FormatStyle(includingFractionalSeconds: true, timeZone: .current))
        let pairs = info.mergedMetadata.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }
        let head = [time, info.event.level.rawValue.uppercased(), "[\(info.logger.label)]", logMessage.message]
        let line = (head + pairs).joined(separator: " ")
        return Self.redactingHome(line, home: home)
    }

    static func redactingHome(_ line: String, home: String) -> String {
        home.isEmpty ? line : line.replacingOccurrences(of: home, with: "~")
    }
}
