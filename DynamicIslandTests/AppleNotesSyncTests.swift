import AppKit
import XCTest
@testable import Atoll

@MainActor
final class AppleNotesSyncTests: XCTestCase {
    final class Store {
        var enabled = true
        var notes: [NoteItem] = []
        var deletions: [String] = []
        var lastSync: Date?
    }

    final class Transport: AppleNotesTransport {
        var remote: [RemoteAppleNote] = []
        var saves = 0
        var fetches = 0
        var deletes: [String] = []
        var failSaveNumber: Int?
        var failDelete = false
        var duringSave: (() -> Void)?
        var duringFetch: (() -> Void)?

        func fetchNotes() async throws -> [RemoteAppleNote] {
            fetches += 1
            let action = duringFetch
            duringFetch = nil
            action?()
            await Task.yield()
            return remote
        }

        func save(_ note: NoteItem, replacing old: RemoteAppleNote?) async throws -> RemoteAppleNote {
            saves += 1
            if saves == failSaveNumber { throw TestError.failed }
            let action = duringSave
            duringSave = nil
            action?()
            await Task.yield()
            let result = RemoteAppleNote(
                id: old?.id ?? "remote-\(saves)", title: note.title, content: note.content,
                creationDate: note.creationDate, modificationDate: Date(), atollId: note.id
            )
            remote.removeAll { $0.id == result.id }
            remote.append(result)
            return result
        }

        func delete(id: String) async throws {
            if failDelete { throw TestError.failed }
            deletes.append(id)
            remote.removeAll { $0.id == id }
        }
    }

    enum TestError: Error { case failed }

    func manager(_ store: Store, _ transport: Transport) -> AppleNotesSyncManager {
        AppleNotesSyncManager(
            transport: transport, isEnabled: { store.enabled },
            readNotes: { store.notes }, writeNotes: { store.notes = $0 },
            readDeletions: { store.deletions }, writeDeletions: { store.deletions = $0 },
            didSync: { store.lastSync = $0 }
        )
    }

    func local(_ content: String = "original") -> NoteItem {
        NoteItem(title: "測試標題", content: content, creationDate: Date(), colorIndex: 0)
    }

    func remote(_ note: NoteItem, content: String? = nil) -> RemoteAppleNote {
        RemoteAppleNote(id: "remote", title: note.title, content: content ?? note.content,
                        creationDate: note.creationDate, modificationDate: Date(), atollId: note.id)
    }

    func testRepeatedSyncCreatesOnlyOneRemoteNote() async {
        let store = Store(), transport = Transport()
        store.notes = [local()]
        let sut = manager(store, transport)
        await sut.sync()
        await sut.sync()
        XCTAssertEqual(transport.saves, 1)
        XCTAssertEqual(store.notes.count, 1)
        XCTAssertEqual(store.notes[0].appleNotesId, "remote-1")
        XCTAssertNotNil(store.lastSync)
    }

    func testRemoteEditUpdatesUnchangedLocalNote() async {
        let store = Store(), transport = Transport()
        var note = local()
        let original = remote(note)
        note.appleNotesId = original.id
        note.appleNotesSyncSnapshot = original.snapshot
        store.notes = [note]
        transport.remote = [remote(note, content: "在 Apple 備忘錄修改")]
        await manager(store, transport).sync()
        XCTAssertEqual(store.notes.count, 1)
        XCTAssertEqual(store.notes[0].content, "在 Apple 備忘錄修改")
        XCTAssertEqual(transport.saves, 0)
    }

    func testConcurrentEditsKeepBothVersions() async {
        let store = Store(), transport = Transport()
        var note = local()
        let original = remote(note)
        note.appleNotesId = original.id
        note.appleNotesSyncSnapshot = original.snapshot
        note.content = "local edit"
        store.notes = [note]
        transport.remote = [remote(note, content: "remote edit")]
        let sut = manager(store, transport)
        await sut.sync()
        XCTAssertEqual(Set(store.notes.map(\.content)), ["local edit", "remote edit"])
        XCTAssertEqual(store.notes.count, 2)
        XCTAssertEqual(transport.saves, 1)
        await sut.sync()
        XCTAssertEqual(store.notes.count, 2)
    }

