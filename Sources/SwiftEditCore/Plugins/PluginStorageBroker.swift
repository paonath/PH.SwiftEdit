import Foundation

/// Why a plugin storage request was refused. Cases carry no path (`API-006`).
public enum PluginStorageError: Error, Equatable, Sendable {
    case scopeViolation
    case notFound
    case tooLarge
    case ioFailure
}

/// One entry of a plugin data folder.
public struct PluginStorageEntry: Sendable, Equatable {
    public let name: String
    public let isDirectory: Bool
    public let byteCount: Int
}

/// The only file access a sandboxed plugin has: confined to its data folder (`SEC-003`).
///
/// Relative paths may not contain `..`, `.` or empty components, and no component (nor the folder itself)
/// may be a symbolic link. Files are capped at 1 MiB; a batch read is capped at 256 files and 1 MiB in total.
public struct PluginStorageBroker: Sendable {
    public static let maximumFileByteCount = 1024 * 1024
    private static let maximumBatchCount = 256

    private let rootURL: URL

    public init(rootURL: URL) {
        self.rootURL = rootURL.standardizedFileURL
    }

    /// Entries of the folder (or of one of its subfolders), sorted by name; symbolic links are not listed.
    public func listEntries(in relativePath: String = "") throws(PluginStorageError) -> [PluginStorageEntry] {
        let folder = try confinedURL(relativePath, allowsRoot: true)
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { throw .notFound }
        return names.sorted().compactMap { name in
            guard let attributes = attributes(of: folder.appendingPathComponent(name)) else { return nil }
            let type = attributes[.type] as? FileAttributeType
            guard type == .typeRegular || type == .typeDirectory else { return nil }
            let size = (attributes[.size] as? Int) ?? 0
            return PluginStorageEntry(name: name, isDirectory: type == .typeDirectory, byteCount: type == .typeDirectory ? 0 : size)
        }
    }

    public func readContent(of relativePath: String) throws(PluginStorageError) -> Data {
        let file = try regularFile(relativePath)
        guard file.byteCount <= Self.maximumFileByteCount else { throw .tooLarge }
        return try readBytes(at: file.url, count: Self.maximumFileByteCount)
    }

    /// The first `maximumBytes` of each file, in request order.
    public func readPrefixes(of relativePaths: [String], maximumBytes: Int) throws(PluginStorageError) -> [Data] {
        let count = min(max(maximumBytes, 0), Self.maximumFileByteCount)
        guard relativePaths.count <= Self.maximumBatchCount else { throw .tooLarge }
        var total = 0
        var prefixes: [Data] = []
        for path in relativePaths {
            let prefix = try readBytes(at: try regularFile(path).url, count: count)
            total += prefix.count
            guard total <= Self.maximumFileByteCount else { throw .tooLarge }
            prefixes.append(prefix)
        }
        return prefixes
    }

    /// Writes atomically, creating missing subfolders.
    public func writeContent(_ data: Data, to relativePath: String) throws(PluginStorageError) {
        guard data.count <= Self.maximumFileByteCount else { throw .tooLarge }
        let url = try confinedURL(relativePath, allowsRoot: false)
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
        } catch {
            throw .ioFailure
        }
    }

    private func confinedURL(_ relativePath: String, allowsRoot: Bool) throws(PluginStorageError) -> URL {
        guard !isSymbolicLink(rootURL) else { throw .scopeViolation }
        if relativePath.isEmpty, allowsRoot {
            return rootURL
        }
        var url = rootURL
        for component in relativePath.split(separator: "/", omittingEmptySubsequences: false) {
            guard !component.isEmpty, component != ".", component != "..", !component.contains("\0") else {
                throw .scopeViolation
            }
            url.appendPathComponent(String(component))
            guard !isSymbolicLink(url) else { throw .scopeViolation }
        }
        return url
    }

    /// Only regular files: a FIFO or device would block the host.
    private func regularFile(_ relativePath: String) throws(PluginStorageError) -> (url: URL, byteCount: Int) {
        let url = try confinedURL(relativePath, allowsRoot: false)
        guard let attributes = attributes(of: url), attributes[.type] as? FileAttributeType == .typeRegular else {
            throw .notFound
        }
        return (url, (attributes[.size] as? Int) ?? 0)
    }

    private func readBytes(at url: URL, count: Int) throws(PluginStorageError) -> Data {
        do {
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            return try handle.read(upToCount: count) ?? Data()
        } catch {
            throw .ioFailure
        }
    }

    private func attributes(of url: URL) -> [FileAttributeKey: Any]? {
        try? FileManager.default.attributesOfItem(atPath: url.path)
    }

    private func isSymbolicLink(_ url: URL) -> Bool {
        attributes(of: url)?[.type] as? FileAttributeType == .typeSymbolicLink
    }
}
