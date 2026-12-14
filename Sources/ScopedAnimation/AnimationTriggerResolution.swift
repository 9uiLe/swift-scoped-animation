import ScopedAnimationDecision
import SwiftUI

struct AnimationTriggerSnapshot: Equatable {
    let slots: [TriggerSlot<Animation>]

    init(triggers: [AnimationTrigger]) {
        slots = triggers.map { trigger in
            TriggerSlot(choice: trigger.animation, value: trigger.value)
        }
    }

    // アニメーション設定を等価性に含めると、曲線だけの変更で値ゲートが開く。
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.slots.elementsEqual(rhs.slots) { $0.value == $1.value }
    }
}

struct AnimationTriggerResolution: Equatable, Sendable {
    struct Selection: Equatable, Sendable {
        let index: Int
        let animation: Animation
    }

    let winner: Selection
    #if DEBUG
        var rejected: [Selection] = []
    #endif
}

@MainActor
final class AnimationTriggerHistory {
    private var history: TriggerHistory<Animation>

    init(initialSnapshot: AnimationTriggerSnapshot) {
        history = TriggerHistory(slots: initialSnapshot.slots)
    }

    func resolve(_ snapshot: AnimationTriggerSnapshot) -> AnimationTriggerResolution? {
        #if DEBUG
            let collectRejected = true
        #else
            let collectRejected = false
        #endif
        guard let resolution = history.resolve(snapshot.slots, collectRejected: collectRejected)
        else {
            return nil
        }
        return Self.mapped(resolution)
    }

    private static func mapped(
        _ resolution: TriggerResolution<Animation>
    ) -> AnimationTriggerResolution {
        #if DEBUG
            AnimationTriggerResolution(
                winner: .init(index: resolution.winner.index, animation: resolution.winner.choice),
                rejected: resolution.rejected.map {
                    .init(index: $0.index, animation: $0.choice)
                }
            )
        #else
            AnimationTriggerResolution(
                winner: .init(index: resolution.winner.index, animation: resolution.winner.choice)
            )
        #endif
    }
}
