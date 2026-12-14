import Foundation
import SwiftEditPluginProtocol

/// A PH.SwiftEdit plugin. A library exports exactly one conforming type.
public protocol SwiftEditPlugin {
    init()

    /// Runs one `action.invoke` request. Calls are serialised.
    ///
    /// - Returns: The `result` of the response.
    /// - Throws: A `PluginErrorPayload` is forwarded as is; any other error becomes `pluginError` without its description.
    func handle(action: String, params: PluginValue, context: PluginContext) throws -> PluginValue
}

/// Severity of a plugin log message.
public enum PluginLogLevel: String, Sendable, Comparable {
    case debug
    case info
    case warning
    case error

    private var rank: Int {
        switch self {
        case .debug: 0
        case .info: 1
        case .warning: 2
        case .error: 3
        }
    }

    public static func < (lhs: PluginLogLevel, rhs: PluginLogLevel) -> Bool {
        lhs.rank < rhs.rank
    }
}
