import Foundation
import Testing

enum CIGateViolationKind: String, Sendable {
    case ungatedTiming, ungatedHeavy, gatedSecurity, symlink
}

struct CIGateViolation: Equatable, Sendable {
    let kind: CIGateViolationKind
    let file: String
    let testName: String
    let line: Int
}

/// A heavy-payload exception for a test that must exercise a declared limit in CI. Timing is never allowlisted.
struct CIGateAllowance: Sendable {
    let file: String
    let test: String
    let reason: String
}

/// CI gate fitness check (`TEST-006`). On GitHub the suite runs with `SWIFTEDIT_RELEASE_PIPELINE=1`, so a `@Test`
/// that reads a timing clock or builds a heavy payload must be gated by `ReleasePipelineTestGate`.
///
/// Heavy means a `count:` argument or a range bound of 10,000 or more written as a literal, or a `PerfBench016`
/// document; a `virtualByteSize` only simulates a size. `[Security]` tests are exempt and must never be gated.
/// The check is lexical: a size held in a variable, or built in another file, escapes it.
enum CIGateFitness {
    static let gateToken = "ReleasePipelineTestGate.shouldRunE2EUIAndStressTests"
    static let heavyThreshold = 10_000

    static let allowlist: [CIGateAllowance] = [
        CIGateAllowance(
            file: "LogSupportTests.swift", test: "nBufferBounds",
            reason: "Feeds 12,000 short lines to prove the 10,000-line log tail buffer cap"
        ),
        CIGateAllowance(
            file: "TransientBinaryInspectionTests.swift", test: "p3TransientBinaryInspectionMountsAndReleasesCleanly",
            reason: "Writes a 2 MiB binary to prove the 1 MiB read-only preview cap"
        ),
        CIGateAllowance(
            file: "PluginDiagnosticsTests.swift", test: "n1FloodThrottled",
            reason: "Sends 10,000 short log messages and one of 64 KiB to prove the plugin log caps"
        ),
        CIGateAllowance(
            file: "PluginSupervisorTests.swift", test: "n1IdleStopAfterUnsendableRequest",
            reason: "Builds a 4 MiB request to exceed the declared frame cap"
        ),
    ]

    static func scanSource(content: String, filePath: String, allowlist: [CIGateAllowance] = []) -> [CIGateViolation] {
        let source = CIGateSource(content)
        return source.tests.compactMap { test in
            violation(for: test, in: source, filePath: filePath, allowlist: allowlist)
        }
    }

    static func scanDirectory(_ root: URL, allowlist: [CIGateAllowance] = []) throws -> [CIGateViolation] {
        let manager = FileManager.default
        return try manager.subpathsOfDirectory(atPath: root.path).sorted().flatMap { path -> [CIGateViolation] in
            let url = root.appendingPathComponent(path)
            let type = try manager.attributesOfItem(atPath: url.path)[.type] as? FileAttributeType
            if type == .typeSymbolicLink {
                return [CIGateViolation(kind: .symlink, file: path, testName: "", line: 0)]
            }
            guard type == .typeRegular, url.pathExtension == "swift" else { return [] }
            return scanSource(content: try String(contentsOf: url, encoding: .utf8), filePath: path, allowlist: allowlist)
        }
    }

    private static func violation(
        for test: CIGateSource.TestCase, in source: CIGateSource, filePath: String, allowlist: [CIGateAllowance]
    ) -> CIGateViolation? {
        func report(_ kind: CIGateViolationKind) -> CIGateViolation {
            CIGateViolation(kind: kind, file: filePath, testName: test.name, line: test.line)
        }
        let isGated = test.traits.contains(gateToken)
        if test.traits.contains("[Security]") {
            return isGated ? report(.gatedSecurity) : nil
        }
        guard !isGated else { return nil }
        let code = source.reachableCode(of: test)
        if usesTimingClock(code) {
            return report(.ungatedTiming)
        }
        let isAllowed = allowlist.contains { $0.file == filePath && $0.test == test.name }
        return buildsHeavyPayload(code) && !isAllowed ? report(.ungatedHeavy) : nil
    }

