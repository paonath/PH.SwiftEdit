import Foundation

/// Supported variable value types declared inside a snippet's YAML frontmatter `variables:` list (`REQ-001`, `BC-001`).
public enum SnippetVariableType: String, CaseIterable, Equatable, Hashable, Codable, Sendable {
    case text
    case date
    case datetime
    case bool

    /// Parses a case-insensitive variable type token (`text`, `Date`, `DATETIME`, `Bool`), returning `nil` on unknown types.
    public static func parse(_ raw: String) -> SnippetVariableType? {
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return SnippetVariableType(rawValue: normalized)
    }
}

/// Ordered `(name, type)` variable declaration from a snippet's YAML frontmatter (`REQ-001`, `AR-008`).
public struct SnippetVariableDefinition: Equatable, Hashable, Codable, Sendable, Identifiable {
    public var name: String
    public var type: SnippetVariableType
    public var id: String { name }

    public init(name: String, type: SnippetVariableType) {
        self.name = name
        self.type = type
    }
}

/// Lightweight frontmatter header metadata decoded without retaining the template body (`REQ-003`, `REQ-005`).
public struct SnippetHeaderMetadata: Equatable, Sendable {
    public let name: String
    public let description: String
    public let frontmatterSearchText: String

    public init(name: String, description: String, frontmatterSearchText: String) {
        self.name = name
        self.description = description
        self.frontmatterSearchText = frontmatterSearchText
    }
}

/// Full parsed Markdown snippet document separating YAML frontmatter metadata from the template body (`REQ-001`, `AR-008`).
public struct SnippetDocument: Equatable, Sendable {
    public let name: String
    public let description: String
    public let variables: [SnippetVariableDefinition]
    public let body: String
    public let frontmatterSearchText: String

    public init(
        name: String,
        description: String,
        variables: [SnippetVariableDefinition],
        body: String,
        frontmatterSearchText: String = ""
    ) {
        self.name = name
        self.description = description
        self.variables = variables
        self.body = body
        self.frontmatterSearchText = frontmatterSearchText
    }
}

/// User-supplied or unvalued binding for a snippet frontmatter variable (`REQ-002`, `REQ-006`).
public enum SnippetVariableValue: Equatable, Sendable {
    case empty
    case text(String)
    case date(Date)
    case datetime(Date)
    case bool(Bool)

    /// Formats the variable value according to `type` in POSIX Gregorian representation, returning `nil` when unvalued/empty.
    public func formattedString(for type: SnippetVariableType, timeZone: TimeZone = .current) -> String? {
        switch self {
        case .empty:
            return nil
        case .text(let raw):
            return raw.isEmpty ? nil : raw
        case .date(let date):
            return Self.formatGregorianDate(date, includeTime: false, timeZone: timeZone)
        case .datetime(let date):
            return Self.formatGregorianDate(date, includeTime: true, timeZone: timeZone)
        case .bool(let flag):
            _ = type
            return flag ? "true" : "false"
        }
    }

    private static func formatGregorianDate(_ date: Date, includeTime: Bool, timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let year = comps.year ?? 1970
        let month = comps.month ?? 1
        let day = comps.day ?? 1
        guard includeTime else {
            return String(format: "%04d-%02d-%02d", year, month, day)
        }
        let hour = comps.hour ?? 0
        let minute = comps.minute ?? 0
        let second = comps.second ?? 0
        return String(format: "%04d-%02d-%02d %02d:%02d:%02d", year, month, day, hour, minute, second)
    }
}

/// Pure-`Foundation` filename/name converter, YAML frontmatter codec, and `{{<var-name>}}` template expander (`REQ-001`, `REQ-002`, `BC-001`, `SEC-012`).
public enum SnippetTemplateCodec: Sendable {
    /// Upper bound on declared frontmatter variables per snippet (`CWE-400`).
    public static let maxVariables = 128
    /// Upper bound on UTF-8 bytes of a single `{{<var-name>}}` identifier (`CWE-400`).
    public static let maxVariableNameLength = 64
    /// Upper bound on human-readable snippet `name` character count (`CWE-400`).
    public static let maxSnippetNameLength = 120

    /// Derives the human-readable snippet `name` from a validated single-segment `.md` filename (`"note-della-spesa.md"` -> `"note della spesa"`).
    /// - Throws: `DomainError.invalidItemName` when `filename` is hidden, non-`.md`, overlong, or contains traversal/control/BiDi characters.
    public static func nameFromFilename(_ filename: String) throws -> String {
        _ = try SidebarItemNameValidator.validate(filename)
        guard !containsDisallowedPathCharacters(filename), !filename.hasPrefix(".") else {
            throw DomainError.invalidItemName(filename)
        }
        guard filename.count > 3, filename.lowercased().hasSuffix(".md") else {
            throw DomainError.invalidItemName(filename)
        }
        let stem = String(filename.dropLast(3))
        let words = stem
            .split(whereSeparator: { $0 == "-" || $0.isWhitespace })
            .map(String.init)
        let joined = words.joined(separator: " ")
        guard !joined.isEmpty, joined.count <= maxSnippetNameLength else {
            throw DomainError.invalidItemName(filename)
        }
        return joined
    }

