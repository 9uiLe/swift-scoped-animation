import ScopedAnimationDecision
import SwiftUI

func readTransactionFacts(_ transaction: Transaction) -> TransactionFacts<Animation> {
    TransactionFacts(
        animation: transaction.animation,
        stamp: transaction.animationScopeStamp.map { stamp in
            OwnerStamp(id: stamp.id, name: stamp.name, animation: stamp.animation)
        },
        disablesAnimations: transaction.disablesAnimations
    )
}
