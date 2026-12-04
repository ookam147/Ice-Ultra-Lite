//
//  MenuBarSearchMessage.swift
//  Ice
//

import Foundation

/// The messages exchanged between Ice and its search process.
///
/// Search runs in a short-lived child process, so that the frameworks loaded
/// by text input, app icons and window drawing are returned to the system
/// when search closes. Each message is a single line of JSON.
enum MenuBarSearchMessage {
    /// The command line argument that starts the search process.
    static let argument = "--menu-bar-search"

    /// A searchable menu bar item.
    struct Item: Codable {
        let windowID: UInt32
        let ownerPID: Int32
        let title: String

        var identity: MenuBarSearchIdentity {
            MenuBarSearchIdentity(windowID: windowID, ownerPID: ownerPID)
        }
    }

    /// A section of searchable menu bar items, in display order.
    struct Section: Codable {
        let title: String
        let items: [Item]
    }

    /// Sent from Ice to the search process when it starts, and again when
    /// applications launch or quit.
    struct Snapshot: Codable {
        let sections: [Section]
    }

    /// Sent from the search process to Ice when the user opens an item.
    struct Selection: Codable {
        let windowID: UInt32
        let ownerPID: Int32

        var identity: MenuBarSearchIdentity {
            MenuBarSearchIdentity(windowID: windowID, ownerPID: ownerPID)
        }
    }

    /// Encodes a message as a line of JSON.
    static func encode<Message: Encodable>(_ message: Message) -> Data? {
        guard var data = try? JSONEncoder().encode(message) else {
            return nil
        }
        data.append(0x0A)
        return data
    }

    /// Splits complete lines off the front of the buffer and decodes them.
    static func decodeLines<Message: Decodable>(_ type: Message.Type, from buffer: inout Data) -> [Message] {
        var messages = [Message]()
        while let newline = buffer.firstIndex(of: 0x0A) {
            let line = buffer[buffer.startIndex..<newline]
            buffer.removeSubrange(buffer.startIndex...newline)
            if let message = try? JSONDecoder().decode(type, from: line) {
                messages.append(message)
            }
        }
        return messages
    }
}