    /// Derives a safe single-segment kebab-case `.md` filename from a snippet `name` (`"note della spesa"` -> `"note-della-spesa.md"`).
    /// - Throws: `DomainError.invalidItemName` when `name` is blank, hidden, overlong, or contains `/`, `\`, `:`, `..`, control, or BiDi override characters (`CWE-22`).
    public static func filenameFromName(_ name: String) throws -> String {
        guard !containsDisallowedPathCharacters(name) else {
            throw DomainError.invalidItemName(name)
        }
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, !trimmed.hasPrefix("."), trimmed.count <= maxSnippetNameLength else {
            throw DomainError.invalidItemName(name)
        }
        let segments = trimmed
            .split(whereSeparator: { $0 == "-" || $0.isWhitespace })
            .map(String.init)
        let slug = segments.joined(separator: "-")
        guard !slug.isEmpty, !slug.hasPrefix(".") else {
            throw DomainError.invalidItemName(name)
        }
        let candidate = "\(slug).md"
        _ = try SidebarItemNameValidator.validate(candidate)
        return candidate
    }

    /// Validates that `name` is an ASCII identifier `[A-Za-z_][A-Za-z0-9_-]{0,63}` incapable of forging YAML structure (`CWE-74`).
    public static func isValidVariableName(_ name: String) -> Bool {
        let utf8 = Array(name.utf8)
        guard !utf8.isEmpty, utf8.count <= maxVariableNameLength else { return false }
        guard isVariableLeadByte(utf8[0]) else { return false }
        return utf8.dropFirst().allSatisfy(isVariableBodyByte)
    }

    /// Parses only the bounded line-1 YAML frontmatter header (`<= 200` lines) to extract `name`, `description`, and full-text frontmatter tokens without allocating the body.
    public static func parseHeader(from rawText: String, filename: String) throws -> SnippetHeaderMetadata {
        let snippetName = try nameFromFilename(filename)
        let normalized = LineEnding.normalizeToLF(rawText)
        let parsed = parseFrontmatterPrefix(of: normalized)
        return SnippetHeaderMetadata(
            name: snippetName,
            description: parsed.description,
            frontmatterSearchText: parsed.searchText
        )
    }

    /// Parses the full snippet `.md` file into frontmatter `description`, typed `variables`, searchable frontmatter text, and clean Markdown `body`.
    public static func parseDocument(from rawText: String, filename: String) throws -> SnippetDocument {
        let snippetName = try nameFromFilename(filename)
        let normalized = LineEnding.normalizeToLF(rawText)
        let parsed = parseFrontmatterPrefix(of: normalized)
        let body = sliceUTF16Suffix(of: normalized, fromUTF16Offset: parsed.bodyStartUTF16)
        return SnippetDocument(
            name: snippetName,
            description: parsed.description,
            variables: parsed.variables,
            body: body,
            frontmatterSearchText: parsed.searchText
        )
    }

    /// Strips any valid line-1 `--- ... ---` frontmatter block from `rawText` so `Save as Snippet` never double-wraps frontmatter.
    public static func stripLeadingFrontmatter(from rawText: String) -> String {
        let normalized = LineEnding.normalizeToLF(rawText)
        let parsed = parseFrontmatterPrefix(of: normalized)
        return sliceUTF16Suffix(of: normalized, fromUTF16Offset: parsed.bodyStartUTF16)
    }

    /// Serializes `description`, validated `variables`, and `body` into a canonical Markdown snippet file escaping YAML delimiter injection (`CWE-74`).
    public static func serialize(
        description: String,
        variables: [SnippetVariableDefinition],
        body: String,
        lineEnding: LineEnding = .lf
    ) throws -> String {
        try validateVariableDefinitions(variables)
        var out = "---\n"
        out += "description: \(FrontmatterPropertyWriter.scalar(description, inFlow: false))\n"
        if variables.isEmpty {
            out += "variables: []\n"
        } else {
            out += "variables:\n"
            for variable in variables {
                out += "  - \(variable.name): \(variable.type.rawValue)\n"
            }
        }
        out += "---\n"
        out += LineEnding.normalizeToLF(body)
        return lineEnding.apply(toCanonicalLF: out)
    }

