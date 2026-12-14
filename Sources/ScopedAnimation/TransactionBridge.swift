import ScopedAnimationDecision
import SwiftUI

extension TransactionFacts where Choice == Animation {
    static func read(_ transaction: Transaction) -> Self {
        TransactionFacts(
            animation: transaction.animation,
            stamp: transaction.animationScopeStamp.map { stamp in
                OwnerStamp(id: stamp.id, name: stamp.name, animation: stamp.animation)
            },
            disablesAnimations: transaction.disablesAnimations
        )
    }
}
