------------------------------ MODULE ScopedAnimation ------------------------------
\* アニメーションの境界、トリガーの採用、二層の通過が守る規則。
\* Swift の実装そのものではなく、同じ規則を有限個の値で表したモデル。
\* 反例が出たら failed に入っている仕様 ID と example を見る。

EXTENDS Integers, TLC

VARIABLES phase, ok, failed, tag, example

vars == <<phase, ok, failed, tag, example>>

Failed(name, holds) == IF holds THEN {} ELSE {name}

\* anim と stampAnim の 0 は「アニメーションがない」。1 と 2 は異なる選択。
\* stamp の "none" は印がない。"self" はその境界の所有者。"other" は別の所有者。

ApplyBoundary(i) ==
  [
    anim |-> IF i.role = "scope" /\ ~i.disables /\ i.stamp = "self" /\ i.stampAnim # 0
             THEN i.stampAnim
             ELSE 0,
    stamp |-> i.stamp,
    stampAnim |-> i.stampAnim,
    leak |-> i.role = "barrier" /\ i.warns /\ i.anim # 0 /\ i.stamp = "none",
    cross |-> i.role = "scope" /\ ~i.disables /\ i.anim # 0 /\ i.stamp = "other"
              /\ i.stampAnim # 0
  ]

BoundaryFailuresChecked(i) ==
  LET out == ApplyBoundary(i)
      canRestore == i.role = "scope" /\ ~i.disables /\ i.stamp = "self" /\ i.stampAnim # 0
  IN Failed("BOUNDARY-STRIP",
        (canRestore => out.anim = i.stampAnim) /\ (~canRestore => out.anim = 0))
     \cup Failed("BOUNDARY-STAMP-PASSES",
          out.stamp = i.stamp /\ out.stampAnim = i.stampAnim)
     \cup Failed("BOUNDARY-RESTORE-OWNER",
          /\ (canRestore => out.anim = i.stampAnim)
          /\ (i.disables => out.anim = 0)
          /\ (i.role = "barrier" => out.anim = 0)
          /\ (i.stamp # "self" => out.anim = 0)
          /\ (i.stampAnim = 0 => out.anim = 0)
          /\ (out.anim # 0 => out.anim = i.stampAnim /\ canRestore))
     \cup Failed("BOUNDARY-BARRIER-LEAK-NOTICE",
          out.leak = (i.role = "barrier" /\ i.warns /\ i.anim # 0 /\ i.stamp = "none"))
     \cup Failed("BOUNDARY-CROSS-SCOPE-NOTICE",
          out.cross = (i.role = "scope" /\ ~i.disables /\ i.anim # 0
                       /\ i.stamp = "other" /\ i.stampAnim # 0))

Slots == [type : 0 .. 1, val : 0 .. 1, choice : 1 .. 2]
Snaps == [len : 0 .. 2, a : Slots, b : Slots]

SlotAt(snap, index) == IF index = 1 THEN snap.a ELSE snap.b

Changed(prev, curr, index) ==
  index <= prev.len /\ index <= curr.len
  /\ (SlotAt(prev, index).type # SlotAt(curr, index).type
      \/ SlotAt(prev, index).val # SlotAt(curr, index).val)

AnyChanged(prev, curr) ==
  prev.len = curr.len /\ \E index \in 1 .. prev.len : Changed(prev, curr, index)

MinIndex(prev, curr) ==
  CHOOSE index \in 1 .. curr.len :
    /\ Changed(prev, curr, index)
    /\ \A other \in 1 .. curr.len : Changed(prev, curr, other) => index <= other

FirstChanged(prev, curr) ==
  IF prev.len # curr.len THEN 0
  ELSE IF prev.len >= 1 /\ Changed(prev, curr, 1) THEN 1
  ELSE IF prev.len >= 2 /\ Changed(prev, curr, 2) THEN 2
  ELSE 0

FlipSlot(slot) == [slot EXCEPT !.choice = 3 - @]
FlipSnap(snap) == [snap EXCEPT !.a = FlipSlot(@), !.b = FlipSlot(@)]

Resolve(state, snap) ==
  IF state.baseline.len # snap.len
  THEN [baseline |-> snap, pending |-> 0, pendingChoice |-> 0]
  ELSE IF ~AnyChanged(state.baseline, snap)
  THEN state
  ELSE [baseline |-> snap,
         pending |-> MinIndex(state.baseline, snap),
         pendingChoice |-> SlotAt(snap, MinIndex(state.baseline, snap)).choice]

HistoryFailures(a, b) ==
  LET initial == [baseline |-> a, pending |-> 0, pendingChoice |-> 0]
      once == Resolve(initial, b)
      twice == Resolve(once, b)
      flipped == Resolve(once, FlipSnap(b))
      early == FirstChanged(a, b)
      collected == IF a.len # b.len \/ ~AnyChanged(a, b) THEN 0 ELSE MinIndex(a, b)
  IN Failed("TRIGGER-RETAIN-PENDING", twice = once)
     \cup Failed("TRIGGER-STRUCTURE-RESET",
          a.len # b.len => once.pending = 0 /\ twice.pending = 0 /\ once.baseline = b)
     \cup Failed("TRIGGER-BASELINE",
          Resolve(initial, a).pending = 0 /\ Resolve(initial, a).baseline = a)
     \cup Failed("TRIGGER-LOWEST-INDEX",
          /\ early = collected
          /\ ((a.len = b.len /\ AnyChanged(a, b))
              => (once.pending = MinIndex(a, b)
                  /\ once.pendingChoice = SlotAt(b, MinIndex(a, b)).choice))
          /\ ((a.len = b.len /\ \E changed \in 1 .. a.len : Changed(a, b, changed))
              => (\A position \in 1 .. a.len :
                    Changed(a, b, position) => once.pending <= position)))
     \cup Failed("TRIGGER-REJECTED-INDEPENDENT", early = collected)
     \cup Failed("TRIGGER-ANIMATION-IS-CONFIG",
          /\ flipped.pending = once.pending
          /\ flipped.pendingChoice = once.pendingChoice
          /\ flipped.baseline = once.baseline
          /\ (a.len = b.len /\ ~AnyChanged(a, b) => once.pending = 0))
     \cup Failed("TRIGGER-TYPE-IDENTITY",
          (a.len = b.len /\ a.len >= 1 /\ a.a.type # b.a.type /\ a.a.val = b.a.val
           => once.pending = 1 /\ once.pendingChoice = b.a.choice))

\* 層を通す。selected = 0 は、その層に値の採用結果がない。
\* 境界は印を変えず、リゾルバーが適用するときだけ印をその層の所有者へ付け替える。

PassBarrier(tx) ==
  [anim |-> 0, stamp |-> tx.stamp, stampAnim |-> tx.stampAnim, disables |-> tx.disables]

PassScope(tx, layer, selected) ==
  LET afterBoundary ==
        [anim |-> IF ~tx.disables /\ tx.stamp = layer /\ tx.stampAnim # 0
                  THEN tx.stampAnim ELSE 0,
         stamp |-> tx.stamp, stampAnim |-> tx.stampAnim, disables |-> tx.disables]
  IN IF tx.disables \/ selected = 0
     THEN afterBoundary
     ELSE [anim |-> selected, stamp |-> layer, stampAnim |-> selected, disables |-> tx.disables]

Flow(tx, outerRole, innerRole, outerSel, innerSel) ==
  LET mid == IF outerRole = "scope" THEN PassScope(tx, "outer", outerSel)
             ELSE PassBarrier(tx)
  IN IF innerRole = "scope" THEN PassScope(mid, "inner", innerSel)
     ELSE PassBarrier(mid)

AfterOuterBoundary(tx, outerRole) ==
  IF outerRole = "scope"
  THEN [anim |-> IF ~tx.disables /\ tx.stamp = "outer" /\ tx.stampAnim # 0
                 THEN tx.stampAnim ELSE 0,
        stamp |-> tx.stamp, stampAnim |-> tx.stampAnim, disables |-> tx.disables]
  ELSE PassBarrier(tx)

PipelineFailures(tx, outerRole, innerRole, outerSel, innerSel) ==
  LET outerBoundary == AfterOuterBoundary(tx, outerRole)
      finished == Flow(tx, outerRole, innerRole, outerSel, innerSel)
      outerApplies == outerRole = "scope" /\ outerSel # 0
      innerApplies == innerRole = "scope" /\ innerSel # 0
      outerLeavesStamp == outerRole = "barrier" \/ outerSel = 0
  IN Failed("PIPELINE-UNSTAMPED-DIES",
        tx.stamp = "none" => outerBoundary.anim = 0 /\ outerBoundary.stamp = "none")
     \cup Failed("PIPELINE-DISABLES-HOLDS",
          tx.disables =>
            finished.anim = 0 /\ finished.stamp = tx.stamp
            /\ finished.stampAnim = tx.stampAnim)
     \cup Failed("PIPELINE-INNER-STRIPS-OUTER",
          /\ (~tx.disables /\ outerApplies /\ ~innerApplies
              => finished.anim = 0 /\ finished.stamp = "outer"
                 /\ finished.stampAnim = outerSel)
          /\ (~tx.disables /\ innerApplies
              => finished.anim = innerSel /\ finished.stamp = "inner"
                 /\ finished.stampAnim = innerSel))
     \cup Failed("PIPELINE-OWNER-RESTORES",
          /\ (~tx.disables /\ outerRole = "scope" /\ outerSel = 0
              /\ ~innerApplies /\ tx.stamp = "outer" /\ tx.stampAnim # 0
              => outerBoundary.anim = tx.stampAnim /\ outerBoundary.stamp = tx.stamp
                 /\ finished.anim = 0 /\ finished.stamp = tx.stamp
                 /\ finished.stampAnim = tx.stampAnim)
          /\ (~tx.disables /\ innerRole = "scope" /\ innerSel = 0 /\ outerLeavesStamp
              /\ tx.stamp = "inner" /\ tx.stampAnim # 0
              => outerBoundary.anim = 0 /\ outerBoundary.stamp = tx.stamp
                 /\ finished.anim = tx.stampAnim /\ finished.stamp = "inner"
                 /\ finished.stampAnim = tx.stampAnim))

ResolverFailures(anim, stamp, stampAnim, disables, selected) ==
  LET incoming == [anim |-> anim, stamp |-> stamp, stampAnim |-> stampAnim,
                   disables |-> disables]
      written == IF disables \/ selected = 0
                 THEN incoming
                 ELSE [anim |-> selected, stamp |-> "owner",
                       stampAnim |-> selected, disables |-> disables]
  IN Failed("RESOLVER-LEAVES-UNCHANGED",
        (disables \/ selected = 0) => written = incoming)
     \cup Failed("RESOLVER-PAIRS-STAMP",
          (~disables /\ selected # 0)
          => written.anim = selected /\ written.stamp = "owner"
             /\ written.stampAnim = selected /\ written.disables = disables)

ProxyFailures(choice, owner) ==
  LET facts == [anim |-> choice, stamp |-> owner, stampAnim |-> choice, disables |-> FALSE]
  IN Failed("PROXY-STAMPED-PAIR",
        facts.anim = choice /\ facts.stamp = owner /\ facts.stampAnim = choice
        /\ facts.disables = FALSE)

Init ==
  /\ phase = "ready"
  /\ ok = TRUE
  /\ failed = {}
  /\ tag = "init"
  /\ example = "init"

BoundaryStep ==
  /\ phase = "ready"
  /\ \E anim \in 0 .. 2 :
     \E stamp \in {"none", "self", "other"} :
     \E stampAnim \in 0 .. 2 :
     \E disables \in BOOLEAN :
     \E role \in {"scope", "barrier"} :
     \E warns \in BOOLEAN :
       /\ stamp = "none" => stampAnim = 0
       /\ LET input == [anim |-> anim, stamp |-> stamp, stampAnim |-> stampAnim,
                        disables |-> disables, role |-> role, warns |-> warns]
              failures == BoundaryFailuresChecked(input)
          IN /\ phase' = "checked"
             /\ tag' = "boundary"
             /\ example' = ToString(input)
             /\ failed' = failures
             /\ ok' = (failures = {})

HistoryStep ==
  /\ phase = "ready"
  /\ \E a \in Snaps :
     \E b \in Snaps :
       LET failures == HistoryFailures(a, b)
       IN /\ phase' = "checked"
          /\ tag' = "history"
          /\ example' = ToString([a |-> a, b |-> b])
          /\ failed' = failures
          /\ ok' = (failures = {})

PipelineStep ==
  /\ phase = "ready"
  /\ \E anim \in 0 .. 2 :
     \E stamp \in {"none", "outer", "inner", "other"} :
     \E stampAnim \in 0 .. 2 :
     \E disables \in BOOLEAN :
     \E outerRole \in {"scope", "barrier"} :
     \E innerRole \in {"scope", "barrier"} :
     \E outerSel \in 0 .. 2 :
     \E innerSel \in 0 .. 2 :
       /\ stamp = "none" => stampAnim = 0
       /\ LET tx == [anim |-> anim, stamp |-> stamp, stampAnim |-> stampAnim,
                     disables |-> disables]
              failures == PipelineFailures(tx, outerRole, innerRole, outerSel, innerSel)
          IN /\ phase' = "checked"
             /\ tag' = "pipeline"
             /\ example' = ToString([tx |-> tx, outerRole |-> outerRole,
                                     innerRole |-> innerRole,
                                     outerSel |-> outerSel, innerSel |-> innerSel])
             /\ failed' = failures
             /\ ok' = (failures = {})

ResolverStep ==
  /\ phase = "ready"
  /\ \E anim \in 0 .. 2 :
     \E stamp \in {"none", "owner", "other"} :
     \E stampAnim \in 0 .. 2 :
     \E disables \in BOOLEAN :
     \E selected \in 0 .. 2 :
       /\ stamp = "none" => stampAnim = 0
       /\ LET failures == ResolverFailures(anim, stamp, stampAnim, disables, selected)
          IN /\ phase' = "checked"
             /\ tag' = "resolver"
             /\ example' = ToString([anim |-> anim, stamp |-> stamp, stampAnim |-> stampAnim,
                                     disables |-> disables, selected |-> selected])
             /\ failed' = failures
             /\ ok' = (failures = {})

ProxyStep ==
  /\ phase = "ready"
  /\ \E choice \in 1 .. 2 :
     \E owner \in {"outer", "inner"} :
       LET failures == ProxyFailures(choice, owner)
       IN /\ phase' = "checked"
          /\ tag' = "proxy"
          /\ example' = ToString([choice |-> choice, owner |-> owner])
          /\ failed' = failures
          /\ ok' = (failures = {})

Next ==
  \/ BoundaryStep
  \/ HistoryStep
  \/ PipelineStep
  \/ ResolverStep
  \/ ProxyStep
  \/ /\ phase = "checked"
     /\ UNCHANGED vars

Spec == Init /\ [][Next]_vars

SpecHolds == ok

=============================================================================
