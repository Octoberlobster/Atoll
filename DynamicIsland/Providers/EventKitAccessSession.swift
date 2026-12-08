import EventKit

/// Authorization belongs to the app; an EventKit connection must also be
/// prepared before querying. Coalesce concurrent callers and reset stale data
/// after access is established (including after a grant in System Settings).
@MainActor
final class EventKitAccessSession {
    private let authorization: (EKEntityType) -> EKAuthorizationStatus
    private let request: (EKEntityType) async throws -> Bool
    private let reset: () -> Void
    private var connected: Set<EKEntityType> = []
    private var requests: [EKEntityType: Task<Bool, Never>] = [:]

    init(authorization: @escaping (EKEntityType) -> EKAuthorizationStatus,
         request: @escaping (EKEntityType) async throws -> Bool,
         reset: @escaping () -> Void) {
        self.authorization = authorization
        self.request = request
        self.reset = reset
    }

    func connect(to type: EKEntityType, allowPrompt: Bool = false) async -> Bool {
        let status = authorization(type)
        guard status == .fullAccess || (allowPrompt && status == .notDetermined) else {
            connected.remove(type)
            return false
        }
        if connected.contains(type) { return true }
        if let pending = requests[type] { return await pending.value }
        let pending = Task { @MainActor in
            do {
                guard try await request(type), authorization(type) == .fullAccess else { return false }
                reset()
                connected.insert(type)
                return true
            } catch {
                return false
            }
        }
        requests[type] = pending
        let result = await pending.value
        requests[type] = nil
        return result
    }

    func invalidate() {
        connected.removeAll()
        reset()
    }
}
