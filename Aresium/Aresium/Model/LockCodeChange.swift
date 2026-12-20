import Foundation
import Observation

/// Settings → Lock → Own code: setting, changing or removing the code on the code pad, one step at a time. Changing
/// and removing ask for the current code first, through the lock's own check (`AppLock.check`), so wrong codes count
/// and wait here as on the lock screen. A new code is typed twice. The accepted current code holds only in the lock's
/// epoch it was checked in (`AppLock.authEpoch`): after the app went to the background, for one, the change starts
/// again.
@MainActor @Observable
final class LockCodeChange {
    enum Goal: String, Hashable { case set, change, remove }
    enum Step: Equatable { case current, new, again }

    let goal: Goal
    private(set) var step: Step
    private(set) var entry = CodeEntry()
    /// The last try's problem (a wrong current code, codes that differ, the wait).
    private(set) var problem: Problem?
    /// Grows with every wrong try (the dots shake).
    private(set) var shakes = 0
    private(set) var isWorking = false
    private(set) var isDone = false
    @ObservationIgnored private let lock: AppLock
    @ObservationIgnored private var first = ""
    /// The lock's epoch in which the current code was accepted (`AppLock.setCode`, `removeCode`).
    @ObservationIgnored private var proof: Int?

    enum Problem: Equatable { case wrongCurrent, differ, waiting, notSaved(String) }

    init(goal: Goal, lock: AppLock) {
        self.goal = goal
        self.lock = lock
        step = goal == .set ? .new : .current
    }

    func type(_ digit: Character) async {
        guard !isWorking, !isDone else { return }
        problem = nil
        entry.type(digit)
        guard entry.isComplete else { return }
        let typed = entry.digits
        entry.clear()
        switch step {
        case .current:
            isWorking = true
            let epoch = lock.authEpoch
            let result = await lock.check(typed)
            isWorking = false
            switch result {
            case .right:
                if goal == .remove { save { try self.lock.removeCode(proof: epoch) } }
                else {
                    proof = epoch
                    step = .new
                }
            case .wrong: fail(.wrongCurrent)
            case .waiting: fail(.waiting)
            case .stale: startAgain()
            }
        case .new:
            first = typed
            step = .again
        case .again:
            guard typed == first else {
                first = ""
                step = .new
                fail(.differ)
                return
            }
            isWorking = true
            do {
                try await lock.setCode(typed, proof: proof)
                isDone = true
            } catch LockError.changed {
                startAgain()
            } catch {
                fail(.notSaved(error.localizedDescription))
            }
            isWorking = false
        }
    }

    func delete() {
        guard !isWorking else { return }
        entry.delete()
    }

    private func save(_ change: () throws -> Void) {
        do {
            try change()
            isDone = true
        } catch LockError.changed {
            startAgain()
        } catch {
            fail(.notSaved(error.localizedDescription))
        }
    }

    /// The lock changed since the current code was accepted (or while a code was checked): back to the first step.
    private func startAgain() {
        first = ""
        proof = nil
        step = goal == .set ? .new : .current
        fail(.notSaved(LockError.changed.localizedDescription))
    }

    private func fail(_ problem: Problem) {
        self.problem = problem
        shakes += 1
    }
}
