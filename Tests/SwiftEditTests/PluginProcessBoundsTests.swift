import Foundation
import Testing
@testable import SwiftEditUI

/// Threat model (denial of service): a helper cannot grow the app memory through its pipes.
/// Runs shell scripts in place of the helper; never gated, because `[Security]` tests also run in the release pipeline.
@Suite("PluginProcessBoundsTests", .serialized)
struct PluginProcessBoundsTests {
    private static let outputByteCount = 16 * 1024 * 1024

    private static func launch(_ script: String, in root: URL) throws -> any PluginProcess {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let helper = root.appendingPathComponent("helper.sh")
        try Data("#!/bin/sh\n\(script)\n".utf8).write(to: helper)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: helper.path)
        let spec = PluginLaunchSpec(helperURL: helper, libraryURL: root, manifestJSON: "{}")
        return try SystemPluginProcessLauncher().launch(spec)
    }

    private static func temporaryRoot() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("swiftedit-bounds-\(UUID().uuidString)")
    }

    @Test("N1 [Security]: helper output is read only when it is consumed")
    func n1OutputReadOnDemand() async throws {
        let root = Self.temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let marker = root.appendingPathComponent("written")
        let helper = try Self.launch("/bin/dd if=/dev/zero bs=1048576 count=16 2>/dev/null\n/usr/bin/touch '\(marker.path)'", in: root)

        try await Task.sleep(for: .seconds(1))
        let finishedUnread = FileManager.default.fileExists(atPath: marker.path)
        var received = 0
        var status: Int32?
        for await event in helper.events {
            switch event {
            case .output(let data): received += data.count
            case .exited(let code): status = code
            }
        }

        #expect(!finishedUnread)
        #expect(received == Self.outputByteCount)
        #expect(status == 0)
    }

    @Test("N1 [Security]: a helper that leaves more than 32 MiB of input unread is killed", .timeLimit(.minutes(1)))
    func n1UnreadInputKillsHelper() async throws {
        let root = Self.temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let helper = try Self.launch("exec /bin/sleep 20", in: root)
        let block = Data(count: 8 * 1024 * 1024)

        for _ in 0..<5 {
            helper.send(block)
        }
        var status: Int32?
        for await event in helper.events {
            if case .exited(let code) = event {
                status = code
            }
        }

        #expect(status == SIGKILL)
    }

    @Test("N1 [Security]: every helper exit is reported, also with many helpers at once", .timeLimit(.minutes(1)))
    func n1EveryExitIsReported() async throws {
        let spec = PluginLaunchSpec(
            helperURL: URL(fileURLWithPath: "/usr/bin/true"),
            libraryURL: URL(fileURLWithPath: "/plugin.dylib"),
            manifestJSON: "{}"
        )

        let statuses = try await withThrowingTaskGroup(of: Int32?.self) { group in
            for _ in 0..<200 {
                group.addTask {
                    var status: Int32?
                    for await event in try SystemPluginProcessLauncher().launch(spec).events {
                        if case .exited(let code) = event {
                            status = code
                        }
                    }
                    return status
                }
            }
            return try await group.reduce(into: []) { $0.append($1) }
        }

        #expect(statuses == Array(repeating: 0, count: 200))
    }
}
