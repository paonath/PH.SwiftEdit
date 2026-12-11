import Foundation

/// Planned single-revision frontmatter registration and `{{<var-name>}}` body insertion for guided snippet authoring (`REQ-008`, `BC-001`, `AR-008`).
public struct SnippetVariableInsertionPlan: Equatable, Sendable {
    /// Complete document text after surgical YAML frontmatter registration and `{{<var-name>}}` insertion.
    public let updatedText: String
    /// Single `TextEdit` applying the combined frontmatter + body transformation in one `BufferRevision`.
    public let edit: TextEdit
    /// Caret position immediately following the inserted `{{<var-name>}}` placeholder in `updatedText`.
    public let caretAfterInsertion: TextRange
    /// Ordered unique variables declared in the resulting YAML frontmatter `variables:` block.
    public let declaredVariables: [SnippetVariableDefinition]

    public init(
        updatedText: String,
        edit: TextEdit,
        caretAfterInsertion: TextRange,
        declaredVariables: [SnippetVariableDefinition]
    ) {
        self.updatedText = updatedText
        self.edit = edit
        self.caretAfterInsertion = caretAfterInsertion
        self.declaredVariables = declaredVariables
    }
}

/// Pure-`Foundation` surgical YAML frontmatter `variables:` mutator and `{{<var-name>}}` caret insertion planner (`REQ-008`, `BC-001`, `SEC-012`).
///
/// Preserves all custom top-level YAML keys, inline/block comments, and line endings while registering or updating
/// `- <VarName>: <type>` and inserting `{{<VarName>}}` at a scalar-aligned target body selection (redirecting
/// frontmatter-interior carets safely to the Markdown body start so `{...}` tokens never corrupt YAML headers).
public enum SnippetVariableAuthoringCodec: Sendable {

    /// Parses ordered unique variable definitions declared in `rawText`'s line-1 YAML frontmatter without allocating the body.
    public static func extractDeclaredVariables(in rawText: String) -> [SnippetVariableDefinition] {
        let normalized = LineEnding.normalizeToLF(rawText)
        guard let located = locateClosedFrontmatter(in: normalized) else { return [] }
        return scanVariablesSection(in: located.lines, closingLine: located.closingLine).declared.map(\.definition)
    }

    /// Computes a single-revision `SnippetVariableInsertionPlan` registering `variable` in line-1 YAML frontmatter and inserting `{{<name>}}` at `targetSelection`.
    /// - Throws: `DomainError.invalidItemName` when `variable.name` violates `^[A-Za-z_][A-Za-z0-9_-]{0,63}$` (`CWE-74`) or exceeds `maxVariables` (`128`, `CWE-400`).
    public static func planVariableInsertion(
        in rawText: String,
        targetSelection: TextRange,
        variable: SnippetVariableDefinition,
        lineEnding: LineEnding = .lf
    ) throws -> SnippetVariableInsertionPlan {
        guard SnippetTemplateCodec.isValidVariableName(variable.name) else {
            throw DomainError.invalidItemName(variable.name)
        }
        let normalizedLF = LineEnding.normalizeToLF(rawText)
        let lfSelection = mapRawRangeToNormalizedLF(targetSelection, in: rawText, normalizedCount: normalizedLF.utf16.count)
        let placeholder = "{{\(variable.name)}}"

        let transformed = try transformNormalizedBuffer(
            normalizedLF: normalizedLF,
            lfSelection: lfSelection,
            variable: variable,
            placeholder: placeholder
        )
        let wireUpdated = lineEnding.apply(toCanonicalLF: transformed.updatedLF)
        let wireCaret = mapNormalizedLFOffsetToWire(transformed.caretLF, in: transformed.updatedLF, lineEnding: lineEnding)
        return SnippetVariableInsertionPlan(
            updatedText: wireUpdated,
            edit: TextEdit(range: TextRange(location: 0, length: rawText.utf16.count), replacement: wireUpdated),
            caretAfterInsertion: TextRange(location: wireCaret, length: 0),
            declaredVariables: transformed.declaredVariables
        )
    }
}

private extension SnippetVariableAuthoringCodec {
    struct LocatedFrontmatter {
        let lines: [String]
        let closingLine: Int
        let bodyStartUTF16: Int
    }

    struct DeclaredVariableLine {
        let definition: SnippetVariableDefinition
        let lineIndex: Int
        let trailingComment: String?
    }

