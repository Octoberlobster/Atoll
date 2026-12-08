import AppKit
import EventKit
import SwiftUI

/// An independent calendar destination. Home keeps its existing compact agenda.
struct NotchCalendarView: View {
    @EnvironmentObject private var vm: DynamicIslandViewModel
    @State private var authorizationStatus = EKEventStore.authorizationStatus(for: .event)
    @State private var interactionToken = UUID()

    private var hasAccess: Bool {
        authorizationStatus == .fullAccess || authorizationStatus == .authorized
    }

    var body: some View {
        Group {
            if hasAccess {
                StandaloneCalendarView(includesReminders: false)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "calendar")
                        .font(.system(size: 30)).foregroundStyle(.cyan)
                    Text("Calendar").font(.headline)
                    Text("Allow Calendar access to see your events. Reminders has its own tab.")
                        .font(.caption).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    if authorizationStatus == .notDetermined {
                        Button("Allow Calendar Access") {
                            Task {
                                await CalendarManager.shared.checkCalendarAuthorization()
                                authorizationStatus = EKEventStore.authorizationStatus(for: .event)
                            }
                        }
                        .buttonStyle(.borderedProminent)
                    } else {
                        Button("Open Calendar Settings") {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task { await refreshAuthorization() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await refreshAuthorization() }
        }
        .onHover { inside in
            vm.isHoveringCalendar = inside
            vm.setScrollGestureSuppression(inside, token: interactionToken)
        }
        .onDisappear {
            vm.isHoveringCalendar = false
            vm.setScrollGestureSuppression(false, token: interactionToken)
        }
    }

    private func refreshAuthorization() async {
        authorizationStatus = EKEventStore.authorizationStatus(for: .event)
        if hasAccess {
            await CalendarManager.shared.checkCalendarAuthorization()
        }
    }
}
