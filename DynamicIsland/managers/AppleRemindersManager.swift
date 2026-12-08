import AppKit
import Combine
import EventKit

struct AppleReminderList: Identifiable, Equatable {
    let id: String
    let title: String
    let account: String
    let isWritable: Bool
}

struct AppleReminderItem: Identifiable, Equatable {
    let id: String
    let title: String
    let notes: String
    let listID: String
    let dueDate: Date?
    let hasDueTime: Bool
    var isCompleted: Bool

    func isOverdue(at now: Date, calendar: Calendar = .current) -> Bool {
        guard !isCompleted, let dueDate else { return false }
        return dueDate < (hasDueTime ? now : calendar.startOfDay(for: now))
    }
}

struct AppleReminderDraft {
    var title = ""
    var notes = ""
    var listID = ""
    var dueDate: Date?
    var includesTime = false

    var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    func dateComponents(calendar: Calendar = .current) -> DateComponents? {
        guard let dueDate else { return nil }
        var fields: Set<Calendar.Component> = [.year, .month, .day]
        if includesTime { fields.formUnion([.hour, .minute]) }
        var components = calendar.dateComponents(fields, from: dueDate)
        components.calendar = calendar
        if includesTime { components.timeZone = calendar.timeZone }
        return components
    }
}

enum AppleReminderFilter: String, CaseIterable, Identifiable {
    case pending, today, completed
    var id: Self { self }
    var title: String {
        switch self {
        case .pending: return String(localized: "Pending reminders")
        case .today: return String(localized: "Today's reminders")
        case .completed: return String(localized: "Completed reminders")
        }
    }

    func includes(_ item: AppleReminderItem, now: Date = Date(), calendar: Calendar = .current) -> Bool {
        switch self {
        case .pending: return !item.isCompleted
        case .today:
            return !item.isCompleted && item.dueDate.map { calendar.isDate($0, inSameDayAs: now) } == true
        case .completed: return item.isCompleted
        }
    }
}

enum AppleRemindersError: LocalizedError {
    case accessDenied, emptyTitle, unavailableList, unavailableReminder, fetchFailed
    var errorDescription: String? {
        switch self {
        case .accessDenied: return String(localized: "Allow Atoll to access Reminders in System Settings → Privacy & Security → Reminders.")
        case .emptyTitle: return String(localized: "Enter a reminder title.")
        case .unavailableList: return String(localized: "Choose a writable list in Apple Reminders, then refresh.")
        case .unavailableReminder: return String(localized: "This reminder is no longer available. Refresh the list.")
        case .fetchFailed: return String(localized: "Apple Reminders could not be loaded. Your existing reminders have been kept. Try again.")
        }
    }
}

@MainActor
protocol AppleRemindersRepository {
    var authorizationStatus: EKAuthorizationStatus { get }
    var defaultListID: String? { get }
    func requestAccess() async throws -> Bool
    func lists() -> [AppleReminderList]
    func fetch() async throws -> [AppleReminderItem]
    func create(_ draft: AppleReminderDraft) async throws
    func setCompleted(id: String, completed: Bool) async throws
}

@MainActor
final class EventKitRemindersRepository: AppleRemindersRepository {
    private let store = EKEventStore()
    var authorizationStatus: EKAuthorizationStatus { EKEventStore.authorizationStatus(for: .reminder) }
    var defaultListID: String? { store.defaultCalendarForNewReminders()?.calendarIdentifier }

    func requestAccess() async throws -> Bool { try await store.requestFullAccessToReminders() }