    private static func usesTimingClock(_ code: String) -> Bool {
        let clocks = #/\b(?:ContinuousClock|SuspendingClock|DispatchTime|clock_gettime_nsec_np|CFAbsoluteTimeGetCurrent|systemUptime)\b|\.timeLimit\(|PerfBench016\.median/#
        return code.firstMatch(of: clocks.wordBoundaryKind(.simple)) != nil
    }

    private static func buildsHeavyPayload(_ code: String) -> Bool {
        if code.firstMatch(of: #/PerfBench016\.(?:markdown|yaml)\b/#.wordBoundaryKind(.simple)) != nil {
            return true
        }
        let sizes = #/(?:count:|to:|through:|\.\.<|\.\.\.)\s*(?<size>[0-9][0-9_]*(?:\s*\*\s*[0-9][0-9_]*)*)/#
        return code.matches(of: sizes).contains { product(of: $0.output.size) >= heavyThreshold }
    }

    private static func product(of expression: Substring) -> Int {
        expression.split(separator: "*").reduce(1) { total, factor in
            let value = Int(factor.filter(\.isNumber)) ?? Int.max
            let (result, overflow) = total.multipliedReportingOverflow(by: value)
            return overflow ? Int.max : result
        }
    }
}

/// A Swift file reduced to what the gate check needs: its `@Test` functions and the members they can reach.
/// Comments and string literals are blanked (same length, same line breaks) before any structural parsing.
private struct CIGateSource {
    struct TestCase {
        let name: String
        let line: Int
        /// Original text of the `@Test` attribute followed by the enclosing types' `@Suite` attributes.
        let traits: String
        let typeName: String?
        let body: Range<Int>
    }

    private struct TypeDecl {
        let name: String
        let range: Range<Int>
        let suiteTraits: String
    }

    private struct Member {
        let name: String
        let typeName: String?
        let body: Range<Int>
    }

    private struct Word {
        let text: String
        let range: Range<Int>
    }

    private(set) var tests: [TestCase] = []
    private var members: [Member] = []
    private let original: [Character]
    private let code: [Character]
    private let words: [Word]

    init(_ content: String) {
        original = Array(content)
        code = CIGateSanitizer.blankingCommentsAndStrings(original)
        words = Self.words(in: code)
        let types = typeDeclarations()
        members = memberDeclarations(types: types)
        tests = testCases(types: types)
    }

    /// The test body plus, transitively, every same-type or top-level member it names.
    func reachableCode(of test: TestCase) -> String {
        var visited: Set<Int> = []
        var pending = [test.body]
        var text = ""
        while let range = pending.popLast() {
            text += String(code[range]) + "\n"
            let names = Set(words.filter { range.contains($0.range.lowerBound) }.map(\.text))
            let found = members.enumerated().filter { index, member in
                names.contains(member.name) && (member.typeName == nil || member.typeName == test.typeName)
                    && !visited.contains(index)
            }
            visited.formUnion(found.map(\.offset))
            pending += found.map(\.element.body)
        }
        return text + test.traits.replacingOccurrences(of: "\"[^\"]*\"", with: "", options: .regularExpression)
    }

    private func typeDeclarations() -> [TypeDecl] {
        let keywords: Set<String> = ["struct", "class", "enum", "actor", "extension"]
        let suites = attributes(named: "Suite")
        let declared = words.indices.dropLast().compactMap { index -> (name: String, keyword: Int, range: Range<Int>)? in
            let next = words[index + 1].text
            guard keywords.contains(words[index].text), !["func", "var", "let"].contains(next),
                  let range = block(after: words[index + 1].range.upperBound) else { return nil }
            return (next, words[index].range.lowerBound, range)
        }
        let traitsByName = Dictionary(
            suites.compactMap { suite in
                declared.first { $0.keyword >= suite.range.upperBound }.map { ($0.name, suite.text) }
            },
            uniquingKeysWith: +
        )
        return declared.map { TypeDecl(name: $0.name, range: $0.range, suiteTraits: traitsByName[$0.name] ?? "") }
    }

