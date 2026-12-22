import Foundation

/// Any JSON value: the payload type of `params` and `result` (`API-004`).
public enum PluginValue: Sendable, Equatable, Codable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([PluginValue])
    case object([String: PluginValue])

    public var stringValue: String? {
        if case .string(let value) = self { value } else { nil }
    }

    public var intValue: Int? {
        if case .int(let value) = self { value } else { nil }
    }

    /// Member of an object value; `nil` for any other case.
    public subscript(key: String) -> PluginValue? {
        if case .object(let members) = self { members[key] } else { nil }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Int.self) {
            self = .int(value)
        } else if let value = try? container.decode(Double.self) {
            self = .double(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([PluginValue].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: PluginValue].self))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .int(let value): try container.encode(value)
        case .double(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }
}

extension PluginValue: ExpressibleByNilLiteral, ExpressibleByBooleanLiteral, ExpressibleByIntegerLiteral,
    ExpressibleByFloatLiteral, ExpressibleByStringLiteral, ExpressibleByArrayLiteral, ExpressibleByDictionaryLiteral {
    public init(nilLiteral: ()) { self = .null }
    public init(booleanLiteral value: Bool) { self = .bool(value) }
    public init(integerLiteral value: Int) { self = .int(value) }
    public init(floatLiteral value: Double) { self = .double(value) }
    public init(stringLiteral value: String) { self = .string(value) }
    public init(arrayLiteral elements: PluginValue...) { self = .array(elements) }
    public init(dictionaryLiteral elements: (String, PluginValue)...) {
        self = .object(Dictionary(elements, uniquingKeysWith: { _, last in last }))
    }
}

/// Typed failure carried by a response. `code` is a closed identifier; `message` never holds a path (`API-006`).
public struct PluginErrorPayload: Error, Sendable, Equatable, Codable {
    public enum Code: String, Sendable, Codable {
        case methodNotFound
        case pluginError
        case invalidParams
        case unsupportedProtocol
        case storageScopeViolation
        case storageFailure
    }

    public let code: Code
    public let message: String

    public init(code: Code, message: String = "") {
        self.code = code
        self.message = message
    }
}

/// One protocol message: a request (`id` and `method`), a notification (`method`) or a response (`id`).
public struct PluginMessage: Sendable, Equatable, Codable {
    public var id: Int?
    public var method: String?
    public var params: PluginValue?
    public var result: PluginValue?
    public var error: PluginErrorPayload?

    public init(
        id: Int? = nil,
        method: String? = nil,
        params: PluginValue? = nil,
        result: PluginValue? = nil,
        error: PluginErrorPayload? = nil
    ) {
        self.id = id
        self.method = method
        self.params = params
        self.result = result
        self.error = error
    }
}
