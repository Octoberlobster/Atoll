/*
 * Atoll (DynamicIsland)
 * Copyright (C) 2024-2026 Atoll Contributors
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program. If not, see <https://www.gnu.org/licenses/>.
 */

import AppKit
import Combine
import Defaults

struct AppleNotesSyncSnapshot: Codable, Hashable {
    var title: String
    var content: String
}

struct RemoteAppleNote: Sendable {
    let id: String
    let title: String
    let content: String
    let creationDate: Date
    let modificationDate: Date
    let atollId: UUID?
    var htmlBody: String = ""

    var snapshot: AppleNotesSyncSnapshot {
        AppleNotesSyncSnapshot(title: title, content: content)
    }
}

@MainActor
protocol AppleNotesTransport {
    func fetchNotes() async throws -> [RemoteAppleNote]
    func save(_ note: NoteItem, replacing remote: RemoteAppleNote?) async throws -> RemoteAppleNote
    func delete(id: String) async throws
}

/// Owns persistence as well as the serial sync queue. Views must never write a
/// pre-await snapshot over the store: the user may have edited it in the meantime.
@MainActor
final class AppleNotesSyncManager: ObservableObject {
    static let shared = AppleNotesSyncManager()

    @Published private(set) var isSyncing = false
    @Published private(set) var lastError: String?
    var editingNoteID: UUID?

    private let transport: any AppleNotesTransport
    private let isEnabled: () -> Bool
    private let readNotes: () -> [NoteItem]
    private let writeNotes: ([NoteItem]) -> Void
    private let readDeletions: () -> [String]
    private let writeDeletions: ([String]) -> Void
    private let didSync: (Date) -> Void
    private var syncTask: Task<Void, Never>?
    private var needsSync = false

    init(
        transport: (any AppleNotesTransport)? = nil,
        isEnabled: @escaping () -> Bool = { Defaults[.enableAppleNotesSync] },
        readNotes: @escaping () -> [NoteItem] = { Defaults[.savedNotes] },
        writeNotes: @escaping ([NoteItem]) -> Void = { Defaults[.savedNotes] = $0 },
        readDeletions: @escaping () -> [String] = { Defaults[.appleNotesPendingDeletions] },
        writeDeletions: @escaping ([String]) -> Void = { Defaults[.appleNotesPendingDeletions] = $0 },
        didSync: @escaping (Date) -> Void = { Defaults[.appleNotesLastSyncDate] = $0 }
    ) {
        self.transport = transport ?? AppleNotesScriptTransport()
        self.isEnabled = isEnabled
        self.readNotes = readNotes
        self.writeNotes = writeNotes
        self.readDeletions = readDeletions
        self.writeDeletions = writeDeletions
        self.didSync = didSync
    }

    func requestSync() {
        guard isEnabled() else { return }
        needsSync = true
        guard syncTask == nil else { return }
        isSyncing = true
        syncTask = Task { [weak self] in
            guard let self else { return }
            defer {
                self.isSyncing = false
                self.syncTask = nil
            }
            self.lastError = nil
            do {
                while self.needsSync && self.isEnabled() {
                    self.needsSync = false
                    try await self.syncOnce()
                }
                if self.isEnabled() { self.didSync(Date()) }
            } catch {
                self.lastError = error.localizedDescription
            }
        }
    }

    func sync() async {
        requestSync()
        await syncTask?.value
    }

    /// Tombstones survive failures and restarts, so a failed deletion is not
    /// silently re-imported on the next refresh.
    func queueDeletion(_ note: NoteItem) {
        guard isEnabled(), let id = note.appleNotesId else { return }
        enqueueDeletion(id)
    }

    private func enqueueDeletion(_ id: String) {
        var pending = readDeletions()
        if !pending.contains(id) {
            pending.append(id)
            writeDeletions(pending)
        }
        requestSync()
    }

