import CryptoKit
import Foundation
import Testing
@testable import plugin_catalog

/// Change 049 REQ-005 (plugin-sdk-and-distribution): merged, Ed25519-signed and verified plugin catalog.
@Suite("PluginCatalogTests")
struct PluginCatalogTests {
    private static let baseURL = "https://github.com/paonath/PH.SwiftEdit/releases/download"
    private static let goodSHA = String(repeating: "a", count: 64)

    private static func metadata(id: String, version: String, sha256: String = goodSHA, padding: Int = 0) -> Data {
        Data("""
        {"id":"\(id)","name":"N","version":"\(version)","kind":"library","protocolVersion":{"min":1,"max":1},
         "file":"\(id)-\(version).zip","sha256":"\(sha256)","size":1234,"capabilities":[],"note":"\(String(repeating: "x", count: padding))"}
        """.utf8)
    }

    private struct Catalog: Decodable {
        struct Entry: Decodable {
            let id: String
            let version: String
            let url: String
            let sha256: String
        }

        let schemaVersion: Int
        let plugins: [Entry]
    }

    @Test("P6: merge keeps the latest version per id, sorted by id, with tag download URLs")
    func p6MergeLatestSorted() throws {
        // GIVEN metadata for it.ph.b 0.1.0, it.ph.a 1.0.0 and it.ph.a 1.1.0
        let inputs = [
            Self.metadata(id: "it.ph.b", version: "0.1.0"),
            Self.metadata(id: "it.ph.a", version: "1.0.0"),
            Self.metadata(id: "it.ph.a", version: "1.1.0"),
        ]

        // WHEN merging
        let data = try CatalogBuilder.merge(metadata: inputs, baseURL: Self.baseURL)
        let catalog = try JSONDecoder().decode(Catalog.self, from: data)

        // THEN a then b, a at 1.1.0, URLs point at the plugin tag release
        #expect(catalog.schemaVersion == 1)
        #expect(catalog.plugins.map(\.id) == ["it.ph.a", "it.ph.b"])
        #expect(catalog.plugins.first?.version == "1.1.0")
        #expect(catalog.plugins.first?.url == "\(Self.baseURL)/plugin/it.ph.a/v1.1.0/it.ph.a-1.1.0.zip")
    }

    @Test("P6: merge output bytes are stable regardless of input order")
    func p6StableBytes() throws {
        let a = Self.metadata(id: "it.ph.a", version: "1.0.0")
        let b = Self.metadata(id: "it.ph.b", version: "2.0.0")

        let first = try CatalogBuilder.merge(metadata: [a, b], baseURL: Self.baseURL)
        let second = try CatalogBuilder.merge(metadata: [b, a], baseURL: Self.baseURL)

        #expect(!first.isEmpty)
        #expect(first == second)
    }

    @Test("P6: sign then verify succeeds with a fresh key pair")
    func p6SignVerifyRoundTrip() throws {
        // GIVEN a merged catalog and an ephemeral key pair
        let catalog = try CatalogBuilder.merge(metadata: [Self.metadata(id: "it.ph.a", version: "1.0.0")], baseURL: Self.baseURL)
        let keys = CatalogSigner.keygen()

        // WHEN signing and verifying
        let signature = try CatalogSigner.sign(catalog: catalog, privateKey: keys.privateKey)

        // THEN verification passes and the public key matches CryptoKit's derivation
        try CatalogSigner.verify(catalog: catalog, signature: signature, publicKey: keys.publicKey)
        let privateKey = try Curve25519.Signing.PrivateKey(rawRepresentation: Data(base64Encoded: keys.privateKey) ?? Data())
        #expect(privateKey.publicKey.rawRepresentation.base64EncodedString() == keys.publicKey)
    }

