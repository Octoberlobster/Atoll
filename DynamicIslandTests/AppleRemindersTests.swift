import EventKit
import XCTest
@testable import Atoll

@MainActor
final class AppleRemindersTests: XCTestCase {
    final class Repository: AppleRemindersRepository {
        var authorizationStatus: EKAuthorizationStatus = .fullAccess
        var defaultListID: String? = "list"
        var availableLists = [AppleReminderList(id: "list", title: "待辦", account: "iCloud", isWritable: true)]
        var items: [AppleReminderItem] = []
        var fetchFails = false
        var saveFails = false
        var fetchCount = 0
        var createCount = 0
        var savedDraft: AppleReminderDraft?
        var suspendFetch = false
        var fetchContinuation: CheckedContinuation<Void, Never>?

        func requestAccess() async throws -> Bool { authorizationStatus == .fullAccess }
        func lists() -> [AppleReminderList] { availableLists }
        func fetch() async throws -> [AppleReminderItem] {
            fetchCount += 1
            if fetchFails { throw AppleRemindersError.fetchFailed }
            let snapshot = items
            if suspendFetch {
                suspendFetch = false
                await withCheckedContinuation { fetchContinuation = $0 }
            }
            return snapshot
        }
        func create(_ draft: AppleReminderDraft) async throws {
            if saveFails { throw AppleRemindersError.unavailableList }
            createCount += 1
            savedDraft = draft
            items.append(AppleReminderItem(id: "new-\(createCount)", title: draft.trimmedTitle,
                notes: draft.notes, listID: draft.listID, dueDate: draft.dueDate,
                hasDueTime: draft.includesTime, isCompleted: false))
        }
        func setCompleted(id: String, completed: Bool) async throws {
            if saveFails { throw AppleRemindersError.unavailableReminder }
            if let index = items.firstIndex(where: { $0.id == id }) { items[index].isCompleted = completed }
        }
    }

