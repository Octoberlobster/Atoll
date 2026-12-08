import AppKit
import Combine
import EventKit
import SwiftUI

struct NotchRemindersView: View {
    @EnvironmentObject private var vm: DynamicIslandViewModel
    @ObservedObject private var manager = AppleRemindersManager.shared
    @State private var filter: AppleReminderFilter = .pending
    @State private var selectedListID = ""
    @State private var search = ""
    @State private var isCreating = false
    @State private var draft = AppleReminderDraft()
    @State private var hasDate = false
    @State private var date = Date().addingTimeInterval(3600)
    @State private var interactionToken = UUID()
    @FocusState private var titleFocused: Bool

    private var visibleItems: [AppleReminderItem] {
        manager.items.filter {
            filter.includes($0)
                && (selectedListID.isEmpty || $0.listID == selectedListID)
                && (search.isEmpty || $0.title.localizedCaseInsensitiveContains(search)
                    || $0.notes.localizedCaseInsensitiveContains(search))
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if let error = manager.lastError {
                Text(error).font(.caption).foregroundStyle(.orange)
                    .lineLimit(2).help(error)
            }
            if !manager.hasAccess {
                accessView
            } else if isCreating {
                editor
            } else {
                reminderList
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task {
            await manager.refresh()
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(30)) }
                catch { return }
                await manager.refresh()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)
            .debounce(for: .milliseconds(350), scheduler: RunLoop.main)) { _ in
                Task { await manager.refresh() }
            }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await manager.refresh() }
        }
        .onChange(of: isCreating) { _, creating in
            vm.setAutoCloseSuppression(creating, token: interactionToken)
        }
        .onChange(of: manager.lists) { _, lists in
            if !selectedListID.isEmpty && !lists.contains(where: { $0.id == selectedListID }) {
                selectedListID = ""
            }
        }
        .onHover { vm.setScrollGestureSuppression($0, token: interactionToken) }
        .onDisappear {
            vm.setAutoCloseSuppression(false, token: interactionToken)
            vm.setScrollGestureSuppression(false, token: interactionToken)
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Label("Reminders", systemImage: "checklist")
                .font(.system(size: 16, weight: .semibold, design: .rounded))
            if manager.isLoading { ProgressView().controlSize(.small) }
            Spacer()
            Button { openReminders() } label: { Image(systemName: "arrow.up.forward.app") }
                .help("Open Apple Reminders")
            Button { Task { await manager.refresh() } } label: { Image(systemName: "arrow.clockwise") }
                .disabled(manager.isLoading || manager.isSaving).help("Refresh reminders")
            if manager.hasAccess && !isCreating {
                Button {
                    draft = AppleReminderDraft()
                    draft.listID = manager.writableLists.first(where: { $0.id == selectedListID })?.id
                        ?? manager.preferredListID ?? ""
                    hasDate = false
                    date = Date().addingTimeInterval(3600)
                    isCreating = true
                    titleFocused = true
                } label: { Image(systemName: "plus") }
                .disabled(manager.writableLists.isEmpty || manager.isSaving)
                .help("New reminder")
            }
        }
        .buttonStyle(.plain)
    }

    private var accessView: some View {
        VStack(spacing: 12) {
            Spacer(minLength: 0)
            Image(systemName: "checklist").font(.system(size: 30)).foregroundStyle(.blue)
            Text("Connect Apple Reminders").font(.headline)
            Text("View your lists, add reminders, and mark them complete in Atoll. Changes also appear in Apple Reminders.")
                .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
                .frame(maxWidth: 380)
            if manager.authorizationStatus == .notDetermined {
                Button("Allow Reminders Access") { Task { await manager.requestAccess() } }
                    .buttonStyle(.borderedProminent)
            } else {
                Button("Open Reminders Settings") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(.borderedProminent)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var reminderList: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Picker("Reminder status", selection: $filter) {
                    ForEach(AppleReminderFilter.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden()
                Picker("Reminder list", selection: $selectedListID) {
                    Text("All reminder lists").tag("")
                    ForEach(manager.lists) { Text("\($0.title) · \($0.account)").tag($0.id) }
                }
                .labelsHidden().frame(maxWidth: 190)
            }
            TextField("Search reminders…", text: $search).textFieldStyle(.roundedBorder)
            if manager.lists.isEmpty && !manager.isLoading {
                emptyState("Create a list in Apple Reminders, then refresh to get started.")
            } else if visibleItems.isEmpty {
                emptyState("No reminders in this view.")
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(visibleItems) { item in reminderRow(item) }
                    }
                }
            }
        }
    }

    private func emptyState(_ message: LocalizedStringKey) -> some View {
        VStack(spacing: 8) {
            Spacer(minLength: 0)
            Image(systemName: "checkmark.circle").font(.title2).foregroundStyle(.secondary)
            Text(message).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Spacer(minLength: 0)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func reminderRow(_ item: AppleReminderItem) -> some View {
        let list = manager.lists.first(where: { $0.id == item.listID })
        return HStack(alignment: .top, spacing: 10) {
            Button {
                Task { await manager.setCompleted(item, completed: !item.isCompleted) }
            } label: {
                Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20)).foregroundStyle(item.isCompleted ? .blue : .secondary)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .disabled(manager.isSaving || list?.isWritable != true)
            .accessibilityLabel(item.isCompleted ? Text("Mark incomplete") : Text("Mark complete"))
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title).font(.system(size: 13, weight: .medium))
                    .strikethrough(item.isCompleted).lineLimit(2).help(item.title)
                HStack(spacing: 8) {
                    if let list { Text(list.title).lineLimit(1) }
                    if let due = item.dueDate {
                        Text(due, format: item.hasDueTime
                             ? .dateTime.month().day().hour().minute() : .dateTime.month().day())
                            .foregroundStyle(item.isOverdue(at: Date()) ? .red : .secondary)
                    }
                }.font(.caption2).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
    }

    private var editor: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                TextField("Reminder title", text: $draft.title).textFieldStyle(.roundedBorder)
                    .focused($titleFocused)
                TextField("Reminder details (optional)", text: $draft.notes, axis: .vertical)
                    .lineLimit(2...3).textFieldStyle(.roundedBorder)
                Picker("Reminder list", selection: $draft.listID) {
                    ForEach(manager.writableLists) { Text("\($0.title) · \($0.account)").tag($0.id) }
                }
                HStack {
                    Toggle("Due date", isOn: $hasDate).toggleStyle(.checkbox)
                    if hasDate {
                        DatePicker("Due date", selection: $date, displayedComponents: .date).labelsHidden()
                        Toggle("Include time", isOn: $draft.includesTime).toggleStyle(.checkbox)
                        if draft.includesTime {
                            DatePicker("Due time", selection: $date, displayedComponents: .hourAndMinute).labelsHidden()
                        }
                    }
                }
                Text("Timed reminders use Apple Reminders notifications, even when Atoll is closed.")
                    .font(.caption).foregroundStyle(.secondary)
                HStack {
                    Button("Cancel") { isCreating = false }.disabled(manager.isSaving)
                    Spacer()
                    if manager.isSaving { ProgressView().controlSize(.small) }
                    Button("Add Reminder") {
                        var submitted = draft
                        submitted.dueDate = hasDate ? date : nil
                        Task {
                            if await manager.create(submitted) {
                                isCreating = false
                                filter = .pending
                                selectedListID = submitted.listID
                                search = ""
                            }
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(manager.isSaving || draft.trimmedTitle.isEmpty
                              || !manager.writableLists.contains(where: { $0.id == draft.listID }))
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func openReminders() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.reminders") {
            NSWorkspace.shared.openApplication(at: url, configuration: .init())
        }
    }
}
