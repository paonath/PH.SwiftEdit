import Foundation
import Testing
@testable import SwiftEditCore

@Suite("SnippetTemplateCodecTests")
struct SnippetTemplateCodecTests {

    @Test(
        "P1: nameFromFilename and filenameFromName derive human names and kebab-case .md filenames bi-directionally",
        arguments: [
            ("note-della-spesa.md", "note della spesa", "note-della-spesa.md"),
            ("verbale-riunione-cliente.MD", "verbale riunione cliente", "verbale-riunione-cliente.md"),
            ("anagrafica.md", "anagrafica", "anagrafica.md"),
        ]
    )
    func p1FilenameAndNameDerivation(filename: String, expectedName: String, expectedRoundTripFile: String) throws {
        let derivedName = try SnippetTemplateCodec.nameFromFilename(filename)
        let derivedFile = try SnippetTemplateCodec.filenameFromName("  \(derivedName)  ")

        #expect(derivedName == expectedName)
        #expect(derivedFile == expectedRoundTripFile)
    }

    @Test(
        "P1b: parseDocument and serialize round-trip description, case-insensitive variable types, custom frontmatter search text, and body",
        arguments: [LineEnding.lf, LineEnding.crlf, LineEnding.cr]
    )
    func p1bFrontmatterAndTypedVariablesRoundTrip(lineEnding: LineEnding) throws {
        let rawLF = """
        ---
        description: "Template anagrafica: spese e date"
        author: ErgonTeam
        tags: [hr, onboarding]
        variables:
          - DateOfBirth: Date
          - Name: text
          - CreatedAt: DATETIME
          - IsActive: Bool
        ---
        Data di Nascita: {{DateOfBirth}};
        Nome della Persona {{Name}};
        """
        let raw = lineEnding.apply(toCanonicalLF: rawLF)

        let doc = try SnippetTemplateCodec.parseDocument(from: raw, filename: "note-della-spesa.md")
        let header = try SnippetTemplateCodec.parseHeader(from: raw, filename: "note-della-spesa.md")
        let stripped = SnippetTemplateCodec.stripLeadingFrontmatter(from: raw)
        let serialized = try SnippetTemplateCodec.serialize(
            description: doc.description,
            variables: doc.variables,
            body: doc.body,
            lineEnding: .lf
        )
        let reparsed = try SnippetTemplateCodec.parseDocument(from: serialized, filename: "note-della-spesa.md")

        #expect(doc.name == "note della spesa")
        #expect(header.name == "note della spesa")
        #expect(header.description == "Template anagrafica: spese e date")
        #expect(doc.description == "Template anagrafica: spese e date")
        #expect(doc.variables == [
            SnippetVariableDefinition(name: "DateOfBirth", type: .date),
            SnippetVariableDefinition(name: "Name", type: .text),
            SnippetVariableDefinition(name: "CreatedAt", type: .datetime),
            SnippetVariableDefinition(name: "IsActive", type: .bool),
        ])
        #expect(doc.body == "Data di Nascita: {{DateOfBirth}};\nNome della Persona {{Name}};")
        #expect(stripped == doc.body)
        #expect(doc.frontmatterSearchText.contains("ErgonTeam"))
        #expect(doc.frontmatterSearchText.contains("onboarding"))
        #expect(doc.frontmatterSearchText.contains("DateOfBirth"))
        #expect(serialized.contains("  - DateOfBirth: date\n"))
        #expect(serialized.contains("  - CreatedAt: datetime\n"))
        #expect(serialized.contains("  - IsActive: bool\n"))
        #expect(reparsed.variables == doc.variables)
        #expect(reparsed.body == doc.body)
    }

    @Test("P1c: External third-party .md file without frontmatter parses empty metadata and full body")
    func p1cFrontmatterlessExternalFileLoadsGracefully() throws {
        let external = "# Appunti veloci\nRiga {{Topic}}"

        let doc = try SnippetTemplateCodec.parseDocument(from: external, filename: "appunti-veloci.md")

        #expect(doc.name == "appunti veloci")
        #expect(doc.description == "")
        #expect(doc.variables.isEmpty)
        #expect(doc.body == external)
    }

    @Test(
        "N1 [Security]: filenameFromName and nameFromFilename reject path traversal, slashes, dotfiles, non-.md files, and blank names",
        arguments: [
            "../passwd",
            "..\\passwd",
            "sub/note",
            "sub\\note",
            ".hidden",
            "   ",
            "",
            "bad\u{0000}name",
            "bad\nname",
            "note:spesa",
            "note\u{202E}evil",
        ]
    )
    func n1RejectsTraversalDotfileAndControlNames(maliciousName: String) {
        #expect(throws: DomainError.self) {
            _ = try SnippetTemplateCodec.filenameFromName(maliciousName)
        }
    }

    @Test(
        "N1b [Security]: nameFromFilename rejects non-.md, traversal, and dotfile filenames",
        arguments: [
            "../escape.md",
            ".secret.md",
            "notes.txt",
            ".md",
            "dir/file.md",
        ]
    )
    func n1bRejectsInvalidSnippetFilenames(invalidFilename: String) {
        #expect(throws: DomainError.self) {
            _ = try SnippetTemplateCodec.nameFromFilename(invalidFilename)
        }
    }

    @Test("N1c [Security]: serialize neutralizes YAML frontmatter delimiter injection and rejects invalid or duplicate variable names")
    func n1cNeutralizesYAMLInjectionAndRejectsInvalidVariables() throws {
        let hostileDescription = "Line 1\n---\ninjected: true\nvariables:\n  - Pwn: text"
        let serialized = try SnippetTemplateCodec.serialize(
            description: hostileDescription,
            variables: [SnippetVariableDefinition(name: "Safe_Var-1", type: .text)],
            body: "Hello {{Safe_Var-1}}"
        )
        let reparsed = try SnippetTemplateCodec.parseDocument(from: serialized, filename: "safe-note.md")

        #expect(reparsed.description == hostileDescription)
        #expect(reparsed.variables == [SnippetVariableDefinition(name: "Safe_Var-1", type: .text)])
        #expect(reparsed.body == "Hello {{Safe_Var-1}}")
        #expect(throws: DomainError.self) {
            _ = try SnippetTemplateCodec.serialize(
                description: "ok",
                variables: [SnippetVariableDefinition(name: "bad:key", type: .text)],
                body: "x"
            )
        }
        #expect(throws: DomainError.self) {
            _ = try SnippetTemplateCodec.serialize(
                description: "ok",
                variables: [
                    SnippetVariableDefinition(name: "Dup", type: .text),
                    SnippetVariableDefinition(name: "Dup", type: .date),
                ],
                body: "x"
            )
        }
        #expect(SnippetVariableType.parse("float") == nil)
    }

    @Test("P2: detectBodyPlaceholders discovers unique {{var}} tokens in first-seen source order")
    func p2DetectBodyPlaceholdersPreservesUniqueOrder() {
        let body = "Data: {{DateOfBirth}}; Nome: {{Name}}; Ripetuto: {{DateOfBirth}}; Extra: {{{Wrapped_1}}}; Ignora: {{bad:key}} {{}}"

        let detected = SnippetTemplateCodec.detectBodyPlaceholders(in: body)

        #expect(detected == ["DateOfBirth", "Name", "Wrapped_1"])
    }

    @Test("P2b: renderBody formats text, date (YYYY-MM-DD), datetime (YYYY-MM-DD HH:mm:ss), and bool, honoring removeEmptyVariables without mutating SnippetDocument")
    func p2bRenderBodyFormatsTypedVariablesAndRemoveEmptyPolicy() throws {
        let utc = try #require(TimeZone(secondsFromGMT: 0))
        // 1990-05-14 00:00:00 UTC = 642643200; 2026-12-11 14:35:09 UTC = 1797000000-ish -> construct exact Calendar date
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = utc
        let birthDate = try #require(cal.date(from: DateComponents(year: 1990, month: 5, day: 14, hour: 9, minute: 0, second: 0)))
        let stampDate = try #require(cal.date(from: DateComponents(year: 2026, month: 12, day: 11, hour: 14, minute: 35, second: 9)))

        let definitions: [SnippetVariableDefinition] = [
            SnippetVariableDefinition(name: "DateOfBirth", type: .date),
            SnippetVariableDefinition(name: "Name", type: .text),
            SnippetVariableDefinition(name: "Stamp", type: .datetime),
            SnippetVariableDefinition(name: "Active", type: .bool),
            SnippetVariableDefinition(name: "Archived", type: .bool),
            SnippetVariableDefinition(name: "OptionalDate", type: .date),
            SnippetVariableDefinition(name: "X", type: .text),
        ]
        let originalBody = "Data di Nascita: {{DateOfBirth}};\nNome della Persona {{Name}};\nTimestamp: {{Stamp}};\nAttivo: {{Active}}/{{Archived}};\nOpzionale: {{OptionalDate}};{{X}}"
        let doc = SnippetDocument(name: "anagrafica", description: "Test", variables: definitions, body: originalBody)
        let values: [String: SnippetVariableValue] = [
            "DateOfBirth": .date(birthDate),
            "Name": .text(""),
            "Stamp": .datetime(stampDate),
            "Active": .bool(true),
            "Archived": .bool(false),
            "OptionalDate": .empty,
            "X": .text("END"),
        ]

        let renderedRemovingEmpty = SnippetTemplateCodec.renderBody(
            doc.body,
            definitions: doc.variables,
            values: values,
            removeEmptyVariables: true,
            timeZone: utc
        )
        let renderedKeepingEmpty = SnippetTemplateCodec.renderBody(
            doc.body,
            definitions: doc.variables,
            values: values,
            removeEmptyVariables: false,
            timeZone: utc
        )

        #expect(renderedRemovingEmpty == "Data di Nascita: 1990-05-14;\nNome della Persona ;\nTimestamp: 2026-12-11 14:35:09;\nAttivo: true/false;\nOpzionale: ;END")
        #expect(renderedKeepingEmpty == "Data di Nascita: 1990-05-14;\nNome della Persona {{Name}};\nTimestamp: 2026-12-11 14:35:09;\nAttivo: true/false;\nOpzionale: {{OptionalDate}};END")
        #expect(doc.body == originalBody)
    }

    @Test("N2 [Security]: renderBody performs single-pass non-recursive substitution and preserves undeclared or malformed tokens")
    func n2SinglePassPreventsRecursiveExpansionAndPreservesMalformedTokens() {
        let definitions: [SnippetVariableDefinition] = [
            SnippetVariableDefinition(name: "First", type: .text),
            SnippetVariableDefinition(name: "Second", type: .text),
        ]
        let body = "A={{First}}; B={{Second}}; Triple={{{First}}}; Unknown={{Undeclared}}; Broken={{Half {{Second}} tail {{Unclosed"
        let values: [String: SnippetVariableValue] = [
            "First": .text("{{Second}}"),
            "Second": .text("SECRET"),
        ]

        let rendered = SnippetTemplateCodec.renderBody(
            body,
            definitions: definitions,
            values: values,
            removeEmptyVariables: true
        )

        #expect(rendered == "A={{Second}}; B=SECRET; Triple={{{Second}}}; Unknown={{Undeclared}}; Broken={{Half SECRET tail {{Unclosed")
    }
}
