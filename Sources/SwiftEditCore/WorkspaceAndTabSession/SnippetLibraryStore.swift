import Foundation

/// Ultra-lean in-memory cache entry storing exclusively a snippet's `name` and `description` (`REQ-003`).
public struct SnippetCacheEntry: Equatable, Hashable, Codable, Sendable, Identifiable {
    public let name: String
    public let description: String

    public var id: String { name }

    public init(name: String, description: String) {
        self.name = name
        self.description = description
    }
}

/// Symlink-confined `~/.SwiftEdit/snippets` persistence, `(name, description)` startup cache, and on-demand full-text frontmatter search (`REQ-003`, `REQ-005`, `DATA-001`, `DATA-003`, `SEC-003`).
public struct SnippetLibraryStore: Sendable {
    /// Maximum allowed snippet `.md` file size (`1 MiB`) preventing heap exhaustion on corrupted third-party drops (`CWE-400`).
    public static let maxSnippetFileBytes: UInt64 = 1_048_576
    /// Bounded prefix read (`64 KiB`) used when scanning YAML frontmatter headers for startup cache and full-text frontmatter search.
    public static let headerScanBytes: Int = 65_536

    public let snippetsDirectoryURL: URL
    private let fileSystem: any FileSystemProviding
    private let navigator: DotfileFolderNavigator

    /// Resolves the canonical `~/.SwiftEdit/snippets` directory alongside `JSONPreferencesStore.defaultConfigDirectoryURL()`.
    public static func defaultSnippetsDirectoryURL() -> URL {
        JSONPreferencesStore.defaultConfigDirectoryURL()
            .appendingPathComponent("snippets", isDirectory: true)
    }

    public init(
        snippetsDirectoryURL: URL = SnippetLibraryStore.defaultSnippetsDirectoryURL(),
        fileSystem: any FileSystemProviding = LocalFileSystemAdapter(),
        navigator: DotfileFolderNavigator? = nil
    ) {
        self.snippetsDirectoryURL = snippetsDirectoryURL.standardizedFileURL
        self.fileSystem = fileSystem
        self.navigator = navigator ?? DotfileFolderNavigator(fileSystem: fileSystem)
    }

    /// Returns `true` when a valid confined snippet matching `name` already exists inside `snippetsDirectoryURL`.
    public func snippetExists(named name: String) throws -> Bool {
        let filename = try SnippetTemplateCodec.filenameFromName(name)
        let directURL = snippetsDirectoryURL.appendingPathComponent(filename, isDirectory: false)
        if Self.itemExistsIncludingDanglingSymlink(atPath: directURL.path) {
            try verifyNonSymlinkInsideSnippetsScope(directURL)
            return true
        }
        return findExistingCaseVariantURL(forNormalizedName: try SnippetTemplateCodec.nameFromFilename(filename)) != nil
    }

    /// Resolves the confined `.md` file URL for `name`, supporting exact `<kebab-name>.md` as well as third-party filename casing variants.
    public func resolveSnippetFileURL(named name: String) throws -> URL {
        let filename = try SnippetTemplateCodec.filenameFromName(name)
        let directURL = snippetsDirectoryURL.appendingPathComponent(filename, isDirectory: false).standardizedFileURL
        if Self.itemExistsIncludingDanglingSymlink(atPath: directURL.path) {
            try verifyNonSymlinkInsideSnippetsScope(directURL)
            return directURL
        }
        let canonicalName = try SnippetTemplateCodec.nameFromFilename(filename)
        if let variantURL = findExistingCaseVariantURL(forNormalizedName: canonicalName) {
            try verifyNonSymlinkInsideSnippetsScope(variantURL)
            return variantURL
        }
        return directURL
    }

    /// Returns `true` when `candidateURL` is a non-symlink `.md` file located directly inside canonical `snippetsDirectoryURL`.
    public func containsSnippetURL(_ candidateURL: URL) -> Bool {
        guard candidateURL.pathExtension.lowercased() == "md",
              !Self.isRawSymbolicLink(atPath: candidateURL.path),
              !Self.isRawSymbolicLink(atPath: snippetsDirectoryURL.path) else {
            return false
        }
        let parentCanonical = candidateURL.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL.path
        let rootCanonical = snippetsDirectoryURL.resolvingSymlinksInPath().standardizedFileURL.path
        return parentCanonical == rootCanonical
    }

    /// Scans `~/.SwiftEdit/snippets` and returns sorted `(name, description)` cache entries, skipping invalid, binary, symlinked, or oversized files fail-closed (`REQ-003`).
    public func loadCache() -> [SnippetCacheEntry] {
        scanValidSnippetHeaders().map {
            SnippetCacheEntry(name: $0.name, description: $0.description)
        }
    }

