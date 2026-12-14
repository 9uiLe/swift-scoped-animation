import Foundation
import ScopedAnimationDecision
import Testing

struct Probe: Equatable {
    var token: Int
}

@Suite("判断契約")
struct DecisionSpecTests {
    private let boundary = SpecSupport.probeID(1)
    private let other = SpecSupport.probeID(2)
    private let third = SpecSupport.probeID(3)

    @Test("境界は印を残し、所有者の条件を満たすときだけアニメーションを戻す")
    func boundaryContract() {
        var failureCount = 0
        var samples: [String] = []
        let animations: [Probe?] = [nil, Probe(token: 1), Probe(token: 2)]
        var stamps: [OwnerStamp<Probe>?] = [nil]
        for id in [boundary, other, third] {
            for animation in animations {
                stamps.append(
                    OwnerStamp(id: id, name: "Incoming", animation: animation)
                )
            }
        }
        let roles: [BoundaryRole] = [
            .scope(id: boundary, name: "Boundary"),
            .scope(id: other, name: "Other"),
            .barrier(warnsOnLeaks: true),
            .barrier(warnsOnLeaks: false),
        ]

        for animation in animations {
            for stamp in stamps {
                for disablesAnimations in [false, true] {
                    for role in roles {
                        let incoming = TransactionFacts(
                            animation: animation,
                            stamp: stamp,
                            disablesAnimations: disablesAnimations
                        )
                        let passed = BoundaryPass.pass(incoming, role: role)
                        // BOUNDARY-STAMP-PASSES
                        if passed.facts.stamp != incoming.stamp
                            || passed.facts.disablesAnimations != incoming.disablesAnimations
                        {
                            SpecSupport.record(
                                "印か無効化フラグが変わった",
                                count: &failureCount,
                                samples: &samples
                            )
                        }

                        let ownerMatches: Bool
                        let ownerID: UUID?
                        switch role {
                        case .scope(let id, _):
                            ownerID = id
                            ownerMatches = stamp?.id == id
                        case .barrier:
                            ownerID = nil
                            ownerMatches = false
                        }
                        let canRestore =
                            ownerMatches && !disablesAnimations && stamp?.animation != nil

                        switch passed.decision.effect {
                        case .stripped:
                            // BOUNDARY-STRIP
                            if passed.facts.animation != nil || canRestore {
                                SpecSupport.record(
                                    "除去と復元条件が一致しない role=\(role)",
                                    count: &failureCount,
                                    samples: &samples
                                )
                            }
                        case .restored(let choice):
                            // BOUNDARY-RESTORE-OWNER
                            if !canRestore || stamp?.animation != choice
                                || passed.facts.animation != choice
                                || disablesAnimations
                                || ownerID == nil
                            {
                                SpecSupport.record(
                                    "所有者以外を復元した choice=\(choice)",
                                    count: &failureCount,
                                    samples: &samples
                                )
                            }
                        }

                        #if DEBUG
                            // BOUNDARY-BARRIER-LEAK-NOTICE
                            // BOUNDARY-CROSS-SCOPE-NOTICE
                            let expected = SpecSupport.expectedNotices(
                                animation: animation,
                                stamp: stamp,
                                disablesAnimations: disablesAnimations,
                                role: role
                            )
                            if passed.decision.notices != expected {
                                SpecSupport.record(
                                    "診断が \(expected) ではなく \(passed.decision.notices)",
                                    count: &failureCount,
                                    samples: &samples
                                )
                            }
                        #endif
                    }
                }
            }
        }

        #expect(
            failureCount == 0,
            "境界の反例 \(failureCount) 件。例: \(samples.joined(separator: " | "))"
        )
    }

    @Test("トリガーは先頭に近い変化を採用し、再評価ではその結果を消さない")
    func triggerContract() {
        var failureCount = 0
        var samples: [String] = []
        let snapshots = SpecSupport.triggerSnapshots()

        for previous in snapshots {
            for current in snapshots {
                var collecting = TriggerHistory(slots: previous)
                let first = collecting.resolve(current, collectRejected: true)
                let again = collecting.resolve(current, collectRejected: true)
                let flipped = collecting.resolve(
                    SpecSupport.flipChoices(current), collectRejected: true)
                var early = TriggerHistory(slots: previous)
                let earlyResult = early.resolve(current, collectRejected: false)

                // TRIGGER-RETAIN-PENDING
                if first != again {
                    SpecSupport.record(
                        "同じ並びの再評価で結果が変わった",
                        count: &failureCount,
                        samples: &samples
                    )
                }

                let changed = SpecSupport.changedIndices(from: previous, to: current)
                if let changed {
                    if changed.isEmpty {
                        // TRIGGER-BASELINE と TRIGGER-ANIMATION-IS-CONFIG
                        if first != nil || flipped != nil {
                            SpecSupport.record(
                                "値も個数も同じなのに採用した",
                                count: &failureCount,
                                samples: &samples
                            )
                        }
                    } else if let winner = changed.min() {
                        // TRIGGER-LOWEST-INDEX
                        if first?.winner.index != winner
                            || first?.winner.choice != current[winner].choice
                        {
                            SpecSupport.record(
                                "採用位置 \(String(describing: first?.winner.index)) が \(winner) ではない",
                                count: &failureCount,
                                samples: &samples
                            )
                        }
                        // TRIGGER-ANIMATION-IS-CONFIG
                        if flipped?.winner.choice != current[winner].choice {
                            SpecSupport.record(
                                "曲線だけの再評価で採用した選択が書き換わった",
                                count: &failureCount,
                                samples: &samples
                            )
                        }
                        #if DEBUG
                            let rejected = changed.filter { $0 != winner }
                            if first?.rejected.map(\.index) != rejected {
                                SpecSupport.record(
                                    "不採用 \(String(describing: first?.rejected.map(\.index))) が \(rejected) ではない",
                                    count: &failureCount,
                                    samples: &samples
                                )
                            }
                        #endif
                    }
                } else if first != nil || again != nil {
                    // TRIGGER-STRUCTURE-RESET
                    SpecSupport.record(
                        "個数が変わったのに採用結果が残った",
                        count: &failureCount,
                        samples: &samples
                    )
                }

                // TRIGGER-REJECTED-INDEPENDENT
                if earlyResult?.winner != first?.winner {
                    SpecSupport.record(
                        "不採用の記録の有無で採用結果が変わった",
                        count: &failureCount,
                        samples: &samples
                    )
                }
            }
        }

        // TRIGGER-TYPE-IDENTITY
        var typed = TriggerHistory(slots: [TriggerSlot(choice: 1, value: TriggerValue(1))])
        let optional = typed.resolve(
            [TriggerSlot(choice: 1, value: TriggerValue(Optional(1)))],
            collectRejected: true
        )
        if optional?.winner.index != 0 {
            SpecSupport.record(
                "Int と Optional<Int> を同じ値として扱った", count: &failureCount, samples: &samples)
        }
        var missing = TriggerHistory(
            slots: [TriggerSlot(choice: 1, value: TriggerValue(Optional<Int>.none))]
        )
        let some = missing.resolve(
            [TriggerSlot(choice: 1, value: TriggerValue(Optional(0)))],
            collectRejected: true
        )
        if some?.winner.index != 0 {
            SpecSupport.record("nil と値を同じものとして扱った", count: &failureCount, samples: &samples)
        }

        #expect(
            failureCount == 0,
            "トリガーの反例 \(failureCount) 件。例: \(samples.joined(separator: " | "))"
        )
    }

    @Test("値の適用とプロキシは、アニメーションと所有者の印を組にして返す")
    func resolverAndProxyContract() {
        let owner = SpecSupport.probeID(4)
        let animations: [Probe?] = [nil, Probe(token: 1)]
        var stamps: [OwnerStamp<Probe>?] = [
            nil, OwnerStamp(id: owner, name: "Old", animation: nil),
        ]
        for animation in animations {
            stamps.append(OwnerStamp(id: other, name: "Old", animation: animation))
        }
        let selected: [Probe?] = [nil, Probe(token: 5), Probe(token: 6)]

        for animation in animations {
            for stamp in stamps {
                for disablesAnimations in [false, true] {
                    for choice in selected {
                        let incoming = TransactionFacts(
                            animation: animation,
                            stamp: stamp,
                            disablesAnimations: disablesAnimations
                        )
                        let step = ResolverStep.pass(
                            incoming,
                            selectedChoice: choice,
                            ownerID: owner,
                            ownerName: "Scope"
                        )
                        let written = ResolverStep.applying(step, to: incoming)
                        switch step {
                        case .leaveUnchanged:
                            // RESOLVER-LEAVES-UNCHANGED
                            #expect(choice == nil || disablesAnimations)
                            #expect(written == incoming)
                        case .apply(let applied, let ownerID, let ownerName):
                            // RESOLVER-PAIRS-STAMP
                            #expect(choice == applied)
                            #expect(!disablesAnimations)
                            #expect(ownerID == owner)
                            #expect(ownerName == "Scope")
                            #expect(written.animation == Optional(applied))
                            #expect(written.stamp?.animation == Optional(applied))
                            #expect(written.stamp?.id == owner)
                            #expect(written.stamp?.name == "Scope")
                        }
                    }
                }
            }
        }

        // PROXY-STAMPED-PAIR
        let choice = Probe(token: 7)
        let authorization = ProxyAuthorization.authorize(
            choice: choice, ownerID: owner, ownerName: "Card")
        let facts = TransactionFacts.authorizing(authorization)
        #expect(authorization.choice == choice)
        #expect(facts.animation == Optional(choice))
        #expect(facts.stamp?.id == owner)
        #expect(facts.stamp?.name == "Card")
        #expect(facts.stamp?.animation == Optional(choice))
        #expect(facts.disablesAnimations == false)
    }

    @Test("外側の層を通ったアニメーションは、内側の所有者でなければ残らない")
    func pipelineContract() {
        var failureCount = 0
        var samples: [String] = []
        let outerID = SpecSupport.probeID(10)
        let innerID = SpecSupport.probeID(11)
        let strangerID = SpecSupport.probeID(12)
        let animations: [Probe?] = [nil, Probe(token: 1), Probe(token: 2)]
        let stampIDs: [UUID?] = [nil, outerID, innerID, strangerID]
        let choices: [Probe?] = [nil, Probe(token: 3), Probe(token: 4)]

        for animation in animations {
            for stampID in stampIDs {
                for stampAnimation in animations {
                    if stampID == nil && stampAnimation != nil {
                        continue
                    }
                    let stamp = stampID.map {
                        OwnerStamp(id: $0, name: "Incoming", animation: stampAnimation)
                    }
                    for disablesAnimations in [false, true] {
                        for outerIsScope in [false, true] {
                            for innerIsScope in [false, true] {
                                for outerChoice in choices {
                                    for innerChoice in choices {
                                        let incoming = TransactionFacts(
                                            animation: animation,
                                            stamp: stamp,
                                            disablesAnimations: disablesAnimations
                                        )
                                        let outerBoundary = BoundaryPass.pass(
                                            incoming,
                                            role: outerIsScope
                                                ? .scope(id: outerID, name: "Outer")
                                                : .barrier(warnsOnLeaks: false)
                                        ).facts
                                        let finished = SpecSupport.flow(
                                            incoming,
                                            outerIsScope: outerIsScope,
                                            innerIsScope: innerIsScope,
                                            outerID: outerID,
                                            innerID: innerID,
                                            outerChoice: outerChoice,
                                            innerChoice: innerChoice
                                        )

                                        // PIPELINE-UNSTAMPED-DIES
                                        if stamp == nil && outerBoundary.animation != nil {
                                            SpecSupport.record(
                                                "印のないアニメーションが最初の境界を通過した",
                                                count: &failureCount,
                                                samples: &samples
                                            )
                                        }
                                        // PIPELINE-DISABLES-HOLDS
                                        if disablesAnimations,
                                            finished.animation != nil || finished.stamp != stamp
                                        {
                                            SpecSupport.record(
                                                "無効化中にアニメーションか印が変わった",
                                                count: &failureCount,
                                                samples: &samples
                                            )
                                        }

                                        let outerApplies = outerIsScope && outerChoice != nil
                                        let innerApplies = innerIsScope && innerChoice != nil
                                        // PIPELINE-INNER-STRIPS-OUTER
                                        if !disablesAnimations && outerApplies && !innerApplies {
                                            if finished.animation != nil
                                                || finished.stamp?.id != outerID
                                                || finished.stamp?.animation != outerChoice
                                            {
                                                SpecSupport.record(
                                                    "内側が外側の値変化を取り除いていない",
                                                    count: &failureCount,
                                                    samples: &samples
                                                )
                                            }
                                        }
                                        if !disablesAnimations && innerApplies {
                                            if finished.animation != innerChoice
                                                || finished.stamp?.id != innerID
                                                || finished.stamp?.animation != innerChoice
                                            {
                                                SpecSupport.record(
                                                    "内側の値変化が最終結果になっていない",
                                                    count: &failureCount,
                                                    samples: &samples
                                                )
                                            }
                                        }

                                        // PIPELINE-OWNER-RESTORES
                                        let outerLeavesStamp =
                                            !outerIsScope || outerChoice == nil
                                        let innerLeavesSelection = !innerApplies
                                        if !disablesAnimations && outerLeavesStamp
                                            && innerLeavesSelection,
                                            let stamp, stamp.animation != nil
                                        {
                                            if stamp.id == outerID && outerIsScope {
                                                if outerBoundary.animation != stamp.animation
                                                    || outerBoundary.stamp != stamp
                                                    || finished.animation != nil
                                                    || finished.stamp != stamp
                                                {
                                                    SpecSupport.record(
                                                        "外側の印を外側で戻せなかった",
                                                        count: &failureCount,
                                                        samples: &samples
                                                    )
                                                }
                                            }
                                            if stamp.id == innerID && innerIsScope {
                                                if outerBoundary.animation != nil
                                                    || outerBoundary.stamp != stamp
                                                    || finished.animation != stamp.animation
                                                    || finished.stamp?.id != innerID
                                                    || finished.stamp?.animation != stamp.animation
                                                {
                                                    SpecSupport.record(
                                                        "内側の印を途中で消すか、内側で戻せなかった",
                                                        count: &failureCount,
                                                        samples: &samples
                                                    )
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        #expect(
            failureCount == 0,
            "層の反例 \(failureCount) 件。例: \(samples.joined(separator: " | "))"
        )
    }
}

private enum SpecSupport {
    static func flow(
        _ incoming: TransactionFacts<Probe>,
        outerIsScope: Bool,
        innerIsScope: Bool,
        outerID: UUID,
        innerID: UUID,
        outerChoice: Probe?,
        innerChoice: Probe?
    ) -> TransactionFacts<Probe> {
        let mid: TransactionFacts<Probe>
        if outerIsScope {
            mid = ScopeLayer.pass(
                incoming,
                id: outerID,
                name: "Outer",
                selectedChoice: outerChoice
            )
        } else {
            mid = BoundaryPass.pass(incoming, role: .barrier(warnsOnLeaks: false)).facts
        }
        if innerIsScope {
            return ScopeLayer.pass(mid, id: innerID, name: "Inner", selectedChoice: innerChoice)
        }
        return BoundaryPass.pass(mid, role: .barrier(warnsOnLeaks: false)).facts
    }

    #if DEBUG
        static func expectedNotices(
            animation: Probe?,
            stamp: OwnerStamp<Probe>?,
            disablesAnimations: Bool,
            role: BoundaryRole
        ) -> [BoundaryNotice] {
            switch role {
            case .barrier(let warnsOnLeaks):
                if warnsOnLeaks, animation != nil, stamp == nil {
                    return [.barrierLeak]
                }
                return []
            case .scope(let id, let name):
                if !disablesAnimations, animation != nil, let stamp, stamp.id != id,
                    stamp.animation != nil
                {
                    return [.crossScopeStrip(strippingName: name, strippedName: stamp.name)]
                }
                return []
            }
        }
    #endif

    static func changedIndices(
        from previous: [TriggerSlot<Int>],
        to current: [TriggerSlot<Int>]
    ) -> [Int]? {
        guard previous.count == current.count else {
            return nil
        }
        return previous.indices.filter { previous[$0].value != current[$0].value }
    }

    static func flipChoices(_ slots: [TriggerSlot<Int>]) -> [TriggerSlot<Int>] {
        slots.map { slot in
            TriggerSlot(choice: slot.choice == 0 ? 1 : 0, value: slot.value)
        }
    }

    struct SlotModel {
        var choice: Int
        var typeTag: Int
        var value: Int
    }

    static func triggerSnapshots() -> [[TriggerSlot<Int>]] {
        let models = slotModels()
        var snapshots: [[TriggerSlot<Int>]] = [[]]
        snapshots.append(contentsOf: models.map { [slot($0)] })
        for left in models {
            for right in models {
                snapshots.append([slot(left), slot(right)])
            }
        }
        return snapshots
    }

    static func slotModels() -> [SlotModel] {
        var models: [SlotModel] = []
        for choice in [0, 1] {
            for typeTag in [0, 1] {
                for value in [-1, 0, 1] {
                    models.append(SlotModel(choice: choice, typeTag: typeTag, value: value))
                }
            }
        }
        return models
    }

    static func slot(_ model: SlotModel) -> TriggerSlot<Int> {
        TriggerSlot(choice: model.choice, value: triggerValue(model))
    }

    static func triggerValue(_ model: SlotModel) -> TriggerValue {
        if model.typeTag == 0 {
            return TriggerValue(model.value)
        }
        if model.value < 0 {
            return TriggerValue(Optional<Int>.none)
        }
        return TriggerValue(Optional(model.value))
    }

    static func probeID(_ tail: UInt8) -> UUID {
        UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, tail))
    }

    static func record(_ message: String, count: inout Int, samples: inout [String]) {
        count += 1
        if samples.count < 3 {
            samples.append(message)
        }
    }
}