    struct ScannedVariablesBlock {
        var variablesKeyLine: Int?
        var variablesKeyHasInlineValue: Bool = false
        var variablesInlineValue = ""
        var variablesKeyComment: String?
        var lastInsertionLine: Int?
        var declared: [DeclaredVariableLine] = []
    }

    struct NormalizedTransformResult {
        let updatedLF: String
        let caretLF: Int
        let declaredVariables: [SnippetVariableDefinition]
    }

    static func locateClosedFrontmatter(in normalizedLF: String) -> LocatedFrontmatter? {
        guard let index = FrontmatterLocator.prefixIndex(of: normalizedLF),
              index.lineCount > 1,
              FrontmatterLocator.opensWithDelimiter(index),
              index.frontmatterLineCount >= 2 else {
            return nil
        }
        let closingLine = index.frontmatterLineCount - 1
        let bodyStart = index.frontmatterLineCount < index.lineStarts.count
            ? index.lineStarts[index.frontmatterLineCount]
            : normalizedLF.utf16.count
        var lines: [String] = []
        lines.reserveCapacity(closingLine + 1)
        for lineIdx in 0...closingLine {
            lines.append(String(decoding: index.lineSlice(lineIdx), as: UTF16.self))
        }
        return LocatedFrontmatter(lines: lines, closingLine: closingLine, bodyStartUTF16: bodyStart)
    }

    static func transformNormalizedBuffer(
        normalizedLF: String,
        lfSelection: TextRange,
        variable: SnippetVariableDefinition,
        placeholder: String
    ) throws -> NormalizedTransformResult {
        guard let located = locateClosedFrontmatter(in: normalizedLF) else {
            let prependedFM = "---\ndescription: \"\"\nvariables:\n  - \(variable.name): \(variable.type.rawValue)\n---\n"
            let replaced = replaceScalarAlignedUTF16Range(in: normalizedLF, range: lfSelection, with: placeholder)
            let updatedLF = prependedFM + replaced.text
            let caretLF = prependedFM.utf16.count + replaced.alignedStartUTF16 + placeholder.utf16.count
            return NormalizedTransformResult(updatedLF: updatedLF, caretLF: caretLF, declaredVariables: [variable])
        }

        let mutatedFM = try mutateExistingFrontmatter(located: located, variable: variable)
        let originalBody = sliceUTF16Suffix(of: normalizedLF, fromUTF16Offset: located.bodyStartUTF16)
        let bodyRange = resolveBodySelection(
            lfSelection: lfSelection,
            bodyStartUTF16: located.bodyStartUTF16,
            bodyUTF16Count: originalBody.utf16.count
        )
        let replaced = replaceScalarAlignedUTF16Range(in: originalBody, range: bodyRange, with: placeholder)
        let updatedLF = mutatedFM.frontmatterLF + replaced.text
        let caretLF = mutatedFM.frontmatterLF.utf16.count + replaced.alignedStartUTF16 + placeholder.utf16.count
        return NormalizedTransformResult(
            updatedLF: updatedLF,
            caretLF: caretLF,
            declaredVariables: mutatedFM.declaredVariables
        )
    }

    static func mutateExistingFrontmatter(
        located: LocatedFrontmatter,
        variable: SnippetVariableDefinition
    ) throws -> (frontmatterLF: String, declaredVariables: [SnippetVariableDefinition]) {
        var lines = located.lines
        let scanned = scanVariablesSection(in: lines, closingLine: located.closingLine)
        // New and rewritten entries keep the indentation of the existing sequence so the YAML stays valid.
        let indent = scanned.declared.last.map { String(lines[$0.lineIndex].prefix { $0 == " " || $0 == "\t" }) } ?? "  "
        let baseEntry = "\(indent)- \(variable.name): \(variable.type.rawValue)"

        if let matchIdx = scanned.declared.firstIndex(where: { $0.definition.name == variable.name }) {
            let existing = scanned.declared[matchIdx]
            let commentSuffix = existing.trailingComment.map { " \($0)" } ?? ""
            lines[existing.lineIndex] = baseEntry + commentSuffix
            var updatedDefs = scanned.declared.map(\.definition)
            updatedDefs[matchIdx] = variable
            return (lines.joined(separator: "\n") + "\n", updatedDefs)
        }

        guard scanned.declared.count < SnippetTemplateCodec.maxVariables else {
            throw DomainError.invalidItemName("variables.count > \(SnippetTemplateCodec.maxVariables)")
        }

        var updatedDefs = scanned.declared.map(\.definition)
        updatedDefs.append(variable)

        if let vLine = scanned.variablesKeyLine {
            if scanned.variablesKeyHasInlineValue {
                // Only an empty value can be turned into a block list without losing what the user wrote.
                guard ["[]", "~", "null"].contains(scanned.variablesInlineValue) else {
                    throw DomainError.invalidItemName("variables: inline value")
                }
                let comment = scanned.variablesKeyComment.map { " \($0)" } ?? ""
                lines.replaceSubrange(vLine...vLine, with: ["variables:" + comment, baseEntry])
            } else {
                let insertAt = (scanned.lastInsertionLine ?? vLine) + 1
                lines.insert(baseEntry, at: insertAt)
            }
        } else {
            lines.insert(contentsOf: ["variables:", baseEntry], at: located.closingLine)
        }
        return (lines.joined(separator: "\n") + "\n", updatedDefs)
    }