    private func memberDeclarations(types: [TypeDecl]) -> [Member] {
        words.indices.dropLast().compactMap { index -> Member? in
            let start = words[index].range.lowerBound
            let typeName = innermostType(at: start, in: types)?.name
            if words[index].text == "func", let body = block(after: words[index + 1].range.upperBound) {
                return Member(name: words[index + 1].text, typeName: typeName, body: body)
            }
            guard words[index].text == "static", ["let", "var"].contains(words[index + 1].text),
                  index + 2 < words.count else { return nil }
            let nameEnd = words[index + 2].range.upperBound
            return Member(name: words[index + 2].text, typeName: typeName, body: nameEnd..<statementEnd(from: nameEnd))
        }
    }

    private func testCases(types: [TypeDecl]) -> [TestCase] {
        attributes(named: "Test").compactMap { attribute in
            guard let index = words.firstIndex(where: { $0.text == "func" && $0.range.lowerBound >= attribute.range.upperBound }),
                  index + 1 < words.count,
                  let body = block(after: words[index + 1].range.upperBound) else { return nil }
            let start = words[index].range.lowerBound
            let enclosing = types.filter { $0.range.contains(start) }
            return TestCase(
                name: words[index + 1].text,
                line: code[..<start].count(where: \.isNewline) + 1,
                traits: attribute.text + enclosing.map(\.suiteTraits).joined(),
                typeName: innermostType(at: start, in: types)?.name,
                body: body
            )
        }
    }

    private func innermostType(at offset: Int, in types: [TypeDecl]) -> TypeDecl? {
        types.filter { $0.range.contains(offset) }.min { $0.range.count < $1.range.count }
    }

    private func attributes(named name: String) -> [(range: Range<Int>, text: String)] {
        words.filter { $0.text == name && $0.range.lowerBound > 0 && code[$0.range.lowerBound - 1] == "@" }.map { word in
            var end = word.range.upperBound
            if end < code.count, code[end] == "(" {
                end = closing(from: end, open: "(", close: ")")
            }
            return (word.range.lowerBound..<end, String(original[word.range.lowerBound..<end]))
        }
    }

    /// The first brace block after `offset`, skipping braces inside parameter lists.
    private func block(after offset: Int) -> Range<Int>? {
        var depth = 0
        for index in offset..<code.count {
            switch code[index] {
            case "(": depth += 1
            case ")": depth -= 1
            case "{" where depth == 0: return index..<closing(from: index, open: "{", close: "}")
            default: break
            }
        }
        return nil
    }

    private func closing(from start: Int, open: Character, close: Character) -> Int {
        var depth = 0
        for index in start..<code.count {
            if code[index] == open { depth += 1 }
            if code[index] == close { depth -= 1 }
            if depth == 0 { return index + 1 }
        }
        return code.count
    }

    private func statementEnd(from offset: Int) -> Int {
        var depth = 0
        for index in offset..<code.count {
            if "([{".contains(code[index]) { depth += 1 }
            if ")]}".contains(code[index]) { depth -= 1 }
            if depth < 0 { return index }
            let isLineEnd = depth == 0 && code[index].isNewline
            if isLineEnd, let next = code[index...].first(where: { !$0.isWhitespace }), next != ".", next != "+" {
                return index
            }
        }
        return code.count
    }

    private static func words(in code: [Character]) -> [Word] {
        var result: [Word] = []
        var start: Int?
        for index in 0...code.count {
            let isWordCharacter = index < code.count && (code[index].isLetter || code[index].isNumber || code[index] == "_")
            if isWordCharacter {
                start = start ?? index
            } else if let begin = start {
                result.append(Word(text: String(code[begin..<index]), range: begin..<index))
                start = nil
            }
        }
        return result
    }
}

/// Blanks comments (including nested block comments) and string literals (plain, multiline, raw, interpolated).
private struct CIGateSanitizer {
    private let source: [Character]
    private var output: [Character]
    private var index = 0

    static func blankingCommentsAndStrings(_ source: [Character]) -> [Character] {
        var sanitizer = CIGateSanitizer(source: source, output: source)
        sanitizer.skipCode(untilUnbalancedParenthesis: false)
        return sanitizer.output
    }

