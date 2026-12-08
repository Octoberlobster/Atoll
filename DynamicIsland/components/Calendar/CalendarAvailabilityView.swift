import AppKit
import SwiftUI

/// An unavailable EventKit store is not an empty day.
struct CalendarAvailabilityView: View {
    @ObservedObject private var manager = CalendarManager.shared

    var body: some View {
        VStack(spacing: 6) {
            if manager.isLoadingCalendars || !manager.hasLoadedCalendars {
                ProgressView().controlSize(.small)
                Text("Loading calendars…").font(.caption)
            } else if !manager.hasCalendarAccess {
                Text("Calendar access is required.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Allow Calendar Access") {
                    if manager.calendarAuthorizationStatus == .notDetermined {
                        Task { await manager.checkCalendarAuthorization() }
                    } else if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .font(.caption)
            } else {
                Text("No calendars available. Refresh to reconnect to Apple Calendar.")
                    .font(.caption).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button("Refresh Calendar") {
                    Task { await manager.refreshCalendarConnection() }
                }
                .font(.caption)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
