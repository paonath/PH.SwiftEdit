import Foundation
import Testing
import SwiftEditPluginProtocol

/// REQ-004: bounded `Content-Length` framing.
@Suite("PluginFrameCodecTests")
struct PluginFrameCodecTests {

    private static func frame(header: String, body: [UInt8]) -> Data {
        Data(header.utf8) + Data(body)
    }

    @Test("P1: two frames delivered in five chunks produce two messages in order")
    func p1SplitFramesReassembled() throws {
        let first = PluginMessage(id: 1, method: "action.invoke", params: ["action": "fixture.echo", "text": "é"])
        let second = PluginMessage(id: 1, result: ["ok": true, "count": 2, "items": [1.5, nil]])
        let stream = try PluginFrameCodec.encode(first) + PluginFrameCodec.encode(second)
        let cuts = [0, 7, 21, stream.count / 2, stream.count - 3, stream.count]
        var decoder = PluginFrameDecoder()

        let messages = try zip(cuts, cuts.dropFirst()).flatMap { try decoder.consume(stream[$0..<$1]) }

        #expect(messages == [first, second])
    }

    @Test("N1 [Security]: an oversized, malformed or non-UTF-8 frame is rejected", arguments: [
        (frame(header: "Content-Length: 1073741824\r\n\r\n", body: []), PluginFrameError.frameTooLarge),
        (frame(header: "Content-Length: 4194305\r\n\r\n", body: []), PluginFrameError.frameTooLarge),
        (frame(header: "Content-Type: x\r\n\r\n", body: []), PluginFrameError.malformedHeader),
        (frame(header: "Content-Length: -1\r\n\r\n", body: []), PluginFrameError.malformedHeader),
        (frame(header: String(repeating: "x", count: 200), body: []), PluginFrameError.malformedHeader),
        (frame(header: "Content-Length: 2\r\n\r\n", body: [0xFF, 0xFE]), PluginFrameError.invalidEncoding),
        (frame(header: "Content-Length: 2\r\n\r\n", body: Array("[]".utf8)), PluginFrameError.malformedMessage),
    ])
    func n1BadFrameRejected(data: Data, expected: PluginFrameError) {
        var decoder = PluginFrameDecoder()

        #expect(throws: expected) { try decoder.consume(data) }
    }

    @Test("N1 [Security]: a message above 4 MiB is not encoded")
    func n1OversizedMessageNotEncoded() {
        let message = PluginMessage(method: "log", params: .string(String(repeating: "a", count: 4 * 1024 * 1024)))

        #expect(throws: PluginFrameError.frameTooLarge) { try PluginFrameCodec.encode(message) }
    }
}
