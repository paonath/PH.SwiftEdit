import Foundation
import SwiftEditPluginProtocol
import SwiftEditPluginTesting
import Testing
import TemplatePlugin

/// Change 049 REQ-003 (plugin-sdk-and-distribution): the template builds and answers through the harness.
@Suite("TemplatePluginTests")
struct TemplatePluginTests {
    private static func manifest() throws -> PluginManifest {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("manifest.json")
        return try PluginManifest.decode(Data(contentsOf: url))
    }

    @Test("P4: the manifest decodes and template.hello answers Hello")
    func p4HelloAnswers() throws {
        // GIVEN the template manifest and plugin in the harness
        let manifest = try Self.manifest()
        let harness = PluginTestHarness(plugin: TemplatePlugin(), manifest: manifest)

        // WHEN template.hello is invoked
        let result = try harness.invoke("template.hello").get()

        // THEN it answers Hello and the manifest names the template library
        #expect(result == ["text": "Hello"])
        #expect(manifest.id == "it.ph.template")
        #expect(manifest.entry == "libTemplatePlugin.dylib")
    }

    @Test("N4: an unknown action answers methodNotFound and the runtime keeps serving")
    func n4UnknownAction() throws {
        // GIVEN the template plugin in the harness
        let harness = PluginTestHarness(plugin: TemplatePlugin(), manifest: try Self.manifest())

        // WHEN an unknown action is followed by template.hello
        let missing = harness.invoke("template.missing")
        let hello = harness.invoke("template.hello")

        // THEN the first is methodNotFound and the second still succeeds
        #expect(missing == .failure(PluginErrorPayload(code: .methodNotFound)))
        #expect((try? hello.get()) == ["text": "Hello"])
    }
}
