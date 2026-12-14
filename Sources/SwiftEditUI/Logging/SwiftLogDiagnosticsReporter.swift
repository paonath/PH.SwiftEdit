import Logging
import SwiftEditCore

/// Adapter from the Core diagnostic port to swift-log. `Logging.Logger` is spelled out to avoid `os.Logger`.
public struct SwiftLogDiagnosticsReporter: DiagnosticsReporting {
    public static let defaultLabel = "ph.swiftedit.app"
    private let logger: Logging.Logger

    /// Create it after `AppLogging.bootstrap()`: a swift-log logger binds its handler when it is created.
    public init(logger: Logging.Logger = Logging.Logger(label: SwiftLogDiagnosticsReporter.defaultLabel)) {
        self.logger = logger
    }

    public func report(_ event: DiagnosticEvent, metadata: [DiagnosticKey: DiagnosticValue]) {
        let level: Logging.Logger.Level = switch event.severity {
        case .debug: .debug
        case .info: .info
        case .warning: .warning
        case .error: .error
        }
        let pairs = metadata.map { ($0.key.rawValue, Logging.Logger.MetadataValue.string($0.value.description)) }
        logger.log(level: level, "\(event.rawValue)", metadata: Dictionary(uniqueKeysWithValues: pairs))
    }
}
