import CocoaLumberjack
import Foundation
import Logging
import Testing
@testable import SwiftEditCore
@testable import SwiftEditUI

@Suite("AppLoggingTests")
struct AppLoggingTests {

    private let root: URL

    init() throws {
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("SwiftEditLogging-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    private func permissions(_ url: URL) throws -> Int? {
        try FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int
    }

    private func written(in directory: URL, level: Logging.Logger.Level, event: DiagnosticEvent) throws -> String {
        let log = DDLog()
        let file = try #require(AppLogging.makeFileLogger(directory: directory))
        log.add(file, with: .all)
        let logger = AppLogging.makeLogger(label: "ph.swiftedit.test", log: log, level: level)
        SwiftLogDiagnosticsReporter(logger: logger).report(event, metadata: [:])
        log.flushLog()
        return try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .map { try String(contentsOf: $0, encoding: .utf8) }
            .joined()
    }

    @Test("P1: a reported event is persisted in a 0700 directory")
    func p1LinePersisted() throws {
        let directory = root.appendingPathComponent("logs", isDirectory: true)

        let text = try written(in: directory, level: .info, event: .documentSaved)

        #expect(text.contains("INFO [ph.swiftedit.test] document.saved"))
        #expect(try permissions(directory) == 0o700)
    }

    @Test("N1: a debug event is not written at info level")
    func n1DebugFiltered() throws {
        let text = try written(in: root.appendingPathComponent("logs"), level: .info, event: .logTailStarted)

        #expect(!text.contains("logtail.started"))
    }

    @Test("P1: the file logger applies the rotation and quota limits")
    func p1RotationLimits() throws {
        let file = try #require(AppLogging.makeFileLogger(directory: root.appendingPathComponent("logs")))

        #expect(file.rollingFrequency == 24 * 60 * 60)
        #expect(file.maximumFileSize == 5 * 1024 * 1024)
        #expect(file.logFileManager.maximumNumberOfLogFiles == 7)
        #expect(file.logFileManager.logFilesDiskQuota == 30 * 1024 * 1024)
    }

    @Test("P1: an existing directory is accepted and tightened to 0700")
    func p1ExistingDirectoryTightened() throws {
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: root.path)

        let accepted = AppLogging.prepareDirectory(at: root)

        #expect(accepted)
        #expect(try permissions(root) == 0o700)
    }

    @Test("N1 [Security]: a symlinked log directory is refused and its target left untouched")
    func n1SymlinkRefused() throws {
        let target = root.appendingPathComponent("target", isDirectory: true)
        let link = root.appendingPathComponent("link", isDirectory: true)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(atPath: link.path, withDestinationPath: target.path)

        let logger = AppLogging.makeFileLogger(directory: link)

        #expect(logger == nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: target.path).isEmpty)
    }

    @Test("N1: a directory that cannot be created disables file logging")
    func n1UncreatableDirectory() throws {
        let blocker = root.appendingPathComponent("blocker")
        try Data().write(to: blocker)

        let logger = AppLogging.makeFileLogger(directory: blocker.appendingPathComponent("logs"))

        #expect(logger == nil)
    }

    @Test("P1: the default directory is the app folder under the user Library")
    func p1DefaultDirectory() {
        #expect(AppLogging.defaultLogDirectory().path.hasSuffix("/Library/Logs/PH.SwiftEdit"))
    }
}