    /// Discovers unique `{{<var-name>}}` placeholder identifiers in `body` in first-seen source order (`<= 128` variables).
    public static func detectBodyPlaceholders(in body: String) -> [String] {
        let bytes = Array(body.utf8)
        var found: [String] = []
        var seen: Set<String> = []
        var index = 0
        while index < bytes.count, found.count < maxVariables {
            if let token = matchPlaceholderToken(in: bytes, at: index) {
                if seen.insert(token.name).inserted {
                    found.append(token.name)
                }
                index = token.nextIndex
            } else {
                index += 1
            }
        }
        return found
    }

    /// Performs linear single-pass `{{<var-name>}}` substitution without recursive re-expansion (`CWE-1336`) or source mutation (`BC-003`).
    public static func renderBody(
        _ body: String,
        definitions: [SnippetVariableDefinition],
        values: [String: SnippetVariableValue],
        removeEmptyVariables: Bool,
        timeZone: TimeZone = .current
    ) -> String {
        guard !definitions.isEmpty, body.utf8.contains(0x7B) else { return body }
        var declaredTypes: [String: SnippetVariableType] = [:]
        declaredTypes.reserveCapacity(definitions.count)
        for def in definitions {
            declaredTypes[def.name] = def.type
        }

        let bytes = Array(body.utf8)
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count)
        var index = 0
        while index < bytes.count {
            guard let token = matchPlaceholderToken(in: bytes, at: index) else {
                out.append(bytes[index])
                index += 1
                continue
            }
            appendRenderedPlaceholder(
                token: token,
                sourceBytes: bytes,
                startIndex: index,
                declaredTypes: declaredTypes,
                values: values,
                removeEmptyVariables: removeEmptyVariables,
                timeZone: timeZone,
                into: &out
            )
            index = token.nextIndex
        }
        return String(decoding: out, as: UTF8.self)
    }
}

private extension SnippetTemplateCodec {
    struct ParsedSnippetFrontmatter {
        var description: String = ""
        var variables: [SnippetVariableDefinition] = []
        var searchText: String = ""
        var bodyStartUTF16: Int = 0
    }

    static func containsDisallowedPathCharacters(_ text: String) -> Bool {
        if text.contains("/") || text.contains("\\") || text.contains(":") || text.contains("..") {
            return true
        }
        return text.unicodeScalars.contains { scalar in
            let v = scalar.value
            let isControl = v < 0x20 || v == 0x7F || CharacterSet.newlines.contains(scalar)
            let isBiDi = (0x202A...0x202E).contains(v) || (0x2066...0x2069).contains(v) || v == 0x061C
            return isControl || isBiDi
        }
    }

    static func isVariableLeadByte(_ byte: UInt8) -> Bool {
        (byte >= 0x41 && byte <= 0x5A) || (byte >= 0x61 && byte <= 0x7A) || byte == 0x5F
    }

    static func isVariableBodyByte(_ byte: UInt8) -> Bool {
        isVariableLeadByte(byte) || (byte >= 0x30 && byte <= 0x39) || byte == 0x2D
    }

    static func validateVariableDefinitions(_ variables: [SnippetVariableDefinition]) throws {
        guard variables.count <= maxVariables else {
            throw DomainError.invalidItemName("variables.count > \(maxVariables)")
        }
        var seen: Set<String> = []
        for variable in variables {
            guard isValidVariableName(variable.name), seen.insert(variable.name).inserted else {
                throw DomainError.invalidItemName(variable.name)
            }
        }
    }

    static func sliceUTF16Suffix(of text: String, fromUTF16Offset offset: Int) -> String {
        guard offset > 0 else { return text }
        let utf16 = text.utf16
        guard let start = utf16.index(utf16.startIndex, offsetBy: offset, limitedBy: utf16.endIndex) else {
            return ""
        }
        return String(text[start..<text.endIndex])
    }

    static func parseFrontmatterPrefix(of normalizedText: String) -> ParsedSnippetFrontmatter {
        guard let index = FrontmatterLocator.prefixIndex(of: normalizedText),
              index.lineCount > 1,
              FrontmatterLocator.opensWithDelimiter(index),
              index.frontmatterLineCount >= 2 else {
            return ParsedSnippetFrontmatter()
        }
        let closingLine = index.frontmatterLineCount - 1
        let bodyStart = index.frontmatterLineCount < index.lineStarts.count
            ? index.lineStarts[index.frontmatterLineCount]
            : normalizedText.utf16.count
        var result = ParsedSnippetFrontmatter(bodyStartUTF16: bodyStart)
        var searchLines: [String] = []
        var inVariablesBlock = false
        var seenVars: Set<String> = []

        for lineIdx in 1..<closingLine {
            let slice = index.lineSlice(lineIdx)
            let rawLine = String(decoding: slice, as: UTF16.self)
            searchLines.append(rawLine)
            consumeFrontmatterLine(
                slice: slice,
                inVariablesBlock: &inVariablesBlock,
                seenVars: &seenVars,
                result: &result,
                searchLines: &searchLines
            )
        }
        result.searchText = searchLines.joined(separator: "\n")
        return result
    }

