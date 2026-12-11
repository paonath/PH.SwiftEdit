import Foundation
import Testing
@testable import SwiftEditCore

private final class RecordingTrasherFake: ItemTrashing, @unchecked Sendable {
    private let lock = NSLock()
    private(set) var trashedURLs: [URL] = []

    func trashItem(at url: URL) throws {
        lock.lock()
        trashedURLs.append(url.standardizedFileURL)
        lock.unlock()
        try FileManager.default.removeItem(at: url)
    }
}

@Suite("SnippetLibraryStoreTests")
struct SnippetLibraryStoreTests {

    private static func makeEphemeralSnippetsDir() throws -> URL {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("SwiftEditSnippetStoreTests-\(UUID().uuidString)", isDirectory: true)
        let snippets = base.appendingPathComponent("snippets", isDirectory: true)
        return snippets
    }

    @Test("P3: defaultSnippetsDirectoryURL points to ~/.SwiftEdit/snippets and SnippetCacheEntry stores strictly name and description")
    func p3DefaultDirectoryAndStrictTwoFieldCacheInvariant() {
        let defaultURL = SnippetLibraryStore.defaultSnippetsDirectoryURL()
        let entry = SnippetCacheEntry(name: "note della spesa", description: "Spese mensili")
        let storedFieldNames = Mirror(reflecting: entry).children.compactMap(\.label)

        #expect(defaultURL.lastPathComponent == "snippets")
        #expect(defaultURL.deletingLastPathComponent().lastPathComponent == ".SwiftEdit")
        #expect(storedFieldNames == ["name", "description"])
    }

