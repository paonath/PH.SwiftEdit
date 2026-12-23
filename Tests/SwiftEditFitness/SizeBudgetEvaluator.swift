import Foundation

/// Why a size baseline was rejected; the budget check fails closed instead of passing on bad data.
public enum SizeBudgetError: Error, Equatable, Sendable {
    case malformedBaseline
}

/// Committed reference size of the Release executable (`Scripts/size-baseline.json`).
public struct SizeBaseline: Equatable, Sendable, Decodable {
    /// App version the baseline was measured on.
    public let version: String
    /// Size in bytes of `SwiftEdit.app/Contents/MacOS/SwiftEdit`.
    public let executableBytes: Int

    /// Decodes and validates a baseline.
    /// - Throws: `SizeBudgetError.malformedBaseline` for invalid JSON, a missing field or a non-positive size.
    public static func decode(_ data: Data) throws(SizeBudgetError) -> SizeBaseline {
        guard let baseline = try? JSONDecoder().decode(SizeBaseline.self, from: data),
              baseline.executableBytes > 0 else {
            throw .malformedBaseline
        }
        return baseline
    }
}

/// Outcome of a size budget check.
public enum SizeBudgetResult: Equatable, Sendable {
    case withinBudget
    /// Bytes above the allowed limit.
    case overflow(bytes: Int)
}

/// Compares a measured executable size with its baseline (`TEST-008`).
///
/// The 2 percent default absorbs toolchain and stamping noise between builds while still catching a new
/// dependency or a large feature. It runs locally only: GitHub CI does not build the Release app.
public enum SizeBudgetEvaluator {
    public static let defaultTolerancePercent = 2

    /// - Returns: `.withinBudget` when `measured <= baseline + baseline * tolerancePercent / 100`, otherwise the overflow.
    public static func evaluate(measured: Int, baseline: Int, tolerancePercent: Int = defaultTolerancePercent) -> SizeBudgetResult {
        let limit = baseline + baseline * tolerancePercent / 100
        return measured <= limit ? .withinBudget : .overflow(bytes: measured - limit)
    }
}