    static func scanVariablesSection(in lines: [String], closingLine: Int) -> ScannedVariablesBlock {
        var state = ScannedVariablesBlock()
        var inVariablesBlock = false
        var seenNames: Set<String> = []

        for lineIdx in 1..<closingLine {
            let units = Array(lines[lineIdx].utf16)
            let slice = units[...]
            guard let firstUnit = slice.first, !slice.allSatisfy({ YAMLLineTokenizer.isBlank($0) }) else { continue }
            let allTokens = YAMLLineTokenizer.tokens(line: slice)
            let nonCommentTokens = allTokens.filter { $0.kind != .comment }
            guard !nonCommentTokens.isEmpty else { continue }

            // YAML allows a block sequence at the same column as its key (`variables:\n- a: text`).
            let isColumnZeroItem = inVariablesBlock && nonCommentTokens[0].kind == .listDash
            if !YAMLLineTokenizer.isBlank(firstUnit) && !isColumnZeroItem {
                inVariablesBlock = consumeTopLevelVariablesLine(
                    slice: slice,
                    tokens: nonCommentTokens,
                    lineIdx: lineIdx,
                    state: &state
                )
                if state.variablesKeyLine == lineIdx {
                    state.variablesKeyComment = extractCommentSlice(from: slice, allTokens: allTokens)
                }
                continue
            }
            if inVariablesBlock {
                let commentText = extractCommentSlice(from: slice, allTokens: allTokens)
                consumeIndentedVariableItem(
                    slice: slice,
                    tokens: nonCommentTokens,
                    trailingComment: commentText,
                    lineIdx: lineIdx,
                    seenNames: &seenNames,
                    state: &state
                )
            }
        }
        return state
    }

    static func extractCommentSlice(from slice: ArraySlice<UInt16>, allTokens: [YAMLToken]) -> String? {
        guard let commentToken = allTokens.first(where: { $0.kind == .comment }) else { return nil }
        let lo = slice.startIndex + commentToken.range.location
        let hi = min(slice.endIndex, lo + commentToken.range.length)
        guard lo < hi else { return nil }
        return String(decoding: slice[lo..<hi], as: UTF16.self)
    }

    static func consumeTopLevelVariablesLine(
        slice: ArraySlice<UInt16>,
        tokens: [YAMLToken],
        lineIdx: Int,
        state: inout ScannedVariablesBlock
    ) -> Bool {
        guard tokens[0].kind == .key,
              FrontmatterPropertyParser.unquote(slice, tokens[0].range) == "variables" else {
            return false
        }
        let valueTokens = Array(tokens.drop { $0.kind != .colon }.dropFirst())
        state.variablesKeyLine = lineIdx
        state.variablesKeyHasInlineValue = !valueTokens.isEmpty
        state.variablesInlineValue = valueTokens.map { FrontmatterPropertyParser.text(slice, $0.range) }.joined()
        if valueTokens.isEmpty {
            state.lastInsertionLine = lineIdx
            return true
        }
        return false
    }

