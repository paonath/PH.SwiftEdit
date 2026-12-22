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

    @Test("N1 [Security]: manifest errors never carry a path or the rejected value")
    func n1ErrorsCarryNoPath() {
        let described = PluginManifestError.allCases.map(\.localizedDescription)

        #expect(described.allSatisfy { !$0.contains("/") && !$0.contains("evil") })
    }
}