    /// Reads and parses the full snippet `.md` document for editing or contextual insertion (`REQ-005`, `REQ-006`).
    public func readDocument(named name: String) throws -> SnippetDocument {
        try verifyDirectoryNotSymbolicLink()
        let fileURL = try resolveSnippetFileURL(named: name)
        let attrs = try fileSystem.fileAttributes(at: fileURL, withinScope: snippetsDirectoryURL)
        if attrs.isSymbolicLink {
            throw DomainError.securityScopeViolation(path: fileURL.path)
        }
        if attrs.byteSize > Self.maxSnippetFileBytes {
            throw DomainError.fileTooLarge(byteCount: attrs.byteSize)
        }
        let data = try fileSystem.readData(at: fileURL, maxBytes: nil, withinScope: snippetsDirectoryURL)
        if DocumentCodec.isBinaryPrefix(data) {
            throw DomainError.binaryFileSaveForbidden
        }
        let decoded = try DocumentCodec.decode(data)
        return try SnippetTemplateCodec.parseDocument(from: decoded.text, filename: fileURL.lastPathComponent)
    }

    /// Serializes and atomically writes a snippet `.md` template into `~/.SwiftEdit/snippets/<kebab-name>.md` (`REQ-004`, `DATA-004`).
    @discardableResult
    public func saveSnippet(
        name: String,
        description: String,
        variables: [SnippetVariableDefinition],
        body: String,
        allowOverwrite: Bool,
        lineEnding: LineEnding = .lf
    ) throws -> URL {
        _ = try SnippetTemplateCodec.filenameFromName(name)
        try ensureSnippetsDirectoryExists()
        let targetURL = try resolveSnippetFileURL(named: name)
        if Self.itemExistsIncludingDanglingSymlink(atPath: targetURL.path) {
            try verifyNonSymlinkInsideSnippetsScope(targetURL)
            if !allowOverwrite {
                throw DomainError.destinationAlreadyExists(path: targetURL.path)
            }
        }
        let serialized = try SnippetTemplateCodec.serialize(
            description: description,
            variables: variables,
            body: body,
            lineEnding: lineEnding
        )
        let data = Data(serialized.utf8)
        if UInt64(data.count) > Self.maxSnippetFileBytes {
            throw DomainError.fileTooLarge(byteCount: UInt64(data.count))
        }
        try fileSystem.writeAtomic(data: data, to: targetURL, withinScope: snippetsDirectoryURL)
        return targetURL
    }

    /// Moves the snippet `.md` file matching `name` to the system Trash after verifying canonical confinement (`REQ-005`, `SEC-003`).
    public func deleteSnippet(named name: String) throws {
        try verifyDirectoryNotSymbolicLink()
        let targetURL = try resolveSnippetFileURL(named: name)
        let attrs = try fileSystem.fileAttributes(at: targetURL, withinScope: snippetsDirectoryURL)
        if attrs.isSymbolicLink {
            throw DomainError.securityScopeViolation(path: targetURL.path)
        }
        try fileSystem.trashItem(at: targetURL, withinScope: snippetsDirectoryURL)
    }

    /// Performs on-demand case-insensitive full-text search across `name`, `description`, and all YAML frontmatter properties (`REQ-005`).
    public func searchFrontmatter(query: String, cachedEntries: [SnippetCacheEntry]? = nil) -> [SnippetCacheEntry] {
        guard !Self.isBlankQuery(query) else {
            return cachedEntries ?? loadCache()
        }
        return filterHeaders(loadHeaders(), query: query)
    }

    /// Reads the bounded frontmatter header of every valid snippet, so a caller can filter repeatedly without disk I/O.
    public func loadHeaders() -> [SnippetHeaderMetadata] {
        scanValidSnippetHeaders()
    }