    func testMissingOrLockedRemoteKeepsLocalCopy() async {
        let store = Store(), transport = Transport()
        var note = local()
        note.appleNotesId = "missing-or-locked"
        store.notes = [note]
        await manager(store, transport).sync()
        XCTAssertEqual(store.notes, [note])
        XCTAssertEqual(transport.saves, 0)
    }

    func testPartialFailureDoesNotDuplicateEarlierCreation() async {
        let store = Store(), transport = Transport()
        store.notes = [local("one"), local("two")]
        transport.failSaveNumber = 2
        let sut = manager(store, transport)
        await sut.sync()
        XCTAssertEqual(store.notes[0].appleNotesId, "remote-1")
        XCTAssertNil(store.notes[1].appleNotesId)
        XCTAssertNotNil(sut.lastError)
        XCTAssertNil(store.lastSync)
        await sut.sync()
        XCTAssertEqual(transport.remote.count, 2)
        XCTAssertEqual(transport.saves, 3)
        XCTAssertNil(sut.lastError)
    }

    func testFailedDeletionRetriesWithoutReimporting() async {
        let store = Store(), transport = Transport()
        transport.remote = [remote(local())]
        store.deletions = ["remote"]
        transport.failDelete = true
        let sut = manager(store, transport)
        await sut.sync()
        XCTAssertEqual(store.deletions, ["remote"])
        XCTAssertTrue(store.notes.isEmpty)
        transport.failDelete = false
        await sut.sync()
        XCTAssertTrue(store.deletions.isEmpty)
        XCTAssertTrue(store.notes.isEmpty)
        XCTAssertEqual(transport.deletes, ["remote"])
    }

    func testDeletingDuringCreationDoesNotResurrectNote() async {
        let store = Store(), transport = Transport()
        store.notes = [local()]
        let sut = manager(store, transport)
        transport.duringSave = { store.notes.removeAll() }
        await sut.sync()
        XCTAssertTrue(store.notes.isEmpty)
        XCTAssertTrue(transport.remote.isEmpty)
        XCTAssertEqual(transport.deletes, ["remote-1"])
    }

    func testEditingDuringCreationKeepsLatestTextAndQueuesNextPass() async {
        let store = Store(), transport = Transport()
        store.notes = [local()]
        let sut = manager(store, transport)
        transport.duringSave = {
            store.notes[0].content = "new edit while awaiting Apple Events"
            sut.requestSync()
        }
        await sut.sync()
        XCTAssertEqual(transport.saves, 2)
        XCTAssertEqual(transport.remote.count, 1)
        XCTAssertEqual(store.notes[0].content, "new edit while awaiting Apple Events")
        XCTAssertEqual(transport.remote[0].content, store.notes[0].content)
    }

    func testOpenEditorDefersSyncUntilClosed() async {
        let store = Store(), transport = Transport()
        store.notes = [local()]
        let sut = manager(store, transport)
        sut.editingNoteID = store.notes[0].id
        await sut.sync()
        XCTAssertEqual(transport.saves, 0)
        sut.editingNoteID = nil
        await sut.sync()
        XCTAssertEqual(transport.saves, 1)
    }

    func testDisableWhileFetchingDoesNotImportOrWrite() async {
        let store = Store(), transport = Transport()
        transport.remote = [remote(local())]
        transport.duringFetch = { store.enabled = false }
        await manager(store, transport).sync()
        XCTAssertTrue(store.notes.isEmpty)
        XCTAssertEqual(transport.saves, 0)
        XCTAssertNil(store.lastSync)
    }

