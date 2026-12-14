import CocoaLumberjack
import CocoaLumberjackSwiftLogBackend
import Foundation
import Logging
import SwiftEditCore

/// File-only diagnostics backend: swift-log in front of CocoaLumberjack.
///
/// There is deliberately no unified-logging sink, because `DDOSLogger` publishes every value (`SEC-006`).
public enum AppLogging {
    static let rollingInterval: TimeInterval = 24 * 60 * 60
    static let maximumFileSize: UInt64 = 5 * 1024 * 1024
    static let maximumFileCount: UInt = 7
    static let diskQuota: UInt64 = 30 * 1024 * 1024

    #if DEBUG
    static let minimumLevel = Logging.Logger.Level.debug
    #else
    static let minimumLevel = Logging.Logger.Level.info
    #endif

    /// `~/Library/Logs/PH.SwiftEdit` on macOS, `Library/Caches/Logs` elsewhere.
    public static func defaultLogDirectory() -> URL {
        let library = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        #if os(macOS)
        return library.appendingPathComponent("Logs/PH.SwiftEdit", isDirectory: true)
        #else
        return library.appendingPathComponent("Caches/Logs", isDirectory: true)
        #endif
    }

    /// Configures swift-log once per process (`LoggingSystem.bootstrap` cannot be repeated) and reports `app.launched`.
    /// Call it before creating any logger; tests must not call it.
    public static func bootstrap() { _ = once }

    private static let once: Void = configure()

    private static func configure() {
        if let file = makeFileLogger(directory: defaultLogDirectory()) {
            DDLog.add(file, with: .all)
        }
        let factory: LogHandlerFactory = DDLogHandler.handlerFactory(defaultLogLevel: minimumLevel)
        LoggingSystem.bootstrap(factory, metadataProvider: nil)

        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
        let metadata = version.flatMap(DiagnosticVersion.init).map { [DiagnosticKey.version: DiagnosticValue.version($0)] }
        SwiftLogDiagnosticsReporter().report(.appLaunched, metadata: metadata ?? [:])
    }

    /// Creates the directory with mode `0700`, refusing a symbolic link so writes cannot be redirected (`SEC-003`).
    static func prepareDirectory(at directory: URL) -> Bool {
        let manager = FileManager.default
        let path = directory.path
        func itemType() -> FileAttributeType? {
            (try? manager.attributesOfItem(atPath: path))?[.type] as? FileAttributeType
        }
        guard itemType() != .typeSymbolicLink else { return false }
        do {
            try manager.createDirectory(at: directory, withIntermediateDirectories: true)
            try manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: path)
        } catch {
            return false
        }
        return itemType() == .typeDirectory
    }

    /// - Returns: A rotating file logger with the redacting formatter, or `nil` when the directory is unusable.
    static func makeFileLogger(directory: URL) -> DDFileLogger? {
        guard prepareDirectory(at: directory) else { return nil }
        let manager = DDLogFileManagerDefault(logsDirectory: directory.path)
        manager.maximumNumberOfLogFiles = maximumFileCount
        manager.logFilesDiskQuota = diskQuota

        let file = DDFileLogger(logFileManager: manager)
        file.rollingFrequency = rollingInterval
        file.maximumFileSize = maximumFileSize
        file.logFormatter = RedactingLogFormatter()
        return file
    }

    /// Logger bound to a private `DDLog`, independent of the process-wide bootstrap.
    static func makeLogger(label: String, log: DDLog, level: Logging.Logger.Level) -> Logging.Logger {
        let factory: LogHandlerFactory = DDLogHandler.handlerFactory(for: log, defaultLogLevel: level)
        return Logging.Logger(label: label, factory: { factory($0, nil) })
    }
}