    private func matches(_ text: String, at offset: Int) -> Bool {
        source.dropFirst(offset).starts(with: text)
    }

    private mutating func blank(_ count: Int) {
        for position in index..<min(index + count, source.count) where !source[position].isNewline {
            output[position] = " "
        }
        index += count
    }

    private mutating func skipCode(untilUnbalancedParenthesis: Bool) {
        var depth = 0
        while index < source.count {
            let hashes = source[index...].prefix { $0 == "#" }.count
            if matches("//", at: index) {
                skipLineComment()
            } else if matches("/*", at: index) {
                skipBlockComment()
            } else if matches("\"", at: index + hashes) {
                skipString(hashes: hashes)
            } else {
                depth += source[index] == "(" ? 1 : source[index] == ")" ? -1 : 0
                if untilUnbalancedParenthesis && depth < 0 { return }
                index += max(hashes, 1)
            }
        }
    }

    private mutating func skipLineComment() {
        while index < source.count && !source[index].isNewline {
            blank(1)
        }
    }

    private mutating func skipBlockComment() {
        var depth = 0
        repeat {
            let step = matches("/*", at: index) ? 1 : matches("*/", at: index) ? -1 : 0
            depth += step
            blank(step == 0 ? 1 : 2)
        } while depth > 0 && index < source.count
    }

    private mutating func skipString(hashes: Int) {
        let pounds = String(repeating: "#", count: hashes)
        let quote = matches("\"\"\"", at: index + hashes) ? "\"\"\"" : "\""
        let terminator = quote + pounds
        let escape = "\\" + pounds
        blank(hashes + quote.count)
        while index < source.count {
            if matches(terminator, at: index) {
                blank(terminator.count)
                return
            }
            if matches(escape + "(", at: index) {
                blank(escape.count + 1)
                let start = index
                skipCode(untilUnbalancedParenthesis: true)
                let end = index
                index = start
                blank(end - start + 1)
            } else {
                blank(matches(escape, at: index) ? escape.count + 1 : 1)
            }
        }
    }
}

private enum CIGateFixtures {
    static let timingThroughHelper = """
    struct FixtureTests {
        @Test("P1 sample")
        func sample() {
            #expect(measure() < 1)
        }

        private func measure() -> Duration {
            let start = ContinuousClock.now
            return ContinuousClock.now - start
        }
    }
    """

    static let heavyRange = """
    struct FixtureTests {
        @Test func sample() {
            let lines = (0..<20_000).map(String.init)
        }
    }
    """

    static let heavyBench = """
    struct FixtureTests {
        @Test func sample() {
            _ = PerfBench016.markdown
        }
    }
    """

    static let heavyBytes = """
    struct FixtureTests {
        @Test func sample() {
            _ = Data(repeating: 0x41, count: 2 * 1024 * 1024)
        }
    }
    """

    static let commentsAndStrings = """
    struct FixtureTests {
        @Test("uses ContinuousClock and (0..<20_000)") func sample() {
            // let start = ContinuousClock.now
            /* PerfBench016.markdown /* nested */ count: 20_000 */
            let text = "DispatchTime \\(1 + 1) count: 20_000"
            let block = \"\"\"
            PerfBench016.yaml
            \"\"\"
            fs.seed(url: url, data: Data(), virtualByteSize: 120 * 1024 * 1024)
        }
    }
    """

    static let securityHeavy = """
    struct FixtureTests {
        @Test("N1 [Security]: oversize input") func sample() {
            _ = String(repeating: "a", count: 2_000_000)
        }
    }
    """

    static let gatedHeavy = """
    struct FixtureTests {
        @Test(.enabled(if: ReleasePipelineTestGate.shouldRunE2EUIAndStressTests))
        func sample() {
            _ = (1...30_000).map(String.init)
        }
    }
    """

    static let gatedSecurityTest = """
    struct FixtureTests {
        @Test("N1 [Security]: x", .enabled(if: ReleasePipelineTestGate.shouldRunE2EUIAndStressTests))
        func sample() {}
    }
    """

