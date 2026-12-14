#if os(macOS)
import Foundation
import os
import SwiftEditCore

/// The text log of one plugin: `plugins/<id>.log`, 1 MiB per file, three files.
///
/// Rotation is done here because the app's file logger cannot keep a fixed active file name. Lines are
/// written on a private serial queue, never on the main actor.
final class PluginLogSink: Sendable {
    private static let maximumFileByteCount = 1024 * 1024
    private static let rotatedFileCount = 2

    private let fileURL: URL?
    private let queue = DispatchQueue(label: "ph.swiftedit.plugin.log", qos: .utility)

    /// A sink whose folder cannot be created safely (for example a symbolic link) discards every line.
    init(plugin: DiagnosticPluginID, logDirectory: URL) {
        let folder = logDirectory.appendingPathComponent("plugins", isDirectory: true)
        fileURL = AppLogging.prepareDirectory(at: folder) ? folder.appendingPathComponent("\(plugin).log") : nil
    }

    func appendPluginLine(_ line: String) {
        guard let fileURL else { return }
        queue.async {
            Self.persistPluginLine(Data((line + "\n").utf8), to: fileURL)
        }
    }

    /// Returns once every queued line is on disk.
    func flush() {
        queue.sync {}
    }

    private static func persistPluginLine(_ data: Data, to url: URL) {
        let manager = FileManager.default
        let attributes = try? manager.attributesOfItem(atPath: url.path)
        guard attributes?[.type] as? FileAttributeType != .typeSymbolicLink else { return }
        if let size = attributes?[.size] as? Int, size + data.count > maximumFileByteCount {
            rotatePluginLogs(url)
        }
        if !manager.fileExists(atPath: url.path) {
            manager.createFile(atPath: url.path, contents: nil, attributes: [.posixPermissions: 0o600])
        }
        guard let handle = try? FileHandle(forWritingTo: url) else { return }
        defer { try? handle.close() }
        _ = try? handle.seekToEnd()
        try? handle.write(contentsOf: data)
    }

    private static func rotatePluginLogs(_ url: URL) {
        let manager = FileManager.default
        let rotated = { (index: Int) in index == 0 ? url : url.appendingPathExtension("\(index)") }
        try? manager.removeItem(at: rotated(rotatedFileCount))
        for index in stride(from: rotatedFileCount, to: 0, by: -1) {
            try? manager.moveItem(at: rotated(index - 1), to: rotated(index))
        }
    }
}
#endif