    func lists() -> [AppleReminderList] {
        store.calendars(for: .reminder).map {
            AppleReminderList(id: $0.calendarIdentifier, title: $0.title,
                              account: $0.source.title, isWritable: $0.allowsContentModifications)
        }.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    func fetch() async throws -> [AppleReminderItem] {
        guard authorizationStatus == .fullAccess else { throw AppleRemindersError.accessDenied }
        let predicate = store.predicateForReminders(in: nil)
        let reminders: [EKReminder]? = await withCheckedContinuation { continuation in
            store.fetchReminders(matching: predicate) { continuation.resume(returning: $0) }
        }
        guard let reminders else { throw AppleRemindersError.fetchFailed }
        return reminders.compactMap { reminder in
            guard let list = reminder.calendar else { return nil }
            let components = reminder.dueDateComponents
            let dueDate = components.flatMap { ($0.calendar ?? Calendar.current).date(from: $0) }
            return AppleReminderItem(
                id: reminder.calendarItemIdentifier, title: reminder.title ?? "",
                notes: reminder.notes ?? "", listID: list.calendarIdentifier,
                dueDate: dueDate, hasDueTime: components?.hour != nil,
                isCompleted: reminder.isCompleted
            )
        }
    }

    func create(_ draft: AppleReminderDraft) async throws {
        guard authorizationStatus == .fullAccess else { throw AppleRemindersError.accessDenied }
        guard !draft.trimmedTitle.isEmpty else { throw AppleRemindersError.emptyTitle }
        guard let list = store.calendars(for: .reminder).first(where: { $0.calendarIdentifier == draft.listID }),
              list.allowsContentModifications else { throw AppleRemindersError.unavailableList }
        let reminder = EKReminder(eventStore: store)
        reminder.calendar = list
        reminder.title = draft.trimmedTitle
        reminder.notes = draft.notes.isEmpty ? nil : draft.notes
        reminder.dueDateComponents = draft.dateComponents()
        if let date = draft.dueDate, draft.includesTime {
            reminder.addAlarm(EKAlarm(absoluteDate: date))
        }
        try store.save(reminder, commit: true)
    }

    func setCompleted(id: String, completed: Bool) async throws {
        guard authorizationStatus == .fullAccess else { throw AppleRemindersError.accessDenied }
        guard let reminder = store.calendarItem(withIdentifier: id) as? EKReminder else {
            throw AppleRemindersError.unavailableReminder
        }
        guard reminder.calendar.allowsContentModifications else { throw AppleRemindersError.unavailableList }
        let previous = reminder.isCompleted
        reminder.isCompleted = completed
        do { try store.save(reminder, commit: true) }
        catch {
            reminder.isCompleted = previous
            throw error
        }
    }
}

@MainActor
final class AppleRemindersManager: ObservableObject {
    static let shared = AppleRemindersManager()
    @Published private(set) var authorizationStatus: EKAuthorizationStatus = .notDetermined
    @Published private(set) var lists: [AppleReminderList] = []
    @Published private(set) var items: [AppleReminderItem] = []
    @Published private(set) var isLoading = false
    @Published private(set) var isSaving = false
    @Published private(set) var lastError: String?
    var hasAccess: Bool { authorizationStatus == .fullAccess }
    var writableLists: [AppleReminderList] { lists.filter(\.isWritable) }
    var preferredListID: String? {
        writableLists.first(where: { $0.id == repository.defaultListID })?.id ?? writableLists.first?.id
    }

    private let repository: any AppleRemindersRepository
    private var refreshTask: Task<Void, Never>?
    private var needsRefresh = false
    private var revision = 0

    init(repository: (any AppleRemindersRepository)? = nil) {
        self.repository = repository ?? EventKitRemindersRepository()
        authorizationStatus = self.repository.authorizationStatus
    }

    func requestAccess() async {
        do {
            guard try await repository.requestAccess() else { throw AppleRemindersError.accessDenied }
            await refresh()
        } catch {
            authorizationStatus = repository.authorizationStatus
            lastError = error.localizedDescription
        }
    }

    func refresh() async {
        needsRefresh = true
        if let refreshTask { await refreshTask.value; return }
        isLoading = true
        let task = Task { [weak self] in
            guard let self else { return }
            defer { self.isLoading = false; self.refreshTask = nil }
            while self.needsRefresh {
                self.needsRefresh = false
                self.authorizationStatus = self.repository.authorizationStatus
                guard self.hasAccess else {
                    self.lists = []; self.items = []
                    return
                }
                let revision = self.revision
                do {
                    let lists = self.repository.lists()
                    let fetched = try await self.repository.fetch()
                    guard self.repository.authorizationStatus == .fullAccess else {
                        self.needsRefresh = true
                        continue
                    }
                    guard revision == self.revision else { self.needsRefresh = true; continue }
                    self.lists = lists
                    self.items = fetched.sorted {
                        let lhs = $0.dueDate ?? .distantFuture, rhs = $1.dueDate ?? .distantFuture
                        if lhs != rhs { return lhs < rhs }
                        return $0.title.localizedStandardCompare($1.title) == .orderedAscending
                    }
                    self.lastError = nil
                } catch {
                    self.lastError = error.localizedDescription
                    return
                }
            }
        }
        refreshTask = task
        await task.value
    }

    @discardableResult
    func create(_ draft: AppleReminderDraft) async -> Bool {
        guard !isSaving else { return false }
        guard !draft.trimmedTitle.isEmpty else {
            lastError = AppleRemindersError.emptyTitle.localizedDescription
            return false
        }
        isSaving = true
        defer { isSaving = false }
        do {
            try await repository.create(draft)
            revision += 1
            await refresh()
            // The save succeeded even if refreshing failed: don't submit it twice.
            return true
        } catch { lastError = error.localizedDescription; return false }
    }

    func setCompleted(_ item: AppleReminderItem, completed: Bool) async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await repository.setCompleted(id: item.id, completed: completed)
            revision += 1
            if let index = items.firstIndex(where: { $0.id == item.id }) {
                items[index].isCompleted = completed
            }
            await refresh()
        } catch { lastError = error.localizedDescription }
    }
}
