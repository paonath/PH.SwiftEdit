import Foundation
import Testing
@testable import SwiftEditCore

@Suite("SnippetVariableAuthoringCodecTests")
struct SnippetVariableAuthoringCodecTests {

    @Test("P1: Converts variables: [] to block list while preserving custom YAML frontmatter keys, comments, and emoji UTF-16 body offsets")
    func p1ConvertsEmptyFlowVariablesPreservingCustomKeysAndUTF16Offset() throws {
        // GIVEN a snippet buffer with custom frontmatter keys, a YAML comment, variables: [], and an emoji-bearing body
        let source = """
        ---
        description: Query SQL 🚀
        # Custom owner metadata
        author: ErgonTeam
        variables: []
        tags: [sql, report]
        ---
        SELECT * FROM 
        """
        let caret = TextRange(location: source.utf16.count, length: 0)

        // WHEN planning guided variable insertion for TableName: text
        let plan = try SnippetVariableAuthoringCodec.planVariableInsertion(
            in: source,
            targetSelection: caret,
            variable: SnippetVariableDefinition(name: "TableName", type: .text)
        )

        // THEN custom keys and comments remain intact, variables: [] becomes a block entry, and {{TableName}} is appended at the shifted cursor
        let expected = """
        ---
        description: Query SQL 🚀
        # Custom owner metadata
        author: ErgonTeam
        variables:
          - TableName: text
        tags: [sql, report]
        ---
        SELECT * FROM {{TableName}}
        """
        #expect(plan.updatedText == expected)
        #expect(plan.caretAfterInsertion == TextRange(location: expected.utf16.count, length: 0))
        #expect(plan.declaredVariables == [SnippetVariableDefinition(name: "TableName", type: .text)])
    }

