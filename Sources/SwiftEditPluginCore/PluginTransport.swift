import Foundation
import SwiftEditPluginProtocol

/// The message channel between a plugin and the host.
public protocol PluginTransport: AnyObject {
    /// Next host message, blocking; `nil` when the channel is closed or corrupt.
    func receive() -> PluginMessage?
    func send(_ message: PluginMessage)
}

/// Framed messages over the two descriptors the helper passes to the plugin.
final class DescriptorPluginTransport: PluginTransport {
    private let input: FileHandle
    private let output: FileHandle
    private var decoder = PluginFrameDecoder()
    private var pending: [PluginMessage] = []

    init(input: Int32, output: Int32) {
        self.input = FileHandle(fileDescriptor: input, closeOnDealloc: false)
        self.output = FileHandle(fileDescriptor: output, closeOnDealloc: false)
    }

    func receive() -> PluginMessage? {
        while pending.isEmpty {
            let chunk = input.availableData
            guard !chunk.isEmpty, let messages = try? decoder.consume(chunk) else { return nil }
            pending = messages
        }
        return pending.removeFirst()
    }

    /// A response too large to frame is replaced by an error so the host request still ends.
    func send(_ message: PluginMessage) {
        var frame = try? PluginFrameCodec.encode(message)
        if frame == nil, message.method == nil {
            let failure = PluginErrorPayload(code: .pluginError, message: "response too large")
            frame = try? PluginFrameCodec.encode(PluginMessage(id: message.id, error: failure))
        }
        if let frame {
            try? output.write(contentsOf: frame)
        }
    }
}