    static let gatedSecuritySuite = """
    @Suite("FixtureTests", .enabled(if: ReleasePipelineTestGate.shouldRunE2EUIAndStressTests))
    struct FixtureTests {
        @Test("N1 [Security]: x")
        func sample() {}
    }
    """
}

@Suite("CIGateFitnessTests")
struct CIGateFitnessTests {
    private static let file = "FixtureTests.swift"

    @Test("P2: every test under Tests/SwiftEditTests keeps timing and heavy payloads behind the CI gate")
    func p2LiveTestTreeIsClean() throws {
        let root = RepoRootLocator.rootURL.appendingPathComponent("Tests/SwiftEditTests")
        let violations = try CIGateFitness.scanDirectory(root, allowlist: CIGateFitness.allowlist)
        #expect(violations.isEmpty, "\(violations.map { "\($0.kind.rawValue) \($0.file):\($0.line) \($0.testName)" }.joined(separator: "\n"))")
    }

    @Test(
        "N2: ungated timing or heavy payloads are reported with file, test name and line",
        arguments: [
            (CIGateFixtures.timingThroughHelper, CIGateViolationKind.ungatedTiming, 3),
            (CIGateFixtures.heavyRange, CIGateViolationKind.ungatedHeavy, 2),
            (CIGateFixtures.heavyBench, CIGateViolationKind.ungatedHeavy, 2),
            (CIGateFixtures.heavyBytes, CIGateViolationKind.ungatedHeavy, 2),
        ]
    )
    func n2UngatedPayloadsAreReported(source: String, kind: CIGateViolationKind, line: Int) {
        let violations = CIGateFitness.scanSource(content: source, filePath: Self.file)
        #expect(violations == [CIGateViolation(kind: kind, file: Self.file, testName: "sample", line: line)])
    }

    @Test(
        "N2: comments, strings, simulated sizes, gated tests and [Security] tests are not reported",
        arguments: [CIGateFixtures.commentsAndStrings, CIGateFixtures.gatedHeavy, CIGateFixtures.securityHeavy]
    )
    func n2ExemptSourcesAreClean(source: String) {
        #expect(CIGateFitness.scanSource(content: source, filePath: Self.file).isEmpty)
    }

    @Test(
        "N3 [Security]: a gated [Security] test or suite is a violation",
        arguments: [CIGateFixtures.gatedSecurityTest, CIGateFixtures.gatedSecuritySuite]
    )
    func n3GatedSecurityIsReported(source: String) {
        let kinds = CIGateFitness.scanSource(content: source, filePath: Self.file).map(\.kind)
        #expect(kinds == [.gatedSecurity])
    }

    @Test("N3 [Security]: the allowlist silences a heavy payload but never a timing clock")
    func n3AllowlistCoversHeavyOnly() {
        let allowlist = [CIGateAllowance(file: Self.file, test: "sample", reason: "declared limit")]

        let heavy = CIGateFitness.scanSource(content: CIGateFixtures.heavyRange, filePath: Self.file, allowlist: allowlist)
        let timing = CIGateFitness.scanSource(content: CIGateFixtures.timingThroughHelper, filePath: Self.file, allowlist: allowlist)

        #expect(heavy.isEmpty)
        #expect(timing.map(\.kind) == [.ungatedTiming])
    }

    @Test("N3 [Security]: a symlink in the scanned tree is a violation and its target is not read")
    func n3SymlinkIsReportedAndNotFollowed() throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("cigate-\(UUID().uuidString)")
        let root = base.appendingPathComponent("tests")
        defer { try? FileManager.default.removeItem(at: base) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let outside = base.appendingPathComponent("Outside.swift")
        try CIGateFixtures.heavyRange.write(to: outside, atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(at: root.appendingPathComponent("Linked.swift"), withDestinationURL: outside)

        let violations = try CIGateFitness.scanDirectory(root)

        #expect(violations == [CIGateViolation(kind: .symlink, file: "Linked.swift", testName: "", line: 0)])
    }
}
