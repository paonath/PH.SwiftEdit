import Foundation
import Testing
@testable import SwiftEditCore
@testable import SwiftEditUI

@MainActor
@Suite("SnippetAdversarialRegressionTests")
struct SnippetAdversarialRegressionTests {

    private static func makeModel() throws -> (model: SwiftEditWorkbenchModel, rootDir: URL, snippetsDir: URL) {
        let rootDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("SwiftEditAdversarial-\(UUID().uuidString)", isDirectory: true)
        let snippetsDir = rootDir.appendingPathComponent("snippets", isDirectory: true)
        try FileManager.default.createDirectory(at: snippetsDir, withIntermediateDirectories: true)
        let suiteName = "it.ph.SwiftEdit.Adversarial.\(UUID().uuidString)"
        let model = SwiftEditWorkbenchModel(
            preferencesSuiteName: suiteName,
            recentFilesSuiteName: suiteName + ".recent",
            recoveryDirectoryURL: rootDir.appendingPathComponent("recovery", isDirectory: true),
            snippetsDirectoryURL: snippetsDir,
            systemDarkDetector: { true }
        )
        return (model, rootDir, snippetsDir)
    }

    @Test("ADV-01: a column-0 YAML variables sequence is parsed")
    func zeroIndentVariablesAreParsed() throws {
        let raw = "---\ndescription: d\nvariables:\n- Name: text\n- When: date\n---\nHi {{Name}}"
        let doc = try SnippetTemplateCodec.parseDocument(from: raw, filename: "a.md")
        #expect(doc.variables.map(\.name) == ["Name", "When"])
        #expect(SnippetVariableAuthoringCodec.extractDeclaredVariables(in: raw).map(\.name) == ["Name", "When"])
    }

    @Test("ADV-02: inserting a variable keeps the existing sequence indentation")
    func insertionKeepsIndentation() throws {
        for indent in ["", "    "] {
            let raw = "---\nvariables:\n\(indent)- Name: text\ntitle: t\n---\nBody"
            let plan = try SnippetVariableAuthoringCodec.planVariableInsertion(
                in: raw,
                targetSelection: SwiftEditCore.TextRange(location: raw.utf16.count, length: 0),
                variable: SnippetVariableDefinition(name: "Other", type: .bool)
            )
            #expect(plan.updatedText == "---\nvariables:\n\(indent)- Name: text\n\(indent)- Other: bool\ntitle: t\n---\nBody{{Other}}")
        }
    }

    @Test("ADV-03: a snippet larger than the header scan window stays listed when a multibyte scalar straddles the cut")
    func multibyteAtHeaderBoundary() throws {
        let rootDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("SwiftEditAdversarialStore-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: rootDir) }
        let store = SnippetLibraryStore(snippetsDirectoryURL: rootDir.appendingPathComponent("snippets", isDirectory: true))
        let header = "---\ndescription: big\nvariables: []\n---\n"
        for offset in 1...3 {
            let padding = String(repeating: "a", count: SnippetLibraryStore.headerScanBytes - header.utf8.count - offset)
            try store.saveSnippet(
                name: "big \(offset)",
                description: "big",
                variables: [],
                body: padding + "😀 tail",
                allowOverwrite: false
            )
        }
        #expect(store.loadCache().map(\.name) == ["big 1", "big 2", "big 3"])
    }

    @Test("ADV-04: stepping the seconds of a datetime field never moves the minute")
    func secondsStepperKeepsMinute() {
        var field = SnippetVariableInputField(
            definition: SnippetVariableDefinition(name: "At", type: .datetime),
            dateValue: Date(timeIntervalSinceReferenceDate: 90)
        )
        let calendar = Calendar(identifier: .gregorian)
        let minute = calendar.component(.minute, from: field.dateValue)
        field.setSeconds(29, calendar: calendar)
        #expect(calendar.component(.second, from: field.dateValue) == 29)
        #expect(calendar.component(.minute, from: field.dateValue) == minute)
    }

    @Test("ADV-05: a snippet prompt never inserts into a tab other than the one it was opened on")
    func promptIsBoundToItsDocument() throws {
        let (model, rootDir, snippetsDir) = try Self.makeModel()
        defer { try? FileManager.default.removeItem(at: rootDir) }
        try "---\nvariables:\n  - Name: text\n---\nHi {{Name}}".write(
            to: snippetsDir.appendingPathComponent("greet.md"), atomically: true, encoding: .utf8
        )
        let other = rootDir.appendingPathComponent("other.txt")
        try "untouched".write(to: other, atomically: true, encoding: .utf8)
        model.newUntitledTab()
        #expect(model.insertSnippetHere(named: "greet"))
        model.openFile(at: other, withinScope: rootDir)

        #expect(!model.confirmInsertSnippetVariables())
        #expect(model.activeDocumentSession?.text == "untouched")
    }

    @Test("ADV-06: Snippet Manager dismissal also drops its inline New Snippet prompt")
    func dismissingManagerDropsInlinePrompt() throws {
        let (model, rootDir, _) = try Self.makeModel()
        defer { try? FileManager.default.removeItem(at: rootDir) }
        model.presentSnippetManager()
        model.presentNewSnippetPrompt()
        model.dismissSnippetManager()
        #expect(!model.isNewSnippetPromptPresented)
    }

    @Test("ADV-07: Add Variable never proposes a name already in use")
    func newVariableNameIsUnique() {
        var wizard = SaveAsSnippetWizardState(variables: [SnippetVariableDefinition(name: "Var2", type: .text)])
        wizard.appendNewVariable()
        wizard.appendNewVariable()
        #expect(Set(wizard.variables.map(\.name)).count == 3)
    }
}

extension SnippetAdversarialRegressionTests {
    @Test("ADV-08: Save as Snippet keeps a leading --- block that is content of a non-Markdown file")
    func saveAsKeepsYAMLDocumentContent() throws {
        let (model, rootDir, _) = try Self.makeModel()
        defer { try? FileManager.default.removeItem(at: rootDir) }
        let yaml = "---\nfirst: 1\n---\nsecond: 2\n"
        let file = rootDir.appendingPathComponent("multi.yaml")
        try yaml.write(to: file, atomically: true, encoding: .utf8)
        model.openFile(at: file, withinScope: rootDir)

        #expect(model.presentSaveAsSnippet())
        #expect(model.snippetController.saveWizardState?.templateBody == yaml)
    }
}

extension SnippetAdversarialRegressionTests {
    @Test("ADV-09: inserting a variable never discards a non-empty inline variables value")
    func inlineVariablesAreNotDiscarded() throws {
        let variable = SnippetVariableDefinition(name: "New", type: .text)
        let caret = SwiftEditCore.TextRange(location: 0, length: 0)
        #expect(throws: DomainError.self) {
            _ = try SnippetVariableAuthoringCodec.planVariableInsertion(
                in: "---\nvariables: [Name: text]\n---\n", targetSelection: caret, variable: variable
            )
        }
        let plan = try SnippetVariableAuthoringCodec.planVariableInsertion(
            in: "---\nvariables: [] # keep\n---\n", targetSelection: caret, variable: variable
        )
        #expect(plan.updatedText == "---\nvariables: # keep\n  - New: text\n---\n{{New}}")
    }
}
