import CocoaLumberjack
import CocoaLumberjackSwiftLogBackend
import Foundation
import Logging
@testable import SwiftEditUI

/// Collects formatted lines from a private `DDLog`, so no test touches the global logging system.
final class CapturingDDLogger: DDAbstractLogger, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String] = []
    private let formatter: RedactingLogFormatter

    init(home: String) {
        formatter = RedactingLogFormatter(home: home)
        super.init()
    }

    override func log(message logMessage: DDLogMessage) {
        guard let line = formatter.format(message: logMessage) else { return }
        lock.withLock { storage.append(line) }
    }

    var lines: [String] { lock.withLock { storage } }
}

func makePrivateLogger(label: String, log: DDLog, level: Logging.Logger.Level) -> Logging.Logger {
    let factory: LogHandlerFactory = DDLogHandler.handlerFactory(for: log, defaultLogLevel: level)
    return Logging.Logger(label: label, factory: { factory($0, nil) })
}