    func item(_ id: String = "one", due: Date? = nil, timed: Bool = false, completed: Bool = false) -> AppleReminderItem {
        AppleReminderItem(id: id, title: "提醒 \(id)", notes: "", listID: "list",
                          dueDate: due, hasDueTime: timed, isCompleted: completed)
    }

    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Taipei")!
        return calendar
    }

    func testDateOnlyRemindersStayAllDay() {
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 15, minute: 30))!
        var draft = AppleReminderDraft(title: "日期", listID: "list", dueDate: date)
        let day = draft.dateComponents(calendar: calendar)!
        XCTAssertEqual(day.year, 2026)
        XCTAssertEqual(day.day, 8)
        XCTAssertNil(day.hour)
        draft.includesTime = true
        let time = draft.dateComponents(calendar: calendar)!
        XCTAssertEqual(time.hour, 15)
        XCTAssertEqual(time.minute, 30)
        XCTAssertEqual(time.timeZone, calendar.timeZone)
    }

    func testNoDueDateDoesNotInventOne() {
        XCTAssertNil(AppleReminderDraft(title: "沒有日期").dateComponents(calendar: calendar))
    }

    func testAllDayReminderIsNotOverdueUntilNextDay() {
        let day = calendar.date(from: DateComponents(year: 2026, month: 12, day: 8))!
        XCTAssertFalse(item(due: day).isOverdue(at: day.addingTimeInterval(3600 * 23), calendar: calendar))
        XCTAssertTrue(item(due: day).isOverdue(at: day.addingTimeInterval(3600 * 25), calendar: calendar))
        XCTAssertTrue(item(due: day, timed: true).isOverdue(at: day.addingTimeInterval(1), calendar: calendar))
        XCTAssertFalse(item(due: day, completed: true).isOverdue(at: day.addingTimeInterval(3600 * 25), calendar: calendar))
    }

    func testFiltersIncludeUndatedTasksAndSeparateCompleted() {
        let now = Date()
        XCTAssertTrue(AppleReminderFilter.pending.includes(item(), now: now))
        XCTAssertFalse(AppleReminderFilter.today.includes(item(), now: now))
        XCTAssertTrue(AppleReminderFilter.today.includes(item(due: now), now: now))
        XCTAssertFalse(AppleReminderFilter.pending.includes(item(completed: true)))
        XCTAssertTrue(AppleReminderFilter.completed.includes(item(completed: true)))
    }

    func testDeniedAccessDoesNotFetchAndClearsPreviouslyLoadedData() async {
        let repository = Repository()
        repository.items = [item()]
        let manager = AppleRemindersManager(repository: repository)
        await manager.refresh()
        repository.authorizationStatus = .denied
        await manager.refresh()
        XCTAssertFalse(manager.hasAccess)
        XCTAssertTrue(manager.items.isEmpty)
        XCTAssertTrue(manager.lists.isEmpty)
        XCTAssertEqual(repository.fetchCount, 1)
        await manager.requestAccess()
        XCTAssertNotNil(manager.lastError)
    }

    func testFetchFailureKeepsLastLoadedReminders() async {
        let repository = Repository()
        repository.items = [item()]
        let manager = AppleRemindersManager(repository: repository)
        await manager.refresh()
        repository.fetchFails = true
        await manager.refresh()
        XCTAssertEqual(manager.items, [item()])
        XCTAssertNotNil(manager.lastError)
        XCTAssertFalse(manager.isLoading)
    }

    func testCreateUsesChosenAppleListAndRefreshes() async {
        let repository = Repository()
        let manager = AppleRemindersManager(repository: repository)
        let saved = await manager.create(AppleReminderDraft(title: "  買牛奶  ", notes: "兩瓶", listID: "list"))
        XCTAssertTrue(saved)
        XCTAssertEqual(repository.savedDraft?.listID, "list")
        XCTAssertEqual(repository.savedDraft?.notes, "兩瓶")
        XCTAssertEqual(manager.items.first?.title, "買牛奶")
        XCTAssertFalse(manager.isSaving)
    }

    func testBlankTitleNeverCreatesAnAppleReminder() async {
        let repository = Repository()
        let manager = AppleRemindersManager(repository: repository)
        let saved = await manager.create(AppleReminderDraft(title: " \n ", listID: "list"))
        XCTAssertFalse(saved)
        XCTAssertEqual(repository.createCount, 0)
        XCTAssertNotNil(manager.lastError)
    }

    func testFailedSaveReportsFailureWithoutAddingARow() async {
        let repository = Repository()
        repository.saveFails = true
        let manager = AppleRemindersManager(repository: repository)
        let saved = await manager.create(AppleReminderDraft(title: "保留輸入", listID: "list"))
        XCTAssertFalse(saved)
        XCTAssertTrue(manager.items.isEmpty)
        XCTAssertNotNil(manager.lastError)
        XCTAssertFalse(manager.isSaving)
    }

    func testSuccessfulSaveWithFailedRefreshDoesNotInviteDuplicateSubmission() async {
        let repository = Repository()
        repository.fetchFails = true
        let manager = AppleRemindersManager(repository: repository)
        let saved = await manager.create(AppleReminderDraft(title: "已儲存", listID: "list"))
        XCTAssertTrue(saved)
        XCTAssertEqual(repository.createCount, 1)
        XCTAssertNotNil(manager.lastError)
    }

    func testCompletionAndUndoWriteThroughToAppleStore() async {
        let repository = Repository()
        repository.items = [item()]
        let manager = AppleRemindersManager(repository: repository)
        await manager.refresh()
        await manager.setCompleted(manager.items[0], completed: true)
        XCTAssertTrue(repository.items[0].isCompleted)
        XCTAssertTrue(manager.items[0].isCompleted)
        await manager.setCompleted(manager.items[0], completed: false)
        XCTAssertFalse(repository.items[0].isCompleted)
        XCTAssertFalse(manager.items[0].isCompleted)
    }

    func testFailedCompletionKeepsPriorState() async {
        let repository = Repository()
        repository.items = [item()]
        let manager = AppleRemindersManager(repository: repository)
        await manager.refresh()
        repository.saveFails = true
        await manager.setCompleted(manager.items[0], completed: true)
        XCTAssertFalse(manager.items[0].isCompleted)
        XCTAssertNotNil(manager.lastError)
    }

    func testExternalChangesAppearOnRefreshAndUndatedItemsSortLast() async {
        let repository = Repository()
        repository.items = [item("undated"), item("dated", due: Date())]
        let manager = AppleRemindersManager(repository: repository)
        await manager.refresh()
        XCTAssertEqual(manager.items.map(\.id), ["dated", "undated"])
        repository.items = [item("from-apple")]
        await manager.refresh()
        XCTAssertEqual(manager.items.map(\.id), ["from-apple"])
    }

    func testReadOnlyDefaultListFallsBackToWritableList() async {
        let repository = Repository()
        repository.availableLists.insert(AppleReminderList(id: "read-only", title: "共享", account: "iCloud", isWritable: false), at: 0)
        repository.defaultListID = "read-only"
        let manager = AppleRemindersManager(repository: repository)
        await manager.refresh()
        XCTAssertEqual(manager.preferredListID, "list")
        XCTAssertEqual(manager.writableLists.count, 1)
    }

    func testInFlightRefreshDoesNotOverwriteNewlyCreatedReminder() async {
        let repository = Repository()
        repository.suspendFetch = true
        let manager = AppleRemindersManager(repository: repository)
        let refresh = Task { await manager.refresh() }
        for _ in 0..<1000 {
            if repository.fetchContinuation != nil { break }
            await Task.yield()
        }
        XCTAssertNotNil(repository.fetchContinuation)
        let save = Task { await manager.create(AppleReminderDraft(title: "new", listID: "list")) }
        for _ in 0..<1000 {
            if repository.createCount > 0 { break }
            await Task.yield()
        }
        XCTAssertEqual(repository.createCount, 1)
        repository.fetchContinuation?.resume()
        repository.fetchContinuation = nil
        await refresh.value
        let saved = await save.value
        XCTAssertTrue(saved)
        XCTAssertEqual(manager.items.map(\.title), ["new"])
    }
}