    static func consumeIndentedVariableItem(
        slice: ArraySlice<UInt16>,
        tokens: [YAMLToken],
        trailingComment: String?,
        lineIdx: Int,
        seenNames: inout Set<String>,
        state: inout ScannedVariablesBlock
    ) {
        guard tokens.count >= 4,
              tokens[0].kind == .listDash,
              tokens[1].kind == .key,
              tokens[2].kind == .colon else {
            return
        }
        state.lastInsertionLine = lineIdx
        let varName = FrontmatterPropertyParser.unquote(slice, tokens[1].range)
        let rawType = FrontmatterPropertyParser.unquote(slice, tokens[3].range)
        guard SnippetTemplateCodec.isValidVariableName(varName),
              let parsedType = SnippetVariableType.parse(rawType),
              seenNames.insert(varName).inserted else {
            return
        }
        state.declared.append(
            DeclaredVariableLine(
                definition: SnippetVariableDefinition(name: varName, type: parsedType),
                lineIndex: lineIdx,
                trailingComment: trailingComment
            )
        )
    }

    static func resolveBodySelection(lfSelection: TextRange, bodyStartUTF16: Int, bodyUTF16Count: Int) -> TextRange {
        guard lfSelection.location >= bodyStartUTF16 else {
            return TextRange(location: 0, length: 0)
        }
        let clampedStart = min(max(0, lfSelection.location - bodyStartUTF16), bodyUTF16Count)
        let clampedLen = min(max(0, lfSelection.length), bodyUTF16Count - clampedStart)
        return TextRange(location: clampedStart, length: clampedLen)
    }

    static func sliceUTF16Suffix(of text: String, fromUTF16Offset offset: Int) -> String {
        guard offset > 0 else { return text }
        let utf16 = text.utf16
        guard let start = utf16.index(utf16.startIndex, offsetBy: offset, limitedBy: utf16.endIndex) else { return "" }
        return String(text[start..<text.endIndex])
    }

    static func replaceScalarAlignedUTF16Range(
        in text: String,
        range: TextRange,
        with replacement: String
    ) -> (text: String, alignedStartUTF16: Int) {
        let utf16 = text.utf16
        let safeLoc = min(max(0, range.location), utf16.count)
        let safeLen = min(max(0, range.length), utf16.count - safeLoc)
        guard var start = utf16.index(utf16.startIndex, offsetBy: safeLoc, limitedBy: utf16.endIndex),
              let rawEnd = utf16.index(start, offsetBy: safeLen, limitedBy: utf16.endIndex) else {
            return (text + replacement, utf16.count)
        }
        while start > utf16.startIndex, start.samePosition(in: text.unicodeScalars) == nil {
            start = utf16.index(before: start)
        }
        var end = safeLen == 0 ? start : rawEnd
        while end < utf16.endIndex, end.samePosition(in: text.unicodeScalars) == nil {
            end = utf16.index(after: end)
        }
        let alignedStart = utf16.distance(from: utf16.startIndex, to: start)
        var out = String(text[text.startIndex..<start])
        out += replacement
        out += String(text[end..<text.endIndex])
        return (out, alignedStart)
    }

    static func mapRawRangeToNormalizedLF(_ rawRange: TextRange, in rawText: String, normalizedCount: Int) -> TextRange {
        let rawStart = max(0, rawRange.location)
        let rawEnd = max(rawStart, rawStart + max(0, rawRange.length))
        let lfStart = min(mapRawOffsetToNormalizedLF(rawStart, in: rawText), normalizedCount)
        let lfEnd = min(max(lfStart, mapRawOffsetToNormalizedLF(rawEnd, in: rawText)), normalizedCount)
        return TextRange(location: lfStart, length: lfEnd - lfStart)
    }

    static func mapRawOffsetToNormalizedLF(_ rawOffset: Int, in rawText: String) -> Int {
        let units = Array(rawText.utf16)
        let limit = min(max(0, rawOffset), units.count)
        guard limit > 0 else { return 0 }
        var crlfPairs = 0
        var i = 0
        while i + 1 < limit {
            if units[i] == 0x0D && units[i + 1] == 0x0A {
                crlfPairs += 1
                i += 2
            } else {
                i += 1
            }
        }
        if limit < units.count, units[limit - 1] == 0x0D, units[limit] == 0x0A {
            return limit - crlfPairs - 1
        }
        return limit - crlfPairs
    }

    static func mapNormalizedLFOffsetToWire(_ lfOffset: Int, in normalizedLF: String, lineEnding: LineEnding) -> Int {
        guard lineEnding == .crlf, lfOffset > 0 else { return lfOffset }
        let units = Array(normalizedLF.utf16)
        let limit = min(lfOffset, units.count)
        var lfCount = 0
        for idx in 0..<limit where units[idx] == 0x0A {
            lfCount += 1
        }
        return limit + lfCount
    }
}
