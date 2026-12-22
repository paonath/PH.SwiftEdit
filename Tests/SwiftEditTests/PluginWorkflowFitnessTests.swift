import Foundation
import Testing

/// Text checks on the plugin workflows and on the app release trigger (change 049 REQ-006, `SEC-005`, `TEST-008`).
enum PluginWorkflowPolicy {
    static let signingSecret = "secrets.PLUGIN_CATALOG_SIGNING_KEY"

    static func trimmedLines(_ yaml: String) -> [String] {
        yaml.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.hasPrefix("#") }
    }

    /// Plugin tags only, tag/manifest check before upload, signing key only as a step environment value.
    static func pluginsReleaseViolations(_ yaml: String) -> [String] {
        let lines = trimmedLines(yaml)
        let checks: [(Bool, String)] = [
            (lines.contains("- \"plugin/**\""), "must trigger on plugin/** tags"),
            (!lines.contains { $0.hasPrefix("pull_request") }, "must not run on pull requests, which could reach the signing secret"),
            (lines.contains { $0.contains("--expect-id") } && lines.contains { $0.contains("--expect-version") },
             "must package with --expect-id and --expect-version so the tag matches the manifest"),
            (lines.filter { $0.contains(signingSecret) }.allSatisfy { $0.hasPrefix("PLUGIN_CATALOG_SIGNING_KEY: ${{") },
             "must pass the signing key only as a step env value"),
            (lines.contains("group: plugins-catalog"), "must serialise catalog updates"),
        ]
        return checks.filter { !$0.0 }.map { "plugins-release.yml: \($0.1)" }
    }

    static func appReleaseViolations(_ yaml: String) -> [String] {
        let lines = trimmedLines(yaml)
        let tagIndex = lines.firstIndex(of: "tags:") ?? lines.endIndex
        let patterns = lines[tagIndex...].dropFirst().prefix { $0.hasPrefix("- ") }
        return Array(patterns) == ["- \"v*\""] ? [] : ["release.yml: must trigger only on v* tags"]
    }

    static func pluginsTestViolations(_ yaml: String) -> [String] {
        let lines = trimmedLines(yaml)
        let checks: [(Bool, String)] = [
            (lines.contains("- \"Plugins/**\""), "must be filtered on Plugins/** paths"),
            (lines.contains("run: swift test --package-path Plugins/SDK"), "must test Plugins/SDK"),
            (lines.contains("run: swift test --package-path Plugins/Template"), "must test Plugins/Template"),
            (lines.contains("contents: read"), "must keep contents: read"),
        ]
        return checks.filter { !$0.0 }.map { "plugins-test.yml: \($0.1)" }
    }
}

@Suite("PluginWorkflowFitnessTests")
struct PluginWorkflowFitnessTests {
    @Test("P7: plugin tags release plugins only, app tags are v*, plugin tests are path-filtered")
    func p7LiveWorkflows() throws {
        // GIVEN the workflow files
        let pluginsRelease = try WorkflowTestPolicy.yaml(named: "plugins-release.yml")
        let pluginsTest = try WorkflowTestPolicy.yaml(named: "plugins-test.yml")
        let release = try WorkflowTestPolicy.yaml(named: "release.yml")
        let test = try WorkflowTestPolicy.yaml(named: "test.yml")

        // WHEN the policy reads them
        let violations = PluginWorkflowPolicy.pluginsReleaseViolations(pluginsRelease)
            + PluginWorkflowPolicy.pluginsTestViolations(pluginsTest)
            + PluginWorkflowPolicy.appReleaseViolations(release)

        // THEN nothing is reported and the root cache key follows SDK sources
        #expect(violations.isEmpty, "\(violations)")
        #expect(test.contains("'Plugins/SDK/**'"))
    }

    @Test("N7 [Security]: a signing key in a run line, a missing tag check or a pull_request trigger is reported")
    func n7UnsafePluginsRelease() {
        // GIVEN three unsafe variants of plugins-release.yml
        let base = """
        on:
          push:
            tags:
              - "plugin/**"
        concurrency:
          group: plugins-catalog
        steps:
              - run: Plugins/Scripts/package-plugin.sh "$DIR" --expect-id "$ID" --expect-version "$VERSION"
              - env:
                  PLUGIN_CATALOG_SIGNING_KEY: ${{ secrets.PLUGIN_CATALOG_SIGNING_KEY }}
        """
        let keyInRun = base + "\n      - run: echo ${{ secrets.PLUGIN_CATALOG_SIGNING_KEY }} | tool"
        let noCheck = base.replacingOccurrences(of: " --expect-id \"$ID\" --expect-version \"$VERSION\"", with: "")
        let onPR = base.replacingOccurrences(of: "on:\n", with: "on:\n  pull_request:\n")

        // WHEN the policy reads them
        let safe = PluginWorkflowPolicy.pluginsReleaseViolations(base)
        let first = PluginWorkflowPolicy.pluginsReleaseViolations(keyInRun)
        let second = PluginWorkflowPolicy.pluginsReleaseViolations(noCheck)
        let third = PluginWorkflowPolicy.pluginsReleaseViolations(onPR)

        // THEN only the unsafe variants are reported, each naming the workflow and the rule
        #expect(safe.isEmpty, "\(safe)")
        #expect(first == ["plugins-release.yml: must pass the signing key only as a step env value"])
        #expect(second.count == 1 && second[0].contains("--expect-id"))
        #expect(third.count == 1 && third[0].contains("pull requests"))
    }

    @Test("N7 [Security]: an app release on every tag is reported")
    func n7AppReleaseOnAllTags() {
        let all = "on:\n  push:\n    tags:\n      - \"*\"\npermissions:\n"
        let both = "on:\n  push:\n    tags:\n      - \"v*\"\n      - \"plugin/**\"\n"
        let good = "on:\n  push:\n    tags:\n      - \"v*\"\npermissions:\n"

        #expect(PluginWorkflowPolicy.appReleaseViolations(all) == ["release.yml: must trigger only on v* tags"])
        #expect(PluginWorkflowPolicy.appReleaseViolations(both).count == 1)
        #expect(PluginWorkflowPolicy.appReleaseViolations(good).isEmpty)
    }
}