    /// In-memory counterpart of `searchFrontmatter` over headers returned by `loadHeaders()`.
    public func filterHeaders(_ headers: [SnippetHeaderMetadata], query: String) -> [SnippetCacheEntry] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return headers
            .filter { needle.isEmpty || matchesFrontmatterQuery(header: $0, needle: needle) }
            .map { SnippetCacheEntry(name: $0.name, description: $0.description) }
    }

    public static func isBlankQuery(_ query: String) -> Bool {
        query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

private extension SnippetLibraryStore {
    /// A bounded prefix can end inside a multibyte UTF-8 scalar, which strict decoding rejects: cut back to the last newline.
    static func trimmedToLineBoundary(_ prefix: Data) -> Data {
        let isUTF16 = prefix.starts(with: [0xFF, 0xFE]) || prefix.starts(with: [0xFE, 0xFF])
        guard prefix.count >= headerScanBytes, !isUTF16, let newline = prefix.lastIndex(of: 0x0A) else {
            return prefix
        }
        return prefix.prefix(through: newline)
    }

    static func isRawSymbolicLink(atPath path: String) -> Bool {
        ((try? FileManager.default.attributesOfItem(atPath: path))?[.type] as? FileAttributeType) == .typeSymbolicLink
    }

    static func itemExistsIncludingDanglingSymlink(atPath path: String) -> Bool {
        FileManager.default.fileExists(atPath: path) || (try? FileManager.default.attributesOfItem(atPath: path)) != nil
    }

    func verifyDirectoryNotSymbolicLink() throws {
        let parentPath = snippetsDirectoryURL.deletingLastPathComponent().path
        if Self.isRawSymbolicLink(atPath: parentPath) || Self.isRawSymbolicLink(atPath: snippetsDirectoryURL.path) {
            throw DomainError.securityScopeViolation(path: snippetsDirectoryURL.path)
        }
    }

    func verifyNonSymlinkInsideSnippetsScope(_ url: URL) throws {
        try verifyDirectoryNotSymbolicLink()
        if Self.isRawSymbolicLink(atPath: url.path) {
            throw DomainError.securityScopeViolation(path: url.path)
        }
        let canonicalRoot = snippetsDirectoryURL.resolvingSymlinksInPath().standardizedFileURL.path
        let canonicalItem = url.resolvingSymlinksInPath().standardizedFileURL.path
        let prefix = canonicalRoot.hasSuffix("/") ? canonicalRoot : canonicalRoot + "/"
        guard canonicalItem.hasPrefix(prefix) else {
            throw DomainError.securityScopeViolation(path: url.path)
        }
    }

    func ensureSnippetsDirectoryExists() throws {
        try verifyDirectoryNotSymbolicLink()
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: snippetsDirectoryURL.path, isDirectory: &isDir) {
            guard isDir.boolValue else {
                throw DomainError.ioFailure("Snippets path exists as a non-directory file")
            }
            return
        }
        do {
            try FileManager.default.createDirectory(
                at: snippetsDirectoryURL,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
        } catch {
            throw DomainError.ioFailure(error.localizedDescription)
        }
    }

    func findExistingCaseVariantURL(forNormalizedName targetName: String) -> URL? {
        guard let entries = listConfinedCandidateEntries() else { return nil }
        for entry in entries {
            guard let derived = try? SnippetTemplateCodec.nameFromFilename(entry.name) else { continue }
            if derived.caseInsensitiveCompare(targetName) == .orderedSame {
                return entry.url
            }
        }
        return nil
    }

    func listConfinedCandidateEntries() -> [FolderEntryDescriptor]? {
        var isDir: ObjCBool = false
        guard !Self.isRawSymbolicLink(atPath: snippetsDirectoryURL.path),
              FileManager.default.fileExists(atPath: snippetsDirectoryURL.path, isDirectory: &isDir),
              isDir.boolValue else {
            return nil
        }
        guard let listing = try? navigator.listEntriesWithDiagnostics(
            in: snippetsDirectoryURL,
            withinScope: snippetsDirectoryURL,
            symlinkPolicy: .skipAndReport
        ) else {
            return nil
        }
        return listing.entries.filter { entry in
            !entry.isDirectory && !entry.isHiddenDotfile && !entry.isBinary && entry.name.lowercased().hasSuffix(".md")
        }
    }

    func scanValidSnippetHeaders() -> [SnippetHeaderMetadata] {
        guard let candidates = listConfinedCandidateEntries() else { return [] }
        var byName: [String: (header: SnippetHeaderMetadata, isCanonicalFile: Bool)] = [:]
        byName.reserveCapacity(candidates.count)
        for entry in candidates {
            guard let header = readValidatedHeader(for: entry) else { continue }
            let canonicalFile = (try? SnippetTemplateCodec.filenameFromName(header.name)) == entry.name
            if let existing = byName[header.name], existing.isCanonicalFile || !canonicalFile {
                continue
            }
            byName[header.name] = (header, canonicalFile)
        }
        var headers = byName.values.map(\.header)
        headers.sort { lhs, rhs in
            let cmp = lhs.name.localizedCaseInsensitiveCompare(rhs.name)
            return cmp == .orderedSame ? lhs.name < rhs.name : cmp == .orderedAscending
        }
        return headers
    }

    func readValidatedHeader(for entry: FolderEntryDescriptor) -> SnippetHeaderMetadata? {
        guard !Self.isRawSymbolicLink(atPath: entry.url.path),
              let attrs = try? fileSystem.fileAttributes(at: entry.url, withinScope: snippetsDirectoryURL),
              !attrs.isSymbolicLink,
              attrs.byteSize <= Self.maxSnippetFileBytes,
              let prefixData = try? fileSystem.readData(
                at: entry.url,
                maxBytes: Self.headerScanBytes,
                withinScope: snippetsDirectoryURL
              ),
              !DocumentCodec.isBinaryPrefix(prefixData),
              let decoded = try? DocumentCodec.decode(Self.trimmedToLineBoundary(prefixData)) else {
            return nil
        }
        return try? SnippetTemplateCodec.parseHeader(from: decoded.text, filename: entry.name)
    }

    func matchesFrontmatterQuery(header: SnippetHeaderMetadata, needle: String) -> Bool {
        header.name.localizedCaseInsensitiveContains(needle)
            || header.description.localizedCaseInsensitiveContains(needle)
            || header.frontmatterSearchText.localizedCaseInsensitiveContains(needle)
    }
}
