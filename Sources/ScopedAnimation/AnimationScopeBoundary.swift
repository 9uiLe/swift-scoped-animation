import ScopedAnimationDecision
import SwiftUI

struct AnimationScopeBoundaryModifier: ViewModifier {
    private let stamp: AnimationScopeStamp?
    #if DEBUG
        private let warnsOnLeaks: Bool
    #endif

    init(stamp: AnimationScopeStamp) {
        self.stamp = stamp
        #if DEBUG
            warnsOnLeaks = false
        #endif
    }

    init(warnsOnLeaks: Bool) {
        stamp = nil
        #if DEBUG
            self.warnsOnLeaks = warnsOnLeaks
        #endif
    }

    func body(content: Content) -> some View {
        let role = boundaryRole
        content.transaction { transaction in
            let passed = BoundaryPass.pass(TransactionFacts.read(transaction), role: role)
            switch passed.decision.effect {
            case .stripped:
                transaction.animation = nil
            case .restored(let animation):
                transaction.animation = animation
            }
            #if DEBUG
                report(passed.decision.notices)
            #endif
        }
    }

    private var boundaryRole: BoundaryRole {
        if let stamp {
            return .scope(id: stamp.id, name: stamp.name)
        }
        #if DEBUG
            return .barrier(warnsOnLeaks: warnsOnLeaks)
        #else
            return .barrier(warnsOnLeaks: false)
        #endif
    }

    #if DEBUG
        private func report(_ notices: [BoundaryNotice]) {
            for notice in notices {
                switch notice {
                case .barrierLeak:
                    AnimationScopeRuntimeWarning.report(.barrierLeak)
                case .crossScopeStrip(let strippingName, let strippedName):
                    AnimationScopeRuntimeWarning.report(
                        .crossScopeAnimationStrip(
                            strippingScopeName: strippingName,
                            strippedScopeName: strippedName
                        )
                    )
                }
            }
        }
    #endif
}
