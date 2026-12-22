import Foundation
import Testing
import SwiftEditPluginProtocol

/// REQ-003: manifest v1 decoding is fail-closed.
@Suite("PluginManifestTests")
struct PluginManifestTests {
    private static func manifest(
        schema: Int = 1,
        id: String = "it.ph.fixture",
        version: String = "1.0.0",
        entry: String = "fixture.dylib",
        range: String = #"{"min":1,"max":1}"#,
        padding: String = ""
    ) -> Data {
        Data("""
        {"schemaVersion":\(schema),"id":"\(id)","name":"Fixture","version":"\(version)","protocolVersion":\(range),
         "entry":"\(entry)","capabilities":["storage"],"padding":"\(padding)"}
        """.utf8)
    }

    @Test("P1: a valid manifest v1 decodes with its declared capabilities")
    func p1ValidManifestDecodes() throws {
        let manifest = try PluginManifest.decode(Self.manifest())

        #expect(manifest.id == "it.ph.fixture")
        #expect(manifest.version == "1.0.0")
        #expect(manifest.protocolVersion == PluginProtocolRange(min: 1, max: 1))
        #expect(manifest.entry == "fixture.dylib")
        #expect(manifest.capabilities == ["storage"])
    }

    @Test("N1 [Security]: an invalid manifest is rejected with a typed error", arguments: [
        (manifest(entry: "../evil.dylib"), PluginManifestError.invalidEntry),
        (manifest(entry: ".."), PluginManifestError.invalidEntry),
        (manifest(id: "Bad Id"), PluginManifestError.invalidID),
        (manifest(id: "ab"), PluginManifestError.invalidID),
        (manifest(id: "..."), PluginManifestError.invalidID),
        (manifest(version: "1.0"), PluginManifestError.invalidVersion),
        (manifest(range: #"{"min":2,"max":3}"#), PluginManifestError.unsupportedProtocol),
        (manifest(range: #"{"min":3,"max":1}"#), PluginManifestError.unsupportedProtocol),
        (manifest(schema: 2), PluginManifestError.unsupportedSchema),
        (manifest(padding: String(repeating: "a", count: 65_536)), PluginManifestError.tooLarge),
        (Data("{".utf8), PluginManifestError.malformed),
    ])
    func n1InvalidManifestRejected(data: Data, expected: PluginManifestError) {
        #expect(throws: expected) { try PluginManifest.decode(data) }
    }

    /// Manifest JSON with optional `kind`, `entry`, `minAppVersion` and `contributes` (change 049).
    private static func manifest(kind: String?, entry: String?, minAppVersion: String? = nil, contributes: Bool = false) -> Data {
        var fields = [
            #""schemaVersion":1"#, #""id":"it.ph.font.sample""#, #""name":"Sample""#, #""version":"1.0.0""#,
            #""protocolVersion":{"min":1,"max":1}"#, #""capabilities":[]"#,
        ]
        if let kind { fields.append(#""kind":"\#(kind)""#) }
        if let entry { fields.append(#""entry":"\#(entry)""#) }
        if let minAppVersion { fields.append(#""minAppVersion":"\#(minAppVersion)""#) }
        if contributes { fields.append(#""contributes":{"commands":[{"id":"x"}]}"#) }
        return Data("{\(fields.joined(separator: ","))}".utf8)
    }

    @Test("P1 (049): a manifest without kind is a library")
    func p1MissingKindDefaultsToLibrary() throws {
        let manifest = try PluginManifest.decode(Self.manifest())

        #expect(manifest.kind == .library)
        #expect(manifest.minAppVersion == nil)
    }

    @Test("P1 (049): an asset pack decodes without entry, with minAppVersion, ignoring contributes")
    func p1AssetPackDecodes() throws {
        let data = Self.manifest(kind: "assets", entry: nil, minAppVersion: "0.2.0", contributes: true)

        let manifest = try PluginManifest.decode(data)

        #expect(manifest.kind == .assets)
        #expect(manifest.entry == nil)
        #expect(manifest.minAppVersion == "0.2.0")
    }

    @Test("P1 (049): an explicit library with entry decodes")
    func p1ExplicitLibraryDecodes() throws {
        let manifest = try PluginManifest.decode(Self.manifest(kind: "library", entry: "sample.dylib"))

        #expect(manifest.kind == .library)
        #expect(manifest.entry == "sample.dylib")
    }

    @Test("N1 [Security] (049): invalid kind, entry and minAppVersion combinations are rejected", arguments: [
        (manifest(kind: "script", entry: "x.dylib"), PluginManifestError.invalidKind),
        (manifest(kind: "assets", entry: "x.dylib"), PluginManifestError.invalidEntry),
        (manifest(kind: "library", entry: nil), PluginManifestError.invalidEntry),
        (manifest(kind: nil, entry: nil), PluginManifestError.invalidEntry),
        (manifest(kind: "library", entry: "x.dylib", minAppVersion: "latest"), PluginManifestError.invalidVersion),
    ])
    func n1InvalidKindCombinationsRejected(data: Data, expected: PluginManifestError) {
        #expect(throws: expected) { try PluginManifest.decode(data) }
    }

    @Test("N1 [Security]: manifest errors never carry a path or the rejected value")
    func n1ErrorsCarryNoPath() {
        let described = PluginManifestError.allCases.map(\.localizedDescription)

        #expect(described.allSatisfy { !$0.contains("/") && !$0.contains("evil") })
    }
}
