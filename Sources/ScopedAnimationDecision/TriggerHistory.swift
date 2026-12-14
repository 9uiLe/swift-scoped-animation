/// 一つのトリガーが持つ、適用する選択と、比較する値です。
package struct TriggerSlot<Choice: Equatable>: Equatable {
    package var choice: Choice
    package var value: TriggerValue

    package init(choice: Choice, value: TriggerValue) {
        self.choice = choice
        self.value = value
    }
}

/// 値の変化で採用したトリガーの位置と、そのとき選ばれていた選択です。
package struct TriggerSelection<Choice: Equatable>: Equatable {
    package var index: Int
    package var choice: Choice

    package init(index: Int, choice: Choice) {
        self.index = index
        self.choice = choice
    }
}

/// 採用したトリガーと、同時に変わったが採用しなかったトリガーです。
package struct TriggerResolution<Choice: Equatable>: Equatable {
    package var winner: TriggerSelection<Choice>
    #if DEBUG
        package var rejected: [TriggerSelection<Choice>]
    #endif

    #if DEBUG
        package init(winner: TriggerSelection<Choice>, rejected: [TriggerSelection<Choice>]) {
            self.winner = winner
            self.rejected = rejected
        }
    #else
        package init(winner: TriggerSelection<Choice>) {
            self.winner = winner
        }
    #endif
}

/// 直前のスナップショットから見た、今回のトリガー配列の変化です。
package enum TriggerChange<Choice: Equatable>: Equatable {
    case unchanged
    case structureReset
    case values(TriggerResolution<Choice>)

    /// 位置ごとの値比較から、採用するトリガーを決めます。
    ///
    /// 選択（アニメーション設定）は等価性に含めません。曲線だけの変更で動き始めると、
    /// 値の変化だけを契機にする契約に反するためです。
    package static func classify(
        from previous: [TriggerSlot<Choice>],
        to current: [TriggerSlot<Choice>],
        collectRejected: Bool
    ) -> Self {
        guard previous.count == current.count else {
            return .structureReset
        }

        var winner: TriggerSelection<Choice>?
        #if DEBUG
            var rejected: [TriggerSelection<Choice>] = []
        #endif
        for index in current.indices where current[index].value != previous[index].value {
            let selection = TriggerSelection(index: index, choice: current[index].choice)
            if winner == nil {
                winner = selection
                if !collectRejected {
                    #if DEBUG
                        return .values(TriggerResolution(winner: selection, rejected: []))
                    #else
                        return .values(TriggerResolution(winner: selection))
                    #endif
                }
            } else {
                #if DEBUG
                    rejected.append(selection)
                #endif
            }
        }

        guard let winner else {
            return .unchanged
        }
        #if DEBUG
            return .values(TriggerResolution(winner: winner, rejected: rejected))
        #else
            return .values(TriggerResolution(winner: winner))
        #endif
    }
}

/// トリガー配列の比較基準と、まだトランザクションへ書いていない採用結果です。
package struct TriggerHistory<Choice: Equatable> {
    private var latestSlots: [TriggerSlot<Choice>]
    private var latestResolution: TriggerResolution<Choice>?

    package init(slots: [TriggerSlot<Choice>]) {
        latestSlots = slots
    }

    /// 今回のスナップショットに対する採用結果を返します。初回の基準設定では `nil` です。
    ///
    /// SwiftUI はトランザクションを届ける前に修飾子を複数回評価することがあります。
    /// 変化なしの再評価で結果を捨てると、届く頃にはアニメーションが消えます。
    package mutating func resolve(
        _ slots: [TriggerSlot<Choice>],
        collectRejected: Bool
    ) -> TriggerResolution<Choice>? {
        switch TriggerChange.classify(
            from: latestSlots,
            to: slots,
            collectRejected: collectRejected
        ) {
        case .unchanged:
            return latestResolution
        case .structureReset:
            latestResolution = nil
        case .values(let resolution):
            latestResolution = resolution
        }
        latestSlots = slots
        return latestResolution
    }
}
