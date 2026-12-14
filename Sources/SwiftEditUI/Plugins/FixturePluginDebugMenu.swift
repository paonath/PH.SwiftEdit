#if os(macOS) && DEBUG
import AppKit
import SwiftEditCore
import SwiftEditPluginProtocol
import SwiftUI

/// Debug-only driver of the bundled fixture plugin, used to check the runtime outside the tests.
@MainActor
final class FixturePluginDebugRunner {
    static let shared = FixturePluginDebugRunner()

    private static let manifestJSON = """
    {"schemaVersion":1,"id":"it.ph.fixture","name":"Fixture","version":"1.0.0",\
    "protocolVersion":{"min":1,"max":1},"entry":"libSwiftEditPluginFixture.dylib","capabilities":[]}
    """

    private lazy var supervisor = makeSupervisor()

    func runFixture() {
        invoke("fixture.echo")
    }

    func crashFixture() {
        invoke("fixture.crash")
    }

    private func makeSupervisor() -> PluginSupervisor {
        // Both ship in Contents/Helpers: the helper sandbox can read its own directory.
        let helpers = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers")
        let spec = PluginLaunchSpec(
            helperURL: helpers.appendingPathComponent("SwiftEditPluginHost"),
            libraryURL: helpers.appendingPathComponent("libSwiftEditPluginFixture.dylib"),
            manifestJSON: Self.manifestJSON
        )
        guard let identifier = DiagnosticPluginID("it.ph.fixture") else { return PluginSupervisor(spec: spec) }
        return PluginSupervisor(spec: spec, observer: PluginDiagnostics(plugin: identifier).observer)
    }

    private func invoke(_ action: String) {
        let supervisor = supervisor
        Task {
            do {
                let params: PluginValue = ["action": .string(action), "text": "Fixture plugin answered."]
                let result = try await supervisor.request("action.invoke", params: params)
                // Leaves a line in the plugin log, for the manual log check.
                _ = try await supervisor.request("action.invoke", params: ["action": "fixture.log"])
                Self.present(result["text"]?.stringValue ?? "Done.")
            } catch let error as PluginSupervisorError {
                Self.present("Fixture plugin failed: \(error).")
            } catch {
                Self.present("Fixture plugin refused the request.")
            }
        }
    }

    private static func present(_ text: String) {
        let alert = NSAlert()
        alert.messageText = text
        alert.runModal()
    }
}

/// `Debug` menu; compiled out of Release builds.
struct FixturePluginDebugMenu: Commands {
    var body: some Commands {
        CommandMenu("Debug") {
            Button("Run Fixture Plugin") { FixturePluginDebugRunner.shared.runFixture() }
            Button("Crash Fixture Plugin") { FixturePluginDebugRunner.shared.crashFixture() }
        }
    }
}
#endif
