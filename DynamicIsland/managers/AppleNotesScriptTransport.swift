import AppKit
import Foundation

/// All Apple Events are scoped to the Atoll folder in Notes' default account.
/// Lists and date descriptors avoid delimiter corruption and local-time epochs.
@MainActor
final class AppleNotesScriptTransport: AppleNotesTransport {
    static let folderName = "Atoll"
    private static let scriptQueue = DispatchQueue(label: "com.atoll.notes.applescript")

    static let recordHandler = """
    on noteRecord(n)
        tell application "Notes"
            return {id of n, name of n, plaintext of n, creation date of n, modification date of n, body of n}
        end tell
    end noteRecord
    """

    static let fetchScript = """
    tell application "Notes"
        if not (exists folder "Atoll" of default account) then return {}
        set records to {}
        repeat with n in notes of folder "Atoll" of default account
            if password protected of n is false then
                set end of records to my noteRecord(n)
            end if
        end repeat
        return records
    end tell
    \(recordHandler)
    """

    func fetchNotes() async throws -> [RemoteAppleNote] {
        let result = try await execute(Self.fetchScript)
        guard result.descriptorType == typeAEList else { throw SyncError.invalidResponse }
        guard result.numberOfItems > 0 else { return [] }
        return try (1...result.numberOfItems).map { index in
            guard let item = result.atIndex(index) else { throw SyncError.invalidResponse }
            return try Self.parseRecord(item)
        }
    }

    func save(_ note: NoteItem, replacing remote: RemoteAppleNote?) async throws -> RemoteAppleNote {
        let script = Self.saveScript(note, replacing: remote)
        return try Self.parseRecord(await execute(script))
    }

    static func saveScript(_ note: NoteItem, replacing remote: RemoteAppleNote?) -> String {
        let body = escape(htmlBody(for: note))
        let operation: String
        if let remote {
            operation = """
            if not (exists folder "Atoll" of default account) then error "The Atoll folder is unavailable. Sync again after opening Notes."
            set matches to every note of folder "Atoll" of default account whose id is "\(escape(remote.id))"
            if (count of matches) is 0 then error "This note is unavailable. Open it in Notes and sync again."
            set n to item 1 of matches
            if password protected of n then error "Unlock this note in Notes before syncing."
            if (count of attachments of n) > 0 then error "This note has attachments. Edit it in Apple Notes to preserve them."
            if (body of n) is not "\(escape(remote.htmlBody))" then error "This note changed in Apple Notes during sync. Sync again to keep both versions."
            set body of n to "\(body)"
            """
        } else {
            operation = """
            if not (exists folder "Atoll" of default account) then
                make new folder at default account with properties {name:"Atoll"}
            end if
            set n to make new note at folder "Atoll" of default account with properties {body:"\(body)"}
            """
        }
        return """
        tell application "Notes"
            \(operation)
            return my noteRecord(n)
        end tell
        \(recordHandler)
        """
    }

    func delete(id: String) async throws {
        _ = try await execute(Self.deleteScript(id: id))
    }

    static func deleteScript(id: String) -> String {
        """
        tell application "Notes"
            if not (exists folder "Atoll" of default account) then return
            set matches to every note of folder "Atoll" of default account whose id is "\(escape(id))"
            if (count of matches) > 0 then
                set n to item 1 of matches
                if password protected of n then error "Unlock this note in Notes before deleting it."
                delete n
            end if
        end tell
        """
    }

    static func parseRecord(_ record: NSAppleEventDescriptor) throws -> RemoteAppleNote {
        guard record.numberOfItems == 6,
              let id = record.atIndex(1)?.stringValue, !id.isEmpty,
              let title = record.atIndex(2)?.stringValue,
              let plaintext = record.atIndex(3)?.stringValue,
              let created = record.atIndex(4)?.dateValue,
              let modified = record.atIndex(5)?.dateValue,
              let html = record.atIndex(6)?.stringValue else { throw SyncError.invalidResponse }
        let regex = try NSRegularExpression(pattern: #"<!--atoll:id=([0-9A-Fa-f-]{36})-->"#)
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        let match = regex.firstMatch(in: html, range: range)
        let atollID = match.flatMap { Range($0.range(at: 1), in: html) }
            .flatMap { UUID(uuidString: String(html[$0])) }
        return RemoteAppleNote(
            id: id, title: normalizedTitle(title),
            content: contentFromPlaintext(plaintext, title: title),
            creationDate: created, modificationDate: modified, atollId: atollID,
            htmlBody: html
        )
    }

    static func contentFromPlaintext(_ plaintext: String, title: String) -> String {
        var content = normalizedContent(plaintext)
        // Notes includes its title as the first paragraph and adds a terminal
        // newline. Do not trim whitespace belonging to the user's actual body.
        if content.hasPrefix(title + "\n") {
            content.removeFirst(title.count + 1)
        } else if content == title {
            return ""
        }
        if content.hasSuffix("\n") { content.removeLast() }
        return content
    }

    static func normalizedContent(_ content: String) -> String {
        content.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }

    static func normalizedTitle(_ title: String) -> String {
        let title = title.components(separatedBy: .newlines).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? String(localized: "Untitled Note") : title
    }

    static func htmlBody(for note: NoteItem) -> String {
        func escapedHTML(_ value: String) -> String {
            value.replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
                .replacingOccurrences(of: "\"", with: "&quot;")
        }
        let content = normalizedContent(note.content)
        let body = content.components(separatedBy: "\n").map {
            $0.isEmpty ? "<div><br></div>" : "<div>\(escapedHTML($0))</div>"
        }.joined()
        // Notes derives its name from the first line of the body.
        return "<div>\(escapedHTML(normalizedTitle(note.title)))</div>"
            + body + "<!--atoll:id=\(note.id.uuidString)-->"
    }

    static func escape(_ value: String) -> String {
        value.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\r", with: "\\r")
            .replacingOccurrences(of: "\n", with: "\\n")
    }

    private func execute(_ source: String) async throws -> NSAppleEventDescriptor {
        try await withCheckedThrowingContinuation { continuation in
            Self.scriptQueue.async {
                var error: NSDictionary?
                guard let script = NSAppleScript(source: source) else {
                    continuation.resume(throwing: SyncError.invalidResponse)
                    return
                }
                let result = script.executeAndReturnError(&error)
                if let error {
                    let number = error[NSAppleScript.errorNumber] as? Int
                    let message = error[NSAppleScript.errorMessage] as? String ?? "Apple Notes sync failed."
                    continuation.resume(throwing: number == -1743
                        ? SyncError.automationDenied : SyncError.scriptFailed(message))
                } else {
                    continuation.resume(returning: result)
                }
            }
        }
    }

    enum SyncError: LocalizedError {
        case automationDenied, invalidResponse, scriptFailed(String)

        var errorDescription: String? {
            switch self {
            case .automationDenied:
                return String(localized: "Allow Atoll to control Notes in System Settings → Privacy & Security → Automation.")
            case .invalidResponse:
                return String(localized: "Apple Notes returned an incomplete response. Your local notes have been kept. Try syncing again.")
            case .scriptFailed(let message): return message
            }
        }
    }
}