    @Test("P1b: Appends new variables to existing block list and updates existing variable type in-place without duplicating entries")
    func p1bAppendsNewVariableAndUpdatesExistingVariableWithoutDuplicates() throws {
        // GIVEN a snippet buffer already declaring TableName: text
        let initial = """
        ---
        description: Query SQL
        variables:
          - TableName: text
        ---
        SELECT * FROM {{TableName}} WHERE created_at >= 
        """
        let endCaret = TextRange(location: initial.utf16.count, length: 0)

        // WHEN appending FromDate: date and then reusing TableName with updated type (or same name)
        let afterSecond = try SnippetVariableAuthoringCodec.planVariableInsertion(
            in: initial,
            targetSelection: endCaret,
            variable: SnippetVariableDefinition(name: "FromDate", type: .date)
        )
        let afterReuse = try SnippetVariableAuthoringCodec.planVariableInsertion(
            in: afterSecond.updatedText,
            targetSelection: afterSecond.caretAfterInsertion,
            variable: SnippetVariableDefinition(name: "TableName", type: .text)
        )

        // THEN FromDate is appended once, reusing TableName inserts {{TableName}} without duplicating - TableName:, and extractDeclaredVariables lists 2 unique entries
        let expected = """
        ---
        description: Query SQL
        variables:
          - TableName: text
          - FromDate: date
        ---
        SELECT * FROM {{TableName}} WHERE created_at >= {{FromDate}}{{TableName}}
        """
        #expect(afterReuse.updatedText == expected)
        #expect(afterReuse.declaredVariables == [
            SnippetVariableDefinition(name: "TableName", type: .text),
            SnippetVariableDefinition(name: "FromDate", type: .date),
        ])
        #expect(SnippetVariableAuthoringCodec.extractDeclaredVariables(in: afterReuse.updatedText) == [
            SnippetVariableDefinition(name: "TableName", type: .text),
            SnippetVariableDefinition(name: "FromDate", type: .date),
        ])
    }

    @Test("P1c: Prepends canonical frontmatter when absent, inserts variables block when frontmatter lacks variables key, and honors CRLF/CR line endings", arguments: [
        LineEnding.lf,
        LineEnding.crlf,
        LineEnding.cr,
    ])
    func p1cPrependsMissingFrontmatterOrMissingVariablesKeyAndHonorsLineEnding(lineEnding: LineEnding) throws {
        // GIVEN a bare Markdown body without frontmatter and a frontmatter buffer lacking the variables key
        let bare = lineEnding.apply(toCanonicalLF: "SELECT ")
        let noVarsFrontmatter = lineEnding.apply(toCanonicalLF: "---\ndescription: Solo descrizione\n---\nWHERE active = ")

        // WHEN inserting guided variables into each buffer
        let barePlan = try SnippetVariableAuthoringCodec.planVariableInsertion(
            in: bare,
            targetSelection: TextRange(location: bare.utf16.count, length: 0),
            variable: SnippetVariableDefinition(name: "Cols", type: .text),
            lineEnding: lineEnding
        )
        let noVarsPlan = try SnippetVariableAuthoringCodec.planVariableInsertion(
            in: noVarsFrontmatter,
            targetSelection: TextRange(location: noVarsFrontmatter.utf16.count, length: 0),
            variable: SnippetVariableDefinition(name: "IsActive", type: .bool),
            lineEnding: lineEnding
        )

        // THEN canonical frontmatter is created or augmented with the requested line ending
        let expectedBare = lineEnding.apply(
            toCanonicalLF: "---\ndescription: \"\"\nvariables:\n  - Cols: text\n---\nSELECT {{Cols}}"
        )
        let expectedNoVars = lineEnding.apply(
            toCanonicalLF: "---\ndescription: Solo descrizione\nvariables:\n  - IsActive: bool\n---\nWHERE active = {{IsActive}}"
        )
        #expect(barePlan.updatedText == expectedBare)
        #expect(noVarsPlan.updatedText == expectedNoVars)
    }

    @Test("P1d [Security]: Caret positioned inside YAML frontmatter lines redirects {{Var}} safely to Markdown body start without corrupting YAML")
    func p1dCaretInsideFrontmatterRedirectsPlaceholderToBodyStart() throws {
        // GIVEN a snippet buffer where the user's cursor sits on line 2 inside the YAML frontmatter header
        let source = "---\ndescription: Test\nvariables: []\n---\nCorpo"
        let insideFrontmatterCaret = TextRange(location: 10, length: 0)

        // WHEN planning guided variable insertion for Stamp: datetime
        let plan = try SnippetVariableAuthoringCodec.planVariableInsertion(
            in: source,
            targetSelection: insideFrontmatterCaret,
            variable: SnippetVariableDefinition(name: "Stamp", type: .datetime)
        )

        // THEN YAML frontmatter stays valid and {{Stamp}} is placed at the start of the Markdown body right after ---
        let expected = "---\ndescription: Test\nvariables:\n  - Stamp: datetime\n---\n{{Stamp}}Corpo"
        #expect(plan.updatedText == expected)
    }

    @Test("P1e [Security]: Preserves trailing YAML comment on in-place variable update and aligns mid-surrogate UTF-16 cursor safely")
    func p1ePreservesTrailingCommentOnVariableUpdateAndAlignsMidSurrogateOffset() throws {
        // GIVEN a snippet with a trailing YAML comment on a variable item and an emoji at body offset 0
        let source = "---\ndescription: Emoji\nvariables:\n  - TableName: text # target table\n---\n🚀SELECT"
        let bodyStart = "---\ndescription: Emoji\nvariables:\n  - TableName: text # target table\n---\n".utf16.count
        let midEmojiCaret = TextRange(location: bodyStart + 1, length: 0)

        // WHEN updating TableName type to .date with a mid-surrogate UTF-16 offset
        let plan = try SnippetVariableAuthoringCodec.planVariableInsertion(
            in: source,
            targetSelection: midEmojiCaret,
            variable: SnippetVariableDefinition(name: "TableName", type: .date)
        )

        // THEN the trailing YAML comment is preserved and the emoji is not split into replacement characters
        let expected = "---\ndescription: Emoji\nvariables:\n  - TableName: date # target table\n---\n{{TableName}}🚀SELECT"
        #expect(plan.updatedText == expected)
    }

    @Test("P8: ElementContextualActionCatalog exposes Insert Variable Here exclusively when canInsertSnippetVariable is true")
    func p8ElementContextualCatalogGatesInsertVariableAction() {
        // GIVEN ElementContextualActionCatalog evaluated with canInsertSnippetVariable == false vs true
        let outsideSnippetsGroups = ElementContextualActionCatalog.groups(
            hasSelection: false,
            canManageSnippets: true,
            canInsertSnippetVariable: false
        )
        let insideSnippetsGroups = ElementContextualActionCatalog.groups(
            hasSelection: false,
            canManageSnippets: true,
            canInsertSnippetVariable: true
        )

        // THEN Insert Variable Here appears exclusively when canInsertSnippetVariable is true
        let outsideActions = outsideSnippetsGroups.flatMap(\.actions)
        let insideActions = insideSnippetsGroups.flatMap(\.actions)
        #expect(outsideActions.contains { $0.kind == .insertSnippetVariable } == false)
        #expect(insideActions.contains { $0.kind == .insertSnippetVariable } == true)
        #expect(insideActions.contains { $0.kind == .newSnippet } == true)
    }

    @Test("N1 [Security]: Rejects empty, overlong, or YAML-injection variable identifiers fail-closed", arguments: [
        "",
        "   ",
        "123StartsWithDigit",
        "bad: key",
        "bad\n---\ninjected: true",
        "space name",
        "{{Braced}}",
        String(repeating: "A", count: 65),
    ])
    func n1RejectsInvalidOrInjectionVariableIdentifiers(invalidName: String) {
        // GIVEN an open snippet buffer and a malformed or injection-crafted variable identifier
        let source = "---\ndescription: Safe\nvariables: []\n---\nBody"

        // WHEN planning variable insertion
        // THEN DomainError is thrown fail-closed
        #expect(throws: DomainError.self) {
            _ = try SnippetVariableAuthoringCodec.planVariableInsertion(
                in: source,
                targetSelection: TextRange(location: source.utf16.count, length: 0),
                variable: SnippetVariableDefinition(name: invalidName, type: .text)
            )
        }
    }

    @Test("N1b [Security]: Rejects adding a 129th distinct variable beyond maxVariables == 128 while allowing reuse of existing variable")
    func n1bRejectsExceedingMaxVariablesCeiling() throws {
        // GIVEN a snippet buffer already declaring 128 variables
        let existingVars = (1...SnippetTemplateCodec.maxVariables).map {
            SnippetVariableDefinition(name: "Var\($0)", type: .text)
        }
        let source = try SnippetTemplateCodec.serialize(description: "Cap", variables: existingVars, body: "Body ")

        // WHEN reusing an existing variable vs adding a 129th variable
        let reused = try SnippetVariableAuthoringCodec.planVariableInsertion(
            in: source,
            targetSelection: TextRange(location: source.utf16.count, length: 0),
            variable: SnippetVariableDefinition(name: "Var1", type: .text)
        )

        // THEN reusing Var1 succeeds while a 129th distinct variable throws DomainError
        #expect(reused.updatedText.hasSuffix("Body {{Var1}}"))
        #expect(throws: DomainError.self) {
            _ = try SnippetVariableAuthoringCodec.planVariableInsertion(
                in: source,
                targetSelection: TextRange(location: source.utf16.count, length: 0),
                variable: SnippetVariableDefinition(name: "Var129", type: .text)
            )
        }
    }
}