    @Test("P3b: saveSnippet, loadCache, readDocument, containsSnippetURL, and Trash-backed deleteSnippet round-trip snippets on disk")
    func p3bSaveLoadReadAndDeleteRoundTrip() throws {
        let snippetsDir = try Self.makeEphemeralSnippetsDir()
        defer { try? FileManager.default.removeItem(at: snippetsDir.deletingLastPathComponent()) }
        let trasher = RecordingTrasherFake()
        let fs = LocalFileSystemAdapter(trasher: trasher)
        let store = SnippetLibraryStore(snippetsDirectoryURL: snippetsDir, fileSystem: fs)

        let initialCache = store.loadCache()
        let savedURL = try store.saveSnippet(
            name: "note della spesa",
            description: "Budget mensile famiglia",
            variables: [
                SnippetVariableDefinition(name: "DateOfBirth", type: .date),
                SnippetVariableDefinition(name: "Name", type: .text),
            ],
            body: "Data: {{DateOfBirth}}\nNome: {{Name}}",
            allowOverwrite: false
        )
        let thirdPartyURL = snippetsDir.appendingPathComponent("verbale-riunione.md")
        try "---\ndescription: Allineamento sprint\nauthor: Paolo\ncategory: agile\n---\n# Verbale".write(
            to: thirdPartyURL,
            atomically: true,
            encoding: .utf8
        )

        let loadedCache = store.loadCache()
        let exists = try store.snippetExists(named: "note della spesa")
        let contains = store.containsSnippetURL(savedURL)
        let fullDoc = try store.readDocument(named: "note della spesa")
        let searchByAuthor = store.searchFrontmatter(query: "Paolo")
        let searchByVariable = store.searchFrontmatter(query: "DateOfBirth")
        let searchByName = store.searchFrontmatter(query: "spesa")

        try store.deleteSnippet(named: "verbale riunione")
        let cacheAfterDelete = store.loadCache()

        #expect(initialCache.isEmpty)
        #expect(savedURL.lastPathComponent == "note-della-spesa.md")
        #expect(exists)
        #expect(contains)
        #expect(loadedCache == [
            SnippetCacheEntry(name: "note della spesa", description: "Budget mensile famiglia"),
            SnippetCacheEntry(name: "verbale riunione", description: "Allineamento sprint"),
        ])
        #expect(fullDoc.variables == [
            SnippetVariableDefinition(name: "DateOfBirth", type: .date),
            SnippetVariableDefinition(name: "Name", type: .text),
        ])
        #expect(fullDoc.body == "Data: {{DateOfBirth}}\nNome: {{Name}}")
        #expect(searchByAuthor == [SnippetCacheEntry(name: "verbale riunione", description: "Allineamento sprint")])
        #expect(searchByVariable == [SnippetCacheEntry(name: "note della spesa", description: "Budget mensile famiglia")])
        #expect(searchByName == [SnippetCacheEntry(name: "note della spesa", description: "Budget mensile famiglia")])
        #expect(trasher.trashedURLs == [thirdPartyURL.standardizedFileURL])
        #expect(cacheAfterDelete == [SnippetCacheEntry(name: "note della spesa", description: "Budget mensile famiglia")])
    }

    @Test("N3 [Security]: saveSnippet rejects duplicate without allowOverwrite and permits explicit overwrite when allowOverwrite is true")
    func n3SaveCollisionPolicy() throws {
        let snippetsDir = try Self.makeEphemeralSnippetsDir()
        defer { try? FileManager.default.removeItem(at: snippetsDir.deletingLastPathComponent()) }
        let store = SnippetLibraryStore(snippetsDirectoryURL: snippetsDir)

        _ = try store.saveSnippet(
            name: "scheda cliente",
            description: "Versione 1",
            variables: [],
            body: "V1",
            allowOverwrite: false
        )

        #expect(throws: DomainError.self) {
            _ = try store.saveSnippet(
                name: "scheda cliente",
                description: "Versione 2",
                variables: [],
                body: "V2",
                allowOverwrite: false
            )
        }
        let unchanged = try store.readDocument(named: "scheda cliente")
        _ = try store.saveSnippet(
            name: "scheda cliente",
            description: "Versione 2",
            variables: [],
            body: "V2",
            allowOverwrite: true
        )
        let overwritten = try store.readDocument(named: "scheda cliente")

        #expect(unchanged.description == "Versione 1")
        #expect(unchanged.body == "V1")
        #expect(overwritten.description == "Versione 2")
        #expect(overwritten.body == "V2")
    }

    @Test("N3b [Security]: loadCache, searchFrontmatter, readDocument, and deleteSnippet quarantine escaping symlinks, NUL binaries, non-.md files, and > 1 MiB files")
    func n3bQuarantinesEscapingSymlinksBinariesAndOversizedFiles() throws {
        let snippetsDir = try Self.makeEphemeralSnippetsDir()
        let parentDir = snippetsDir.deletingLastPathComponent()
        defer { try? FileManager.default.removeItem(at: parentDir) }
        try FileManager.default.createDirectory(at: snippetsDir, withIntermediateDirectories: true)

        let validURL = snippetsDir.appendingPathComponent("valido.md")
        try "---\ndescription: Valido\n---\nOK".write(to: validURL, atomically: true, encoding: .utf8)

        let outsideSecret = parentDir.appendingPathComponent("outside-secret.md")
        try "---\ndescription: TopSecret\n---\nLEAK".write(to: outsideSecret, atomically: true, encoding: .utf8)
        let symlinkURL = snippetsDir.appendingPathComponent("escape-link.md")
        try FileManager.default.createSymbolicLink(at: symlinkURL, withDestinationURL: outsideSecret)

        let binaryURL = snippetsDir.appendingPathComponent("corrupt-binary.md")
        try Data([0x2D, 0x2D, 0x2D, 0x00, 0x41, 0x42]).write(to: binaryURL)

        let nonMarkdownURL = snippetsDir.appendingPathComponent("ignored.txt")
        try "hello".write(to: nonMarkdownURL, atomically: true, encoding: .utf8)

        let oversizedURL = snippetsDir.appendingPathComponent("oversized.md")
        let bigPayload = "---\ndescription: Huge\n---\n" + String(repeating: "A", count: Int(SnippetLibraryStore.maxSnippetFileBytes) + 64)
        try bigPayload.write(to: oversizedURL, atomically: true, encoding: .utf8)

        let trasher = RecordingTrasherFake()
        let store = SnippetLibraryStore(
            snippetsDirectoryURL: snippetsDir,
            fileSystem: LocalFileSystemAdapter(trasher: trasher)
        )

        let cached = store.loadCache()
        let secretSearch = store.searchFrontmatter(query: "TopSecret")
        let hugeSearch = store.searchFrontmatter(query: "Huge")

        #expect(cached == [SnippetCacheEntry(name: "valido", description: "Valido")])
        #expect(secretSearch.isEmpty)
        #expect(hugeSearch.isEmpty)
        #expect(throws: DomainError.self) {
            _ = try store.readDocument(named: "escape link")
        }
        #expect(throws: DomainError.self) {
            try store.deleteSnippet(named: "escape link")
        }
        #expect(throws: DomainError.self) {
            _ = try store.readDocument(named: "corrupt binary")
        }
        #expect(throws: DomainError.self) {
            _ = try store.readDocument(named: "oversized")
        }
        #expect(FileManager.default.fileExists(atPath: outsideSecret.path))
    }

    @Test("N3c [Security]: External filenames collapsing to the same derived snippet name deduplicate deterministically preferring canonical kebab filename")
    func n3cDeduplicatesCollidingExternalFilenames() throws {
        let snippetsDir = try Self.makeEphemeralSnippetsDir()
        defer { try? FileManager.default.removeItem(at: snippetsDir.deletingLastPathComponent()) }
        try FileManager.default.createDirectory(at: snippetsDir, withIntermediateDirectories: true)

        try "---\ndescription: Doppio trattino esterno\n---\nALT".write(
            to: snippetsDir.appendingPathComponent("note--spesa.md"),
            atomically: true,
            encoding: .utf8
        )
        try "---\ndescription: Canonico singolo trattino\n---\nCANON".write(
            to: snippetsDir.appendingPathComponent("note-spesa.md"),
            atomically: true,
            encoding: .utf8
        )

        let store = SnippetLibraryStore(snippetsDirectoryURL: snippetsDir)
        let cached = store.loadCache()

        #expect(cached == [SnippetCacheEntry(name: "note spesa", description: "Canonico singolo trattino")])
    }
}
