import Foundation

/// トランザクションに載っている所有者の印です。判断の核は印を新しく発行しません。
package struct OwnerStamp<Choice: Equatable>: Equatable {
    package var id: UUID
    package var name: String?
    package var animation: Choice?

    package init(id: UUID, name: String?, animation: Choice?) {
        self.id = id
        self.name = name
        self.animation = animation
    }
}

/// 境界とリゾルバーが読む、トランザクションの事実です。
package struct TransactionFacts<Choice: Equatable>: Equatable {
    package var animation: Choice?
    package var stamp: OwnerStamp<Choice>?
    package var disablesAnimations: Bool

    package init(
        animation: Choice?,
        stamp: OwnerStamp<Choice>?,
        disablesAnimations: Bool
    ) {
        self.animation = animation
        self.stamp = stamp
        self.disablesAnimations = disablesAnimations
    }
}

/// アニメーションを書き戻す境界の種類です。
package enum BoundaryRole: Equatable {
    case scope(id: UUID, name: String?)
    case barrier(warnsOnLeaks: Bool)
}

/// 境界がアニメーション欄に対して行う、網羅すべき結果です。
///
/// 復元できるのは、一致した所有者の印が持っている選択だけです。
/// 印のないアニメーションを戻す結果はありません。
package enum BoundaryEffect<Choice: Equatable>: Equatable {
    case stripped
    case restored(Choice)
}

#if DEBUG
    /// 境界が観測した診断です。効果そのものとは別の値で、RELEASE には存在しません。
    package enum BoundaryNotice: Equatable {
        case barrierLeak
        case crossScopeStrip(strippingName: String?, strippedName: String?)
    }
#endif

/// 境界の効果と、DEBUG で報告する診断です。
package struct BoundaryDecision<Choice: Equatable>: Equatable {
    package var effect: BoundaryEffect<Choice>
    #if DEBUG
        package var notices: [BoundaryNotice]
    #endif
}

/// 入ってきたトランザクションに境界を適用した結果です。印は書き戻しません。
package struct BoundaryPass<Choice: Equatable>: Equatable {
    package var facts: TransactionFacts<Choice>
    package var decision: BoundaryDecision<Choice>
}

extension BoundaryDecision {
    package static func decide(
        _ incoming: TransactionFacts<Choice>,
        role: BoundaryRole
    ) -> Self {
        #if DEBUG
            let notices = notices(incoming, role: role)
        #endif
        let effect = effect(incoming, role: role)
        #if DEBUG
            return BoundaryDecision(effect: effect, notices: notices)
        #else
            return BoundaryDecision(effect: effect)
        #endif
    }

    private static func effect(
        _ incoming: TransactionFacts<Choice>,
        role: BoundaryRole
    ) -> BoundaryEffect<Choice> {
        switch role {
        case .scope(let id, _):
            if !incoming.disablesAnimations,
                let stamp = incoming.stamp,
                stamp.id == id,
                let restored = stamp.animation
            {
                return .restored(restored)
            }
            return .stripped
        case .barrier:
            return .stripped
        }
    }

    #if DEBUG
        private static func notices(
            _ incoming: TransactionFacts<Choice>,
            role: BoundaryRole
        ) -> [BoundaryNotice] {
            switch role {
            case .barrier(let warnsOnLeaks):
                if warnsOnLeaks, incoming.animation != nil, incoming.stamp == nil {
                    return [.barrierLeak]
                }
                return []
            case .scope(let id, let name):
                if !incoming.disablesAnimations,
                    incoming.animation != nil,
                    let stamp = incoming.stamp,
                    stamp.id != id,
                    stamp.animation != nil
                {
                    return [
                        .crossScopeStrip(strippingName: name, strippedName: stamp.name)
                    ]
                }
                return []
            }
        }
    #endif
}

extension BoundaryPass {
    package static func pass(
        _ incoming: TransactionFacts<Choice>,
        role: BoundaryRole
    ) -> Self {
        let decision = BoundaryDecision.decide(incoming, role: role)
        var outgoing = incoming
        switch decision.effect {
        case .stripped:
            outgoing.animation = nil
        case .restored(let choice):
            outgoing.animation = choice
        }
        return BoundaryPass(facts: outgoing, decision: decision)
    }
}

/// 値の変化をトランザクションへ書くときに許される結果です。
///
/// 適用する場合、アニメーション欄と印は同じ選択を共有します。
/// アニメーションだけを書いて印を付けない結果はありません。
package enum ResolverStep<Choice: Equatable>: Equatable {
    case leaveUnchanged
    case apply(choice: Choice, ownerID: UUID, ownerName: String?)
}

extension ResolverStep {
    package static func pass(
        _ incoming: TransactionFacts<Choice>,
        selectedChoice: Choice?,
        ownerID: UUID,
        ownerName: String?
    ) -> Self {
        guard !incoming.disablesAnimations, let selectedChoice else {
            return .leaveUnchanged
        }
        return .apply(choice: selectedChoice, ownerID: ownerID, ownerName: ownerName)
    }

    package static func applying(
        _ step: Self,
        to facts: TransactionFacts<Choice>
    ) -> TransactionFacts<Choice> {
        switch step {
        case .leaveUnchanged:
            return facts
        case .apply(let choice, let ownerID, let ownerName):
            var outgoing = facts
            outgoing.animation = choice
            outgoing.stamp = OwnerStamp(id: ownerID, name: ownerName, animation: choice)
            return outgoing
        }
    }
}

/// 一つのスコープ層です。除去する所有者と、印を付け直す所有者は同じ ID です。
///
/// 境界の修飾子と値リゾルバーは SwiftUI 上では別々に呼ばれます。
/// 両方が同じトランザクションを見たときの結果は、この型の `pass` と一致させます。
package enum ScopeLayer {
    package static func pass<Choice: Equatable>(
        _ incoming: TransactionFacts<Choice>,
        id: UUID,
        name: String?,
        selectedChoice: Choice?
    ) -> TransactionFacts<Choice> {
        let bounded = BoundaryPass.pass(incoming, role: .scope(id: id, name: name)).facts
        let step = ResolverStep.pass(
            bounded,
            selectedChoice: selectedChoice,
            ownerID: id,
            ownerName: name
        )
        return ResolverStep.applying(step, to: bounded)
    }
}

/// プロキシが外へ出す、アニメーションと所有者の組です。選択は一つだけ持ちます。
package struct ProxyAuthorization<Choice: Equatable>: Equatable {
    package var choice: Choice
    package var ownerID: UUID
    package var ownerName: String?

    package init(choice: Choice, ownerID: UUID, ownerName: String?) {
        self.choice = choice
        self.ownerID = ownerID
        self.ownerName = ownerName
    }

    package static func authorize(
        choice: Choice,
        ownerID: UUID,
        ownerName: String?
    ) -> Self {
        ProxyAuthorization(choice: choice, ownerID: ownerID, ownerName: ownerName)
    }
}

extension TransactionFacts {
    /// プロキシの操作がトランザクションへ書く事実です。アニメーション欄と印の選択は同じです。
    package static func authorizing(
        _ authorization: ProxyAuthorization<Choice>,
        disablesAnimations: Bool = false
    ) -> Self {
        TransactionFacts(
            animation: authorization.choice,
            stamp: OwnerStamp(
                id: authorization.ownerID,
                name: authorization.ownerName,
                animation: authorization.choice
            ),
            disablesAnimations: disablesAnimations
        )
    }
}