    func testDescriptorRoundTripPreservesUnicodeSeparatorsWhitespaceAndDates() throws {
        let record = NSAppleEventDescriptor.list()
        let date = Date(timeIntervalSince1970: 1_735_689_600)
        let fields: [NSAppleEventDescriptor] = [
            .init(string: "remote"), .init(string: "標題␟␞"),
            .init(string: "標題␟␞\n  內容␟␞\n\n"),
            .init(date: date), .init(date: date), .init(string: "<div>標題␟␞</div>")
        ]
        for (index, field) in fields.enumerated() { record.insert(field, at: index + 1) }
        let parsed = try AppleNotesScriptTransport.parseRecord(record)
        XCTAssertEqual(parsed.title, "標題␟␞")
        XCTAssertEqual(parsed.content, "  內容␟␞\n")
        XCTAssertEqual(parsed.modificationDate, date)
    }

    func testDuplicateRemoteIDsImportOnlyNewestVersion() async {
        let store = Store(), transport = Transport()
        let note = local()
        let old = RemoteAppleNote(id: "same", title: note.title, content: "old",
                                  creationDate: .distantPast, modificationDate: .distantPast, atollId: nil)
        let new = RemoteAppleNote(id: "same", title: note.title, content: "new",
                                  creationDate: .distantPast, modificationDate: Date(), atollId: nil)
        transport.remote = [old, new]
        await manager(store, transport).sync()
        XCTAssertEqual(store.notes.map(\.content), ["new"])
    }

    func testWindowsLineEndingsDoNotCauseRepeatedWrites() async {
        let store = Store(), transport = Transport()
        var note = local("one\r\ntwo")
        note.appleNotesId = "remote"
        note.appleNotesSyncSnapshot = AppleNotesSyncSnapshot(title: note.title, content: "one\ntwo")
        store.notes = [note]
        transport.remote = [remote(note, content: "one\ntwo")]
        await manager(store, transport).sync()
        XCTAssertEqual(transport.saves, 0)
        XCTAssertEqual(store.notes[0].content, "one\r\ntwo")
    }

    func testSyncMetadataRoundTripsAndOlderNotesStillDecode() throws {
        var note = local()
        let legacy = try JSONEncoder().encode(note)
        XCTAssertNil(try JSONDecoder().decode(NoteItem.self, from: legacy).appleNotesSyncSnapshot)
        note.appleNotesSyncSnapshot = remote(note).snapshot
        let data = try JSONEncoder().encode(note)
        XCTAssertEqual(try JSONDecoder().decode(NoteItem.self, from: data), note)
    }

    func testMalformedDescriptorFailsInsteadOfTreatingNoteAsDeleted() {
        XCTAssertThrowsError(try AppleNotesScriptTransport.parseRecord(.list()))
    }

    func testHTMLIncludesTitleAndEscapesUserContent() {
        var note = local("<script> & \"hello\"\n下一行")
        note.title = "Title <&>"
        let html = AppleNotesScriptTransport.htmlBody(for: note)
        XCTAssertTrue(html.hasPrefix("<div>Title &lt;&amp;&gt;</div>"))
        XCTAssertTrue(html.contains("&lt;script&gt; &amp; &quot;hello&quot;"))
        XCTAssertTrue(html.contains("<div>下一行</div>"))
    }

    func testGeneratedAppleScriptsCompileWithoutExecutingNotes() {
        let note = local("引號 \" slash \\ newline\n␟␞")
        let scripts = [
            AppleNotesScriptTransport.fetchScript,
            AppleNotesScriptTransport.saveScript(note, replacing: nil),
            AppleNotesScriptTransport.saveScript(note, replacing: remote(note)),
            AppleNotesScriptTransport.deleteScript(id: "id-\"-\\")
        ]
        for source in scripts {
            var error: NSDictionary?
            let compiled = NSAppleScript(source: source)?.compileAndReturnError(&error)
            XCTAssertEqual(compiled, true, "\(error ?? [:])")
        }
    }
}