    @Test("N6 [Security]: a tampered catalog or a foreign key fails verification")
    func n6TamperedCatalogFails() throws {
        // GIVEN a signed catalog
        var catalog = try CatalogBuilder.merge(metadata: [Self.metadata(id: "it.ph.a", version: "1.0.0")], baseURL: Self.baseURL)
        let keys = CatalogSigner.keygen()
        let signature = try CatalogSigner.sign(catalog: catalog, privateKey: keys.privateKey)
        let other = CatalogSigner.keygen()

        // WHEN one byte changes, or another public key is used
        try #require(!catalog.isEmpty)
        catalog[catalog.startIndex] ^= 0x01

        // THEN both verifications fail with badSignature
        #expect(throws: CatalogError.badSignature) { try CatalogSigner.verify(catalog: catalog, signature: signature, publicKey: keys.publicKey) }
        catalog[catalog.startIndex] ^= 0x01
        #expect(throws: CatalogError.badSignature) { try CatalogSigner.verify(catalog: catalog, signature: signature, publicKey: other.publicKey) }
    }

    @Test("N6 [Security]: invalid metadata is rejected", arguments: [
        (metadata(id: "it.ph.a", version: "1.0.0", sha256: String(repeating: "a", count: 63)), CatalogError.invalidSHA256),
        (metadata(id: "it.ph.a", version: "1.0.0", sha256: String(repeating: "G", count: 64)), CatalogError.invalidSHA256),
        (metadata(id: "Bad Id", version: "1.0.0"), CatalogError.invalidID),
        (metadata(id: "it.ph.a", version: "latest"), CatalogError.invalidVersion),
        (metadata(id: "it.ph.a", version: "1.0.0", padding: 1_048_576), CatalogError.tooLarge),
        (Data("{".utf8), CatalogError.malformed),
    ])
    func n6InvalidMetadata(data: Data, expected: CatalogError) {
        #expect(throws: expected) { try CatalogBuilder.merge(metadata: [data], baseURL: Self.baseURL) }
    }

    @Test("N6 [Security]: a base URL outside https://github.com and duplicate versions are rejected")
    func n6BadURLAndDuplicates() {
        let a = Self.metadata(id: "it.ph.a", version: "1.0.0")

        #expect(throws: CatalogError.invalidURL) { try CatalogBuilder.merge(metadata: [a], baseURL: "http://evil.example") }
        #expect(throws: CatalogError.invalidURL) { try CatalogBuilder.merge(metadata: [a], baseURL: "https://github.com.evil.example/x") }
        #expect(throws: CatalogError.duplicateEntry) { try CatalogBuilder.merge(metadata: [a, a], baseURL: Self.baseURL) }
    }

    @Test("N6 [Security]: signing without PLUGIN_CATALOG_SIGNING_KEY exits non-zero, writes nothing and prints no key")
    func n6MissingKeyFailsClosed() throws {
        // GIVEN a catalog file in a temporary folder and no signing key in the environment
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("catalog-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let catalog = folder.appendingPathComponent("index.json")
        let signature = folder.appendingPathComponent("index.json.sig")
        try Data("{}".utf8).write(to: catalog)
        var printed: [String] = []

        // WHEN sign runs without a key, and with a malformed key
        let missing = PluginCatalogCommand.run(
            ["sign", "--catalog", catalog.path, "--output", signature.path],
            environment: [:], out: { printed.append($0) }, err: { printed.append($0) }
        )
        let malformed = PluginCatalogCommand.run(
            ["sign", "--catalog", catalog.path, "--output", signature.path],
            environment: ["PLUGIN_CATALOG_SIGNING_KEY": "not-base64-SECRETVALUE"], out: { printed.append($0) }, err: { printed.append($0) }
        )

        // THEN both exit 1, no signature exists and the key value never appears
        #expect(missing == 1)
        #expect(malformed == 1)
        #expect(!FileManager.default.fileExists(atPath: signature.path))
        #expect(!printed.joined().contains("SECRETVALUE"))
    }

    @Test("N6: unknown command or missing option exits with usage code 2")
    func n6Usage() {
        #expect(PluginCatalogCommand.run(["bogus"], environment: [:], out: { _ in }, err: { _ in }) == 2)
        #expect(PluginCatalogCommand.run(["verify", "--catalog", "x"], environment: [:], out: { _ in }, err: { _ in }) == 2)
    }
}
