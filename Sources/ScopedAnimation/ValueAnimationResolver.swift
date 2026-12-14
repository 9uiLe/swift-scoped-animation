import ScopedAnimationDecision
import SwiftUI

struct ValueAnimationResolverModifier: ViewModifier {
    let snapshot: AnimationTriggerSnapshot
    let stamp: AnimationScopeStamp

    @State private var history: AnimationTriggerHistory

    init(triggers: [AnimationTrigger], stamp: AnimationScopeStamp) {
        let snapshot = AnimationTriggerSnapshot(triggers: triggers)
        self.snapshot = snapshot
        self.stamp = stamp
        _history = State(initialValue: AnimationTriggerHistory(initialSnapshot: snapshot))
    }

    func body(content: Content) -> some View {
        let resolution = history.resolve(snapshot)

        content.transaction(value: snapshot) { transaction in
            let step = ResolverStep.pass(
                TransactionFacts.read(transaction),
                selectedChoice: resolution?.winner.animation,
                ownerID: stamp.id,
                ownerName: stamp.name
            )
            switch step {
            case .leaveUnchanged:
                return
            case .apply(let animation, let ownerID, let ownerName):
                transaction.animation = animation
                transaction.animationScopeStamp = AnimationScopeStamp(
                    id: ownerID,
                    name: ownerName,
                    animation: animation
                )
                #if DEBUG
                    if let resolution, !resolution.rejected.isEmpty {
                        AnimationScopeRuntimeWarning.report(
                            .multiTriggerConflict(scopeName: stamp.name, resolution: resolution)
                        )
                    }
                #endif
            }
        }
    }
}
