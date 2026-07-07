import Foundation
import Combine

/// Represents the current state of a focus session.
enum FocusSessionState: String, Codable, Equatable {
    case idle
    case running
    case awaitingProof
    case unblocked
}

/// Manages the lifecycle and persisted state of a focus session.
final class SessionManager: ObservableObject {
    @Published private(set) var state: FocusSessionState = .idle {
        didSet { saveSession() }
    }

    @Published private(set) var endsAt: Date? {
        didSet { saveSession() }
    }

    private let defaults: UserDefaults
    private let sessionKey: String
    private var isLoading = false

    init(defaults: UserDefaults = .standard, sessionKey: String = "focusSessionState") {
        self.defaults = defaults
        self.sessionKey = sessionKey
        loadSession()
        reconcileExpiredSession(now: .init())
    }

    /// Starts a new focus session with the specified duration in seconds.
    func start(durationSeconds: Int, now: Date = .init()) {
        state = .running
        endsAt = now.addingTimeInterval(Double(durationSeconds))
    }

    /// Returns the number of seconds remaining in the session.
    func timeRemaining(now: Date = .init()) -> Int {
        guard state == .running, let endsAt else { return 0 }
        return max(0, Int(ceil(endsAt.timeIntervalSince(now))))
    }

    /// Moves an expired running session into the proof-required state.
    @discardableResult
    func reconcileExpiredSession(now: Date = .init()) -> Bool {
        guard state == .running, timeRemaining(now: now) == 0 else { return false }
        complete()
        return true
    }

    /// Marks the session as completed and awaits proof from the user.
    func complete() {
        state = .awaitingProof
        endsAt = nil
    }

    /// Unblocks the session, moving it to the unblocked state.
    func unblock() {
        state = .unblocked
        endsAt = nil
    }

    /// Resets the session back to the idle state, clearing any timing information.
    func reset() {
        state = .idle
        endsAt = nil
        defaults.removeObject(forKey: sessionKey)
    }

    private func saveSession() {
        guard !isLoading else { return }

        do {
            let snapshot = PersistedFocusSession(state: state, endsAt: endsAt)
            let data = try JSONEncoder().encode(snapshot)
            defaults.set(data, forKey: sessionKey)
        } catch {
            debugLog("Failed to save session: \(error)")
        }
    }

    private func loadSession() {
        guard let data = defaults.data(forKey: sessionKey) else { return }

        do {
            let snapshot = try JSONDecoder().decode(PersistedFocusSession.self, from: data)
            isLoading = true
            state = snapshot.state
            endsAt = snapshot.endsAt
            isLoading = false
        } catch {
            defaults.removeObject(forKey: sessionKey)
            debugLog("Failed to load session: \(error)")
        }
    }
}

private struct PersistedFocusSession: Codable {
    let state: FocusSessionState
    let endsAt: Date?
}

private func debugLog(_ message: String) {
    #if DEBUG
    print("[SessionManager] \(message)")
    #endif
}
