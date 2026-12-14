import Foundation

/// Why a frame was rejected. The stream cannot be resynchronised afterwards, so the peer is stopped.
public enum PluginFrameError: Error, Equatable, Sendable {
    case frameTooLarge
    case malformedHeader
    case invalidEncoding
    case malformedMessage
}

/// `Content-Length: N`, blank line, UTF-8 JSON body.
public enum PluginFrameCodec {
    public static let maximumBodyByteCount = 4 * 1024 * 1024
    /// `PluginValue` decodes recursively: deeper JSON would overflow the stack of the receiving process.
    public static let maximumNestingDepth = 64

    public static func encode(_ message: PluginMessage) throws(PluginFrameError) -> Data {
        guard let body = try? JSONEncoder().encode(message) else { throw .malformedMessage }
        guard body.count <= maximumBodyByteCount else { throw .frameTooLarge }
        return Data("Content-Length: \(body.count)\r\n\r\n".utf8) + body
    }
}

/// Reassembles frames from arbitrary read chunks, checking the declared length before buffering a body.
public struct PluginFrameDecoder: Sendable {
    private static let maximumHeaderByteCount = 128
    private static let separator = Data("\r\n\r\n".utf8)

    private var buffer = Data()

    public init() {}

    public mutating func consume(_ chunk: Data) throws(PluginFrameError) -> [PluginMessage] {
        buffer.append(chunk)
        var messages: [PluginMessage] = []
        while let message = try nextMessage() {
            messages.append(message)
        }
        return messages
    }

    private mutating func nextMessage() throws(PluginFrameError) -> PluginMessage? {
        guard let separator = buffer.range(of: Self.separator) else {
            guard buffer.count <= Self.maximumHeaderByteCount else { throw .malformedHeader }
            return nil
        }
        let length = try bodyLength(header: buffer[buffer.startIndex..<separator.lowerBound])
        guard buffer.distance(from: separator.upperBound, to: buffer.endIndex) >= length else { return nil }
        let end = buffer.index(separator.upperBound, offsetBy: length)
        let body = Data(buffer[separator.upperBound..<end])
        buffer = Data(buffer[end...])
        guard String(data: body, encoding: .utf8) != nil else { throw .invalidEncoding }
        guard Self.isWithinNestingLimit(body),
              let message = try? JSONDecoder().decode(PluginMessage.self, from: body) else {
            throw .malformedMessage
        }
        return message
    }

    /// Counts open brackets outside strings, without recursing.
    private static func isWithinNestingLimit(_ body: Data) -> Bool {
        var depth = 0
        var isInString = false
        var isEscaped = false
        for byte in body {
            if isInString {
                isInString = isEscaped || byte != UInt8(ascii: "\"")
                isEscaped = !isEscaped && byte == UInt8(ascii: "\\")
                continue
            }
            switch byte {
            case UInt8(ascii: "\""): isInString = true
            case UInt8(ascii: "["), UInt8(ascii: "{"):
                depth += 1
                if depth > PluginFrameCodec.maximumNestingDepth { return false }
            case UInt8(ascii: "]"), UInt8(ascii: "}"): depth -= 1
            default: break
            }
        }
        return true
    }

    private func bodyLength(header: Data) throws(PluginFrameError) -> Int {
        let prefix = "Content-Length: "
        guard header.count <= Self.maximumHeaderByteCount,
              let text = String(data: header, encoding: .ascii),
              text.hasPrefix(prefix),
              let length = Int(text.dropFirst(prefix.count)),
              length >= 0 else {
            throw .malformedHeader
        }
        guard length <= PluginFrameCodec.maximumBodyByteCount else { throw .frameTooLarge }
        return length
    }
}
