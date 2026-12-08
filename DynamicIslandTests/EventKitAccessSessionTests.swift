import EventKit
import XCTest
@testable import Atoll

@MainActor
final class EventKitAccessSessionTests: XCTestCase {
    @MainActor
    final class Connection {
        var statuses: [EKEntityType: EKAuthorizationStatus] = [.event: .fullAccess, .reminder: .notDetermined]
        var requests: [EKEntityType] = []
        var resets = 0
        var fails = false
        var suspend = false
        var continuation: CheckedContinuation<Void, Never>?
        lazy var session = EventKitAccessSession(
            authorization: { self.statuses[$0] ?? .notDetermined },
            request: { type in
                self.requests.append(type)
                if self.suspend {
                    await withCheckedContinuation { self.continuation = $0 }
                }
                if self.fails { throw NSError(domain: "Simulated EventKit connection", code: 1) }
                self.statuses[type] = .fullAccess
                return true
            },
            reset: { self.resets += 1 }
        )
    }

    func testExistingAppAuthorizationStillConnectsAndResetsStore() async {
        let connection = Connection()
        let first = await connection.session.connect(to: .event)
        XCTAssertTrue(first)
        XCTAssertEqual(connection.requests, [.event])
        XCTAssertEqual(connection.resets, 1)
        let next = await connection.session.connect(to: .event)
        XCTAssertTrue(next)
        XCTAssertEqual(connection.requests.count, 1)
    }

    func testBackgroundRefreshDoesNotPromptForReminders() async {
        let connection = Connection()
        let result = await connection.session.connect(to: .reminder)
        XCTAssertFalse(result)
        XCTAssertTrue(connection.requests.isEmpty)
        XCTAssertEqual(connection.resets, 0)
    }

    func testExplicitGrantResetsStorePreviouslyQueriedWithoutPermission() async {
        let connection = Connection()
        connection.statuses[.event] = .notDetermined
        let before = await connection.session.connect(to: .event)
        XCTAssertFalse(before)
        let granted = await connection.session.connect(to: .event, allowPrompt: true)
        XCTAssertTrue(granted)
        XCTAssertEqual(connection.resets, 1)
        XCTAssertEqual(connection.statuses[.reminder], .notDetermined)
    }

    func testFailedConnectionIsRetriedDespiteFullAccessStatus() async {
        let connection = Connection()
        connection.fails = true
        let failed = await connection.session.connect(to: .event)
        XCTAssertFalse(failed)
        XCTAssertEqual(connection.resets, 0)
        connection.fails = false
        let retried = await connection.session.connect(to: .event)
        XCTAssertTrue(retried)
        XCTAssertEqual(connection.requests.count, 2)
    }

    func testRevokedThenRegrantedPermissionReconnects() async {
        let connection = Connection()
        _ = await connection.session.connect(to: .event)
        connection.statuses[.event] = .denied
        let denied = await connection.session.connect(to: .event)
        XCTAssertFalse(denied)
        connection.statuses[.event] = .fullAccess
        let restored = await connection.session.connect(to: .event)
        XCTAssertTrue(restored)
        XCTAssertEqual(connection.requests.count, 2)
        XCTAssertEqual(connection.resets, 2)
    }

    func testConcurrentRefreshesShareOneConnectionRequest() async {
        let connection = Connection()
        connection.suspend = true
        let first = Task { await connection.session.connect(to: .event) }
        while connection.continuation == nil { await Task.yield() }
        let second = Task { await connection.session.connect(to: .event) }
        await Task.yield()
        connection.continuation?.resume()
        let results = await [first.value, second.value]
        XCTAssertEqual(results, [true, true])
        XCTAssertEqual(connection.requests.count, 1)
        XCTAssertEqual(connection.resets, 1)
    }

    func testManualRefreshInvalidatesTheOldConnection() async {
        let connection = Connection()
        _ = await connection.session.connect(to: .event)
        connection.session.invalidate()
        _ = await connection.session.connect(to: .event)
        XCTAssertEqual(connection.requests.count, 2)
        XCTAssertEqual(connection.resets, 3)
    }

    func testDeniedAccessNeverQueriesTheStore() async {
        let connection = Connection()
        connection.statuses[.event] = .denied
        let result = await connection.session.connect(to: .event, allowPrompt: true)
        XCTAssertFalse(result)
        XCTAssertTrue(connection.requests.isEmpty)
    }
}
