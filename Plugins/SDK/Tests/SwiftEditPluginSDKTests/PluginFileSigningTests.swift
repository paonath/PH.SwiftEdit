import CryptoKit
import Foundation
import Testing
@testable import plugin_catalog

/// `sign-file` / `verify-file`: detached Ed25519 signatures for release archives larger than the 1 MiB catalog limit.
@Suite(.serialized)
struct PluginFileSigningTests {
    private static func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("file-signing-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private static func run(_ arguments: [String], key: String? = nil, printed: inout [String]) -> Int32 {
        var collected: [String] = []
        let status = PluginCatalogCommand.run(
            arguments,
            environment: key.map { ["PLUGIN_CATALOG_SIGNING_KEY": $0] } ?? [:],
            out: { collected.append($0) }, err: { collected.append($0) }
        )
        printed += collected
        return status
    }

    @Test("P8: sign-file then verify-file succeeds on a file larger than the 1 MiB catalog limit")
    func p8SignVerifyLargeFile() throws {
        // GIVEN a 2 MiB archive, a fresh key pair and the public key on disk
        let dir = try Self.folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let archive = dir.appendingPathComponent("app.zip")
        let signature = dir.appendingPathComponent("app.zip.sig")
        let publicKey = dir.appendingPathComponent("public-key.txt")
        try Data(repeating: 0x5A, count: 2 * 1024 * 1024).write(to: archive)
        let keys = CatalogSigner.keygen()
        try Data((keys.publicKey + "\n").utf8).write(to: publicKey)
        var printed: [String] = []

        // WHEN the archive is signed and verified
        let signed = Self.run(["sign-file", "--file", archive.path, "--output", signature.path], key: keys.privateKey, printed: &printed)
        let verified = Self.run(
            ["verify-file", "--file", archive.path, "--signature", signature.path, "--public-key", publicKey.path],
            printed: &printed
        )

        // THEN both succeed, the signature is a 64-byte Ed25519 value and the private key is never printed
        #expect(signed == 0)
        #expect(verified == 0)
        let raw = Data(base64Encoded: try String(contentsOf: signature, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines))
        #expect(raw?.count == 64)
        #expect(!printed.joined().contains(keys.privateKey))
    }

    @Test("N8 [Security]: a tampered archive or a foreign public key fails verify-file")
    func n8TamperedOrForeignKeyFails() throws {
        // GIVEN a signed archive
        let dir = try Self.folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let archive = dir.appendingPathComponent("app.zip")
        let signature = dir.appendingPathComponent("app.zip.sig")
        let foreign = dir.appendingPathComponent("foreign.txt")
        try Data(repeating: 0x01, count: 4096).write(to: archive)
        let keys = CatalogSigner.keygen()
        try Data(CatalogSigner.keygen().publicKey.utf8).write(to: foreign)
        let own = dir.appendingPathComponent("own.txt")
        try Data(keys.publicKey.utf8).write(to: own)
        var printed: [String] = []
        #expect(Self.run(["sign-file", "--file", archive.path, "--output", signature.path], key: keys.privateKey, printed: &printed) == 0)

        // WHEN verified with a foreign key, and after one byte of the archive changes
        let foreignStatus = Self.run(
            ["verify-file", "--file", archive.path, "--signature", signature.path, "--public-key", foreign.path], printed: &printed
        )
        var bytes = try Data(contentsOf: archive)
        bytes[100] ^= 0xFF
        try bytes.write(to: archive)
        let tamperedStatus = Self.run(
            ["verify-file", "--file", archive.path, "--signature", signature.path, "--public-key", own.path], printed: &printed
        )

        // THEN both exit 1
        #expect(foreignStatus == 1)
        #expect(tamperedStatus == 1)
    }

    @Test("N8 [Security]: sign-file without a key, or with a malformed key, exits 1, writes nothing and prints no key")
    func n8MissingKeyFailsClosed() throws {
        let dir = try Self.folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let archive = dir.appendingPathComponent("app.zip")
        let signature = dir.appendingPathComponent("app.zip.sig")
        try Data("zip".utf8).write(to: archive)
        var printed: [String] = []

        let missing = Self.run(["sign-file", "--file", archive.path, "--output", signature.path], printed: &printed)
        let malformed = Self.run(
            ["sign-file", "--file", archive.path, "--output", signature.path], key: "not-base64-SECRETVALUE", printed: &printed
        )

        #expect(missing == 1)
        #expect(malformed == 1)
        #expect(!FileManager.default.fileExists(atPath: signature.path))
        #expect(!printed.joined().contains("SECRETVALUE"))
    }

    @Test("N8 [Security]: sign-file refuses a symbolic link and a directory as input")
    func n8RefusesSymlinkAndDirectory() throws {
        // GIVEN a symlink to a real file and a directory
        let dir = try Self.folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let target = dir.appendingPathComponent("secret.txt")
        try Data("private".utf8).write(to: target)
        let link = dir.appendingPathComponent("link.zip")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        let signature = dir.appendingPathComponent("out.sig")
        let key = CatalogSigner.keygen().privateKey
        var printed: [String] = []

        // WHEN either is signed
        let viaLink = Self.run(["sign-file", "--file", link.path, "--output", signature.path], key: key, printed: &printed)
        let viaDirectory = Self.run(["sign-file", "--file", dir.path, "--output", signature.path], key: key, printed: &printed)

        // THEN both exit 1 and no signature is written
        #expect(viaLink == 1)
        #expect(viaDirectory == 1)
        #expect(!FileManager.default.fileExists(atPath: signature.path))
    }

    @Test("N8 [Security]: a file above the size limit is refused before it is loaded")
    func n8OversizedFileRefused() throws {
        let dir = try Self.folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let archive = dir.appendingPathComponent("big.zip")
        try Data(repeating: 0, count: 2048).write(to: archive)

        #expect(throws: CatalogError.fileTooLarge) { try SigningInput.read(archive, limit: 1024) }
        #expect(SigningInput.maximumByteCount == 512 * 1024 * 1024)
    }

    @Test("N8: sign-file and verify-file without their options exit with usage code 2")
    func n8Usage() {
        var printed: [String] = []
        #expect(Self.run(["sign-file", "--file", "x"], key: "k", printed: &printed) == 2)
        #expect(Self.run(["verify-file", "--file", "x", "--signature", "y"], printed: &printed) == 2)
    }
}