    private func syncOnce() async throws {
        for id in readDeletions() {
            guard isEnabled() else { return }
            try await transport.delete(id: id)
            writeDeletions(readDeletions().filter { $0 != id })
        }
        guard isEnabled() else { return }
        let fetched = try await transport.fetchNotes()
        guard isEnabled() else { return }
        let remoteByID = Dictionary(fetched.map { ($0.id, $0) }, uniquingKeysWith: {
            $1.modificationDate > $0.modificationDate ? $1 : $0
        })
        let localIDs = readNotes().map(\.id)
        var linkedIDs = Set(readNotes().compactMap(\.appleNotesId))

        for id in localIDs {
            guard isEnabled() else { return }
            guard id != editingNoteID,
                  let local = readNotes().first(where: { $0.id == id }) else { continue }
            let remote = local.appleNotesId.flatMap { remoteByID[$0] }
                ?? remoteByID.values.first(where: { $0.atollId == id })
            if let remote {
                linkedIDs.insert(remote.id)
                guard !readDeletions().contains(remote.id) else { continue }
                let localSnapshot = AppleNotesSyncSnapshot(
                    title: AppleNotesScriptTransport.normalizedTitle(local.title),
                    content: AppleNotesScriptTransport.normalizedContent(local.content)
                )
                if localSnapshot == remote.snapshot {
                    checkpoint(remote, localID: id)
                } else if let baseline = local.appleNotesSyncSnapshot,
                          baseline == remote.snapshot {
                    // Only Atoll changed. Checkpoint after each write, even if a
                    // later note fails, so retries do not duplicate creations.
                    let saved = try await transport.save(local, replacing: remote)
                    checkpoint(saved, localID: id)
                } else {
                    var notes = readNotes()
                    guard let index = notes.firstIndex(where: { $0.id == id }) else { continue }
                    // Both sides changed (or an old link has no baseline).
                    // Keep the local version as a separate, visible note.
                    if local.appleNotesSyncSnapshot != localSnapshot {
                        var copy = local
                        copy.id = UUID()
                        copy.title += " " + String(localized: "(Conflict copy)")
                        copy.appleNotesId = nil
                        copy.appleNotesSyncSnapshot = nil
                        // Each note owns its image file; do not share a deletable file.
                        if let image = local.getImageData() {
                            let filename = "note_image_\(copy.id.uuidString).png"
                            try image.write(to: NoteItem.noteImageDataDirectory.appendingPathComponent(filename))
                            copy.imageFileName = filename
                        } else {
                            copy.imageFileName = nil
                        }
                        notes.append(copy)
                        needsSync = true
                    }
                    notes[index].title = remote.title
                    notes[index].content = remote.content
                    notes[index].modificationDate = remote.modificationDate
                    notes[index].appleNotesId = remote.id
                    notes[index].appleNotesSyncSnapshot = remote.snapshot
                    writeNotes(notes)
                }
            } else if local.appleNotesId == nil {
                let saved = try await transport.save(local, replacing: nil)
                linkedIDs.insert(saved.id)
                checkpoint(saved, localID: id)
            }
            // A missing remote might be locked, moved, or not downloaded yet.
            // Keep its local copy and link instead of inferring a deletion.
        }

        for remote in remoteByID.values {
            guard isEnabled() else { return }
            guard !linkedIDs.contains(remote.id),
                  !readDeletions().contains(remote.id) else { continue }
            if let localID = remote.atollId, localID == editingNoteID { continue }
            var notes = readNotes()
            guard !notes.contains(where: { $0.appleNotesId == remote.id }) else { continue }
            var note = NoteItem(
                title: remote.title, content: remote.content,
                creationDate: remote.creationDate, modificationDate: remote.modificationDate,
                colorIndex: 0, appleNotesId: remote.id
            )
            note.appleNotesSyncSnapshot = remote.snapshot
            notes.append(note)
            writeNotes(notes)
        }
    }

    private func checkpoint(_ remote: RemoteAppleNote, localID: UUID) {
        var notes = readNotes()
        guard let index = notes.firstIndex(where: { $0.id == localID }) else {
            // A note can be deleted while its creation is awaiting Apple Events.
            enqueueDeletion(remote.id)
            return
        }
        notes[index].appleNotesId = remote.id
        notes[index].appleNotesSyncSnapshot = remote.snapshot
        writeNotes(notes)
    }
}