    static func consumeFrontmatterLine(
        slice: ArraySlice<UInt16>,
        inVariablesBlock: inout Bool,
        seenVars: inout Set<String>,
        result: inout ParsedSnippetFrontmatter,
        searchLines: inout [String]
    ) {
        guard let firstUnit = slice.first, !slice.allSatisfy({ YAMLLineTokenizer.isBlank($0) }) else {
            return
        }
        let isIndented = YAMLLineTokenizer.isBlank(firstUnit)
        let tokens = YAMLLineTokenizer.tokens(line: slice).filter { $0.kind != .comment }
        guard !tokens.isEmpty else { return }

        // YAML allows a block sequence at the same column as its key (`variables:\n- a: text`).
        let isColumnZeroItem = inVariablesBlock && tokens[0].kind == .listDash
        if !isIndented && !isColumnZeroItem {
            inVariablesBlock = false
            consumeTopLevelKey(slice: slice, tokens: tokens, inVariablesBlock: &inVariablesBlock, result: &result, searchLines: &searchLines)
            return
        }
        if inVariablesBlock {
            consumeVariableSequenceItem(slice: slice, tokens: tokens, seenVars: &seenVars, result: &result)
        }
    }

    static func consumeTopLevelKey(
        slice: ArraySlice<UInt16>,
        tokens: [YAMLToken],
        inVariablesBlock: inout Bool,
        result: inout ParsedSnippetFrontmatter,
        searchLines: inout [String]
    ) {
        guard tokens[0].kind == .key else { return }
        let key = FrontmatterPropertyParser.unquote(slice, tokens[0].range)
        let valueTokens = Array(tokens.drop { $0.kind != .colon }.dropFirst())
        if let firstVal = valueTokens.first {
            let unquoted = FrontmatterPropertyParser.unquote(slice, firstVal.range)
            searchLines.append(unquoted)
            if key == "description" {
                result.description = unquoted
            }
        }
        if key == "variables", valueTokens.isEmpty {
            inVariablesBlock = true
        }
    }

    static func consumeVariableSequenceItem(
        slice: ArraySlice<UInt16>,
        tokens: [YAMLToken],
        seenVars: inout Set<String>,
        result: inout ParsedSnippetFrontmatter
    ) {
        guard result.variables.count < maxVariables,
              tokens.count >= 4,
              tokens[0].kind == .listDash,
              tokens[1].kind == .key,
              tokens[2].kind == .colon else {
            return
        }
        let varName = FrontmatterPropertyParser.unquote(slice, tokens[1].range)
        let rawType = FrontmatterPropertyParser.unquote(slice, tokens[3].range)
        guard isValidVariableName(varName),
              let parsedType = SnippetVariableType.parse(rawType),
              seenVars.insert(varName).inserted else {
            return
        }
        result.variables.append(SnippetVariableDefinition(name: varName, type: parsedType))
    }

    struct MatchedPlaceholderToken {
        let name: String
        let nextIndex: Int
    }

    static func matchPlaceholderToken(in bytes: [UInt8], at index: Int) -> MatchedPlaceholderToken? {
        guard index + 4 < bytes.count,
              bytes[index] == 0x7B,
              bytes[index + 1] == 0x7B,
              isVariableLeadByte(bytes[index + 2]) else {
            return nil
        }
        let nameStart = index + 2
        var cursor = nameStart + 1
        let maxEnd = min(bytes.count, nameStart + maxVariableNameLength)
        while cursor < maxEnd, isVariableBodyByte(bytes[cursor]) {
            cursor += 1
        }
        guard cursor - nameStart <= maxVariableNameLength,
              cursor + 1 < bytes.count,
              bytes[cursor] == 0x7D,
              bytes[cursor + 1] == 0x7D else {
            return nil
        }
        let name = String(decoding: bytes[nameStart..<cursor], as: UTF8.self)
        return MatchedPlaceholderToken(name: name, nextIndex: cursor + 2)
    }

    static func appendRenderedPlaceholder(
        token: MatchedPlaceholderToken,
        sourceBytes: [UInt8],
        startIndex: Int,
        declaredTypes: [String: SnippetVariableType],
        values: [String: SnippetVariableValue],
        removeEmptyVariables: Bool,
        timeZone: TimeZone,
        into out: inout [UInt8]
    ) {
        guard let declaredType = declaredTypes[token.name] else {
            out.append(contentsOf: sourceBytes[startIndex..<token.nextIndex])
            return
        }
        if let formatted = values[token.name]?.formattedString(for: declaredType, timeZone: timeZone) {
            out.append(contentsOf: formatted.utf8)
        } else if !removeEmptyVariables {
            out.append(contentsOf: sourceBytes[startIndex..<token.nextIndex])
        }
    }
}
