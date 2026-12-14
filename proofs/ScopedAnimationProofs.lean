set_option autoImplicit false

/-
ビュー木の境界と、トリガー配列の採用を、深さも長さも上限のない模型で表す。
Swift の実装そのものではない。対応は proofs/README.md に書く。
-/

namespace ScopedAnimationProofs

abbrev Owner := Nat

structure Stamp (α : Type) where
  owner : Owner
  anim : Option α

structure Tx (α : Type) where
  anim : Option α
  stamp : Option (Stamp α)
  disables : Bool

inductive Role (α : Type) where
  | barrier
  | scope (owner : Owner) (selected : Option α)

inductive Tree (α : Type) where
  | leaf
  | barrier (child : Tree α)
  | scope (owner : Owner) (selected : Option α) (child : Tree α)
  | siblings (left right : Tree α)

def Paired {α : Type} (tx : Tx α) : Prop :=
  ∀ choice, tx.anim = some choice → ∃ owner, tx.stamp = some ⟨owner, some choice⟩

def boundary {α : Type} (role : Role α) (tx : Tx α) : Tx α :=
  match role with
  | .barrier => { tx with anim := none }
  | .scope owner _ =>
    { tx with
      anim :=
        if tx.disables then
          none
        else
          match tx.stamp with
          | none => none
          | some stamp => if stamp.owner = owner then stamp.anim else none }

def applySelection {α : Type} (owner : Owner) (selected : Option α) (tx : Tx α) : Tx α :=
  if tx.disables then
    tx
  else
    match selected with
    | none => tx
    | some choice =>
      { anim := some choice, stamp := some ⟨owner, some choice⟩, disables := false }

def pass {α : Type} (role : Role α) (tx : Tx α) : Tx α :=
  match role with
  | .barrier => boundary role tx
  | .scope owner selected => applySelection owner selected (boundary role tx)

def deliveries {α : Type} : Tree α → Tx α → List (Tx α)
  | .leaf, tx => [tx]
  | .barrier child, tx =>
    let here := pass .barrier tx
    here :: deliveries child here
  | .scope owner selected child, tx =>
    let here := pass (.scope owner selected) tx
    here :: deliveries child here
  | .siblings left right, tx => deliveries left tx ++ deliveries right tx

theorem boundary_keeps_stamp {α : Type} (role : Role α) (tx : Tx α) :
    (boundary role tx).stamp = tx.stamp ∧ (boundary role tx).disables = tx.disables := by
  cases role <;> simp [boundary]

theorem barrier_strips_animation {α : Type} (tx : Tx α) :
    (pass .barrier tx).anim = none ∧
      (pass .barrier tx).stamp = tx.stamp ∧
      (pass .barrier tx).disables = tx.disables := by
  simp [pass, boundary]

theorem barrier_ignores_anim {α : Type} (tx : Tx α) (left right : Option α) :
    pass .barrier { tx with anim := left } = pass .barrier { tx with anim := right } := by
  simp [pass, boundary]

theorem animation_under_barrier_independent
    {α : Type} (child : Tree α) (tx : Tx α) (left right : Option α) :
    deliveries (.barrier child) { tx with anim := left } =
      deliveries (.barrier child) { tx with anim := right } := by
  simp [deliveries, barrier_ignores_anim tx left right]

theorem unstamped_dies_at_boundary {α : Type} (role : Role α) (tx : Tx α)
    (hstamp : tx.stamp = none) : (boundary role tx).anim = none := by
  cases role with
  | barrier => simp [boundary]
  | scope owner selected => cases hdis : tx.disables <;> simp [boundary, hdis, hstamp]

theorem resolver_leaves_unchanged_without_selection {α : Type} (owner : Owner) (tx : Tx α) :
    applySelection owner none tx = tx := by
  cases h : tx.disables <;> simp [applySelection, h]

theorem resolver_skips_when_disabled
    {α : Type} (owner : Owner) (selected : Option α) (tx : Tx α) (h : tx.disables = true) :
    applySelection owner selected tx = tx := by
  cases selected <;> simp [applySelection, h]

theorem scope_selection_reaches_content
    {α : Type} (owner : Owner) (choice : α) (tx : Tx α) (hdis : tx.disables = false) :
    let out := pass (.scope owner (some choice)) tx
    out.anim = some choice ∧ out.stamp = some ⟨owner, some choice⟩ ∧ out.disables = false := by
  cases hstamp : tx.stamp <;> simp [pass, boundary, applySelection, hdis, hstamp]

theorem scope_feeds_child
    {α : Type} (owner : Owner) (selected : Option α) (child : Tree α) (tx : Tx α) :
    deliveries (.scope owner selected child) tx =
      pass (.scope owner selected) tx ::
        deliveries child (pass (.scope owner selected) tx) := by
  rfl

theorem direct_leaf_sees_scope_animation
    {α : Type} (owner : Owner) (choice : α) (tx : Tx α) (hdis : tx.disables = false) :
    ∃ out,
      out ∈ deliveries (.scope owner (some choice) .leaf) tx ∧
        out.anim = some choice ∧
        out.stamp = some ⟨owner, some choice⟩ := by
  let out := pass (.scope owner (some choice)) tx
  refine ⟨out, ?_, ?_, ?_⟩
  · exact List.Mem.head (deliveries .leaf out)
  · exact (scope_selection_reaches_content owner choice tx hdis).1
  · exact (scope_selection_reaches_content owner choice tx hdis).2.1

theorem matching_scope_restores
    {α : Type} (owner : Owner) (choice : α) (tx : Tx α) (hdis : tx.disables = false)
    (hstamp : tx.stamp = some ⟨owner, some choice⟩) :
    (pass (.scope owner none) tx).anim = some choice ∧
      (pass (.scope owner none) tx).stamp = some ⟨owner, some choice⟩ := by
  simp [pass, boundary, applySelection, hdis, hstamp]

theorem mismatched_scope_strips
    {α : Type} (owner : Owner) (stamp : Stamp α) (tx : Tx α) (hdis : tx.disables = false)
    (hstamp : tx.stamp = some stamp) (hneq : stamp.owner ≠ owner) :
    (pass (.scope owner none) tx).anim = none ∧
      (pass (.scope owner none) tx).stamp = some stamp := by
  simp [pass, boundary, applySelection, hdis, hstamp, hneq]

theorem nested_mismatch_strips_outer
    {α : Type} (outer inner : Owner) (choice : α) (tx : Tx α) (hdis : tx.disables = false)
    (hneq : inner ≠ outer) :
    let outerTx := pass (.scope outer (some choice)) tx
    let innerTx := pass (.scope inner none) outerTx
    innerTx.anim = none ∧ innerTx.stamp = some ⟨outer, some choice⟩ := by
  have houter := scope_selection_reaches_content outer choice tx hdis
  have hstamp : (pass (.scope outer (some choice)) tx).stamp = some ⟨outer, some choice⟩ :=
    houter.2.1
  have hdis' : (pass (.scope outer (some choice)) tx).disables = false := houter.2.2
  have hneq' : (⟨outer, some choice⟩ : Stamp α).owner ≠ inner := by
    simpa using hneq.symm
  exact mismatched_scope_strips inner ⟨outer, some choice⟩ _ hdis' hstamp hneq'

theorem nested_inner_selection_owns_result
    {α : Type} (outer inner : Owner) (outerChoice innerChoice : α) (tx : Tx α)
    (hdis : tx.disables = false) :
    let out :=
      pass (.scope inner (some innerChoice)) (pass (.scope outer (some outerChoice)) tx)
    out.anim = some innerChoice ∧ out.stamp = some ⟨inner, some innerChoice⟩ := by
  have houter := scope_selection_reaches_content outer outerChoice tx hdis
  have hdis' : (pass (.scope outer (some outerChoice)) tx).disables = false := houter.2.2
  have hinner :=
    scope_selection_reaches_content inner innerChoice
      (pass (.scope outer (some outerChoice)) tx) hdis'
  exact ⟨hinner.1, hinner.2.1⟩

theorem nested_distinct_inner_is_not_outer
    {α : Type} (outer inner : Owner) (outerChoice innerChoice : α) (tx : Tx α)
    (hdis : tx.disables = false) (hdiff : innerChoice ≠ outerChoice) :
    (pass (.scope inner (some innerChoice)) (pass (.scope outer (some outerChoice)) tx)).anim ≠
      some outerChoice := by
  intro hsame
  have hinner := nested_inner_selection_owns_result outer inner outerChoice innerChoice tx hdis
  have : some innerChoice = some outerChoice := hinner.1.symm.trans hsame
  injection this with hchoice
  exact hdiff hchoice

def afterBarriers {α : Type} : Nat → Tx α → Tx α
  | 0, tx => tx
  | n + 1, tx => afterBarriers n (pass .barrier tx)

def underBarriers {α : Type} : Nat → Tree α → Tree α
  | 0, tree => tree
  | n + 1, tree => .barrier (underBarriers n tree)

theorem afterBarriers_stamp {α : Type} (n : Nat) (tx : Tx α) :
    (afterBarriers n tx).stamp = tx.stamp := by
  induction n generalizing tx with
  | zero => rfl
  | succ n ih =>
    calc
      (afterBarriers (n + 1) tx).stamp = (afterBarriers n (pass .barrier tx)).stamp := rfl
      _ = (pass .barrier tx).stamp := ih _
      _ = tx.stamp := (barrier_strips_animation tx).2.1

theorem afterBarriers_disables {α : Type} (n : Nat) (tx : Tx α) :
    (afterBarriers n tx).disables = tx.disables := by
  induction n generalizing tx with
  | zero => rfl
  | succ n ih =>
    calc
      (afterBarriers (n + 1) tx).disables
          = (afterBarriers n (pass .barrier tx)).disables := rfl
      _ = (pass .barrier tx).disables := ih _
      _ = tx.disables := (barrier_strips_animation tx).2.2

theorem afterBarriers_succ_anim {α : Type} (n : Nat) (tx : Tx α) :
    (afterBarriers (n + 1) tx).anim = none := by
  induction n generalizing tx with
  | zero => simp [afterBarriers, barrier_strips_animation]
  | succ n ih => simpa [afterBarriers] using ih (pass .barrier tx)

theorem nested_mismatch_after_any_barriers
    {α : Type} (n : Nat) (outer inner : Owner) (choice : α) (tx : Tx α)
    (hdis : tx.disables = false) (hneq : inner ≠ outer) :
    let outerTx := pass (.scope outer (some choice)) tx
    let atInner := pass (.scope inner none) (afterBarriers n outerTx)
    atInner.anim = none ∧ atInner.stamp = some ⟨outer, some choice⟩ := by
  have houter := scope_selection_reaches_content outer choice tx hdis
  have hstamp : (afterBarriers n (pass (.scope outer (some choice)) tx)).stamp =
      some ⟨outer, some choice⟩ := by
    simpa [houter.2.1] using afterBarriers_stamp n (pass (.scope outer (some choice)) tx)
  have hdis' : (afterBarriers n (pass (.scope outer (some choice)) tx)).disables = false := by
    simpa [houter.2.2] using afterBarriers_disables n (pass (.scope outer (some choice)) tx)
  have howner : (⟨outer, some choice⟩ : Stamp α).owner ≠ inner := by simpa using hneq.symm
  exact mismatched_scope_strips inner ⟨outer, some choice⟩ _ hdis' hstamp howner

theorem underBarriers_observes_child
    {α : Type} (n : Nat) (child : Tree α) (tx : Tx α) :
    ∀ out ∈ deliveries child (afterBarriers n tx), out ∈ deliveries (underBarriers n child) tx := by
  induction n generalizing tx with
  | zero =>
    intro out hout
    exact hout
  | succ n ih =>
    intro out hout
    unfold underBarriers deliveries
    exact List.Mem.tail (pass .barrier tx) (ih (pass .barrier tx) out hout)

theorem owner_restores_below_barrier
    {α : Type} (owner : Owner) (choice : α) (tx : Tx α) (hdis : tx.disables = false)
    (hstamp : tx.stamp = some ⟨owner, some choice⟩) :
    let mid := pass .barrier tx
    let done := pass (.scope owner none) mid
    mid.anim = none ∧ mid.stamp = tx.stamp ∧ done.anim = some choice ∧ done.stamp = tx.stamp := by
  have hmid := barrier_strips_animation tx
  have hdis' : (pass .barrier tx).disables = false := by simpa [hdis] using hmid.2.2
  have hstamp' : (pass .barrier tx).stamp = some ⟨owner, some choice⟩ := by simpa [hstamp] using hmid.2.1
  have hdone := matching_scope_restores owner choice (pass .barrier tx) hdis' hstamp'
  exact ⟨hmid.1, hmid.2.1, hdone.1, hdone.2.trans hstamp.symm⟩

theorem owner_restores_after_any_barriers
    {α : Type} (n : Nat) (owner : Owner) (choice : α) (tx : Tx α) (hdis : tx.disables = false)
    (hstamp : tx.stamp = some ⟨owner, some choice⟩) :
    let done := pass (.scope owner none) (afterBarriers (n + 1) tx)
    done.anim = some choice ∧ done.stamp = some ⟨owner, some choice⟩ := by
  have hstamp' : (afterBarriers (n + 1) tx).stamp = some ⟨owner, some choice⟩ := by
    simpa [hstamp] using afterBarriers_stamp (n + 1) tx
  have hdis' : (afterBarriers (n + 1) tx).disables = false := by
    simpa [hdis] using afterBarriers_disables (n + 1) tx
  exact matching_scope_restores owner choice (afterBarriers (n + 1) tx) hdis' hstamp'

theorem pass_respects_disables
    {α : Type} (role : Role α) (tx : Tx α) (h : tx.disables = true) :
    (pass role tx).anim = none ∧ (pass role tx).stamp = tx.stamp ∧
      (pass role tx).disables = true := by
  cases role with
  | barrier => simp [pass, boundary, h]
  | scope owner selected => cases selected <;> simp [pass, boundary, applySelection, h]

theorem deliveries_respect_disables
    {α : Type} (tree : Tree α) (tx : Tx α) (hdis : tx.disables = true) (hanim : tx.anim = none) :
    ∀ out ∈ deliveries tree tx, out.anim = none ∧ out.stamp = tx.stamp ∧ out.disables = true := by
  induction tree generalizing tx with
  | leaf =>
    intro out hout
    simp only [deliveries] at hout
    cases hout with
    | head => exact ⟨hanim, rfl, hdis⟩
    | tail _ hmem => cases hmem
  | barrier child ih =>
    intro out hout
    have hhere := pass_respects_disables .barrier tx hdis
    simp only [deliveries] at hout
    cases hout with
    | head => exact hhere
    | tail _ hmem =>
      have ih' := ih (pass .barrier tx) hhere.2.2 hhere.1 out hmem
      exact ⟨ih'.1, hhere.2.1 ▸ ih'.2.1, ih'.2.2⟩
  | scope owner selected child ih =>
    intro out hout
    have hhere := pass_respects_disables (.scope owner selected) tx hdis
    simp only [deliveries] at hout
    cases hout with
    | head => exact hhere
    | tail _ hmem =>
      have ih' := ih (pass (.scope owner selected) tx) hhere.2.2 hhere.1 out hmem
      exact ⟨ih'.1, hhere.2.1 ▸ ih'.2.1, ih'.2.2⟩
  | siblings left right ihl ihr =>
    intro out hout
    simp [deliveries, List.mem_append] at hout
    cases hout with
    | inl hmem => exact ihl tx hdis hanim out hmem
    | inr hmem => exact ihr tx hdis hanim out hmem

theorem disables_holds_under_barrier
    {α : Type} (child : Tree α) (tx : Tx α) (h : tx.disables = true) :
    ∀ out ∈ deliveries (.barrier child) tx,
      out.anim = none ∧ out.stamp = tx.stamp ∧ out.disables = true := by
  intro out hout
  have hhere := pass_respects_disables .barrier tx h
  simp only [deliveries] at hout
  cases hout with
  | head => exact hhere
  | tail _ hmem =>
    have ih := deliveries_respect_disables child (pass .barrier tx) hhere.2.2 hhere.1 out hmem
    exact ⟨ih.1, hhere.2.1 ▸ ih.2.1, ih.2.2⟩

theorem disables_holds_under_scope
    {α : Type} (owner : Owner) (selected : Option α) (child : Tree α) (tx : Tx α)
    (h : tx.disables = true) :
    ∀ out ∈ deliveries (.scope owner selected child) tx,
      out.anim = none ∧ out.stamp = tx.stamp ∧ out.disables = true := by
  intro out hout
  have hhere := pass_respects_disables (.scope owner selected) tx h
  simp only [deliveries] at hout
  cases hout with
  | head => exact hhere
  | tail _ hmem =>
    have ih :=
      deliveries_respect_disables child (pass (.scope owner selected) tx) hhere.2.2 hhere.1 out hmem
    exact ⟨ih.1, hhere.2.1 ▸ ih.2.1, ih.2.2⟩

theorem pass_is_paired {α : Type} (role : Role α) (tx : Tx α) : Paired (pass role tx) := by
  intro choice h
  cases role with
  | barrier => simp [pass, boundary] at h
  | scope owner selected =>
    cases hdis : tx.disables with
    | true => simp [pass, boundary, applySelection, hdis] at h
    | false =>
      cases selected with
      | some chosen =>
        have hfields := scope_selection_reaches_content owner chosen tx hdis
        have heq : some chosen = some choice := hfields.1.symm.trans h
        injection heq with hchoice
        subst hchoice
        exact ⟨owner, hfields.2.1⟩
      | none =>
        cases hstamp : tx.stamp with
        | none => simp [pass, boundary, applySelection, hdis, hstamp] at h
        | some stamp =>
          by_cases howner : stamp.owner = owner
          · cases hanim : stamp.anim with
            | none => simp [pass, boundary, applySelection, hdis, hstamp, howner, hanim] at h
            | some restored =>
              simp [pass, boundary, applySelection, hdis, hstamp, howner, hanim] at h
              cases h
              cases stamp with
              | mk stampOwner stampAnim =>
                have hkeep : (pass (.scope owner none) tx).stamp = tx.stamp := by
                  simp [pass, boundary, applySelection, hdis]
                subst howner
                subst hanim
                exact ⟨stampOwner, hkeep.trans hstamp⟩
          · simp [pass, boundary, applySelection, hdis, hstamp, howner] at h

theorem paired_reaches_every_descendant
    {α : Type} (tree : Tree α) (tx : Tx α) (h : Paired tx) :
    ∀ out ∈ deliveries tree tx, Paired out := by
  induction tree generalizing tx with
  | leaf =>
    intro out hout
    simp only [deliveries] at hout
    cases hout with
    | head => exact h
    | tail _ hmem => cases hmem
  | barrier child ih =>
    intro out hout
    have hhere : Paired (pass .barrier tx) := pass_is_paired .barrier tx
    simp only [deliveries] at hout
    cases hout with
    | head => exact hhere
    | tail _ hmem => exact ih (pass .barrier tx) hhere out hmem
  | scope owner selected child ih =>
    intro out hout
    have hhere : Paired (pass (.scope owner selected) tx) :=
      pass_is_paired (.scope owner selected) tx
    simp only [deliveries] at hout
    cases hout with
    | head => exact hhere
    | tail _ hmem => exact ih (pass (.scope owner selected) tx) hhere out hmem
  | siblings left right ihl ihr =>
    intro out hout
    simp [deliveries, List.mem_append] at hout
    cases hout with
    | inl hmem => exact ihl tx h out hmem
    | inr hmem => exact ihr tx h out hmem

theorem animation_inside_barrier_is_paired
    {α : Type} (child : Tree α) (tx : Tx α) :
    ∀ out ∈ deliveries (.barrier child) tx, Paired out := by
  intro out hout
  have hhere : Paired (pass .barrier tx) := pass_is_paired .barrier tx
  simp only [deliveries] at hout
  cases hout with
  | head => exact hhere
  | tail _ hmem => exact paired_reaches_every_descendant child (pass .barrier tx) hhere out hmem

def proxyTx {α : Type} (owner : Owner) (choice : α) : Tx α where
  anim := some choice
  stamp := some ⟨owner, some choice⟩
  disables := false

theorem proxy_pairs_stamp {α : Type} (owner : Owner) (choice : α) :
    (proxyTx owner choice).anim = some choice ∧
      (proxyTx owner choice).stamp = some ⟨owner, some choice⟩ ∧
      (proxyTx owner choice).disables = false ∧
      Paired (proxyTx owner choice) := by
  refine ⟨rfl, rfl, rfl, ?_⟩
  intro choice' h
  cases h
  exact ⟨owner, rfl⟩

theorem proxy_restores_at_owner
    {α : Type} (owner : Owner) (choice : α) :
    (pass (.scope owner none) (proxyTx owner choice)).anim = some choice ∧
      (pass (.scope owner none) (proxyTx owner choice)).stamp =
        some ⟨owner, some choice⟩ := by
  exact matching_scope_restores owner choice (proxyTx owner choice) rfl rfl

theorem proxy_dies_at_other_scope
    {α : Type} (owner other : Owner) (choice : α) (hneq : other ≠ owner) :
    (pass (.scope other none) (proxyTx owner choice)).anim = none ∧
      (pass (.scope other none) (proxyTx owner choice)).stamp =
        some ⟨owner, some choice⟩ := by
  exact mismatched_scope_strips other ⟨owner, some choice⟩ (proxyTx owner choice) rfl rfl hneq.symm

structure Slot where
  typeTag : Nat
  value : Nat
  choice : Nat

def sameValue (left right : Slot) : Bool :=
  left.typeTag == right.typeTag && left.value == right.value

def firstChange : List Slot → List Slot → Option (Nat × Nat)
  | [], _ => none
  | _ :: _, [] => none
  | headPrev :: tailPrev, headCurr :: tailCurr =>
    if sameValue headPrev headCurr then
      match firstChange tailPrev tailCurr with
      | none => none
      | some (index, choice) => some (index + 1, choice)
    else
      some (0, headCurr.choice)

inductive TriggerChange where
  | unchanged
  | structureReset
  | values (index : Nat) (choice : Nat)

def classify (prev curr : List Slot) : TriggerChange :=
  if prev.length = curr.length then
    match firstChange prev curr with
    | none => .unchanged
    | some (index, choice) => .values index choice
  else
    .structureReset

def valuesMatch : List Slot → List Slot → Bool
  | [], [] => true
  | headPrev :: tailPrev, headCurr :: tailCurr =>
    sameValue headPrev headCurr && valuesMatch tailPrev tailCurr
  | _, _ => false

theorem firstChange_self (slots : List Slot) : firstChange slots slots = none := by
  induction slots with
  | nil => rfl
  | cons head tail ih => simp [firstChange, sameValue, ih]

theorem classify_same_snapshot_is_unchanged (slots : List Slot) :
    classify slots slots = .unchanged := by
  simp [classify, firstChange_self]

theorem classify_length_mismatch_resets (prev curr : List Slot) (h : prev.length ≠ curr.length) :
    classify prev curr = .structureReset := by
  simp [classify, h]

theorem classify_values_iff (prev curr : List Slot) (index choice : Nat) :
    classify prev curr = .values index choice ↔
      prev.length = curr.length ∧ firstChange prev curr = some (index, choice) := by
  constructor
  · intro h
    unfold classify at h
    split at h
    · next hlen =>
      cases hfc : firstChange prev curr with
      | none => simp [hfc] at h
      | some pair =>
        cases pair with
        | mk foundIndex foundChoice =>
          have hvalues := h
          simp [hfc] at hvalues
          obtain ⟨hindex, hchoice⟩ := hvalues
          subst hindex
          subst hchoice
          exact And.intro hlen rfl
    · next _ => cases h
  · intro h
    unfold classify
    simp [h.1, h.2]

theorem earliest_change_wins
    (headPrev headCurr : Slot) (tailPrev tailCurr : List Slot)
    (hdiff : sameValue headPrev headCurr = false)
    (hlen : (headPrev :: tailPrev).length = (headCurr :: tailCurr).length) :
    classify (headPrev :: tailPrev) (headCurr :: tailCurr) = .values 0 headCurr.choice := by
  apply (classify_values_iff _ _ 0 headCurr.choice).mpr
  refine ⟨hlen, ?_⟩
  simp [firstChange, hdiff]

theorem later_change_does_not_move_winner
    (headPrev headCurr : Slot) (tailPrev tailCurr : List Slot) (index choice : Nat)
    (hhead : sameValue headPrev headCurr = true)
    (h : classify tailPrev tailCurr = .values index choice) :
    classify (headPrev :: tailPrev) (headCurr :: tailCurr) = .values (index + 1) choice := by
  have htail := (classify_values_iff tailPrev tailCurr index choice).mp h
  apply (classify_values_iff _ _ (index + 1) choice).mpr
  refine ⟨by simp [htail.1], ?_⟩
  simp [firstChange, hhead, htail.2]

theorem classify_zero_means_head_diff
    (headPrev headCurr : Slot) (tailPrev tailCurr : List Slot) (choice : Nat)
    (h : classify (headPrev :: tailPrev) (headCurr :: tailCurr) = .values 0 choice) :
    sameValue headPrev headCurr = false ∧ headCurr.choice = choice := by
  have hfirst := ((classify_values_iff _ _ 0 choice).mp h).2
  cases hsame : sameValue headPrev headCurr with
  | false =>
    simp [firstChange, hsame] at hfirst
    cases hfirst
    exact And.intro rfl rfl
  | true =>
    simp [firstChange, hsame] at hfirst
    cases hfc : firstChange tailPrev tailCurr with
    | none => simp [hfc] at hfirst
    | some pair =>
      cases pair with
      | mk earlier found =>
        simp [hfc] at hfirst

theorem classify_peels_matching_head
    (headPrev headCurr : Slot) (tailPrev tailCurr : List Slot) (index choice : Nat)
    (hsame : sameValue headPrev headCurr = true)
    (h : classify (headPrev :: tailPrev) (headCurr :: tailCurr) = .values index choice) :
    ∃ earlier, index = earlier + 1 ∧ classify tailPrev tailCurr = .values earlier choice := by
  have hspec := (classify_values_iff _ _ index choice).mp h
  have hfirst := hspec.2
  simp [firstChange, hsame] at hfirst
  cases hfc : firstChange tailPrev tailCurr with
  | none => simp [hfc] at hfirst
  | some pair =>
    cases pair with
    | mk earlier found =>
      simp [hfc] at hfirst
      obtain ⟨hindex, hchoice⟩ := hfirst
      refine ⟨earlier, hindex.symm, ?_⟩
      apply (classify_values_iff tailPrev tailCurr earlier choice).mpr
      refine ⟨?_, ?_⟩
      · simpa using hspec.1
      · simpa [hchoice] using hfc

theorem type_tag_difference_is_a_change
    (headPrev headCurr : Slot) (tailPrev tailCurr : List Slot)
    (hlen : (headPrev :: tailPrev).length = (headCurr :: tailCurr).length)
    (htag : headPrev.typeTag ≠ headCurr.typeTag) (hval : headPrev.value = headCurr.value) :
    classify (headPrev :: tailPrev) (headCurr :: tailCurr) = .values 0 headCurr.choice := by
  have hdiff : sameValue headPrev headCurr = false := by simp [sameValue, htag, hval]
  exact earliest_change_wins headPrev headCurr tailPrev tailCurr hdiff hlen

def rewriteChoice (choice : Nat) : List Slot → List Slot
  | [] => []
  | slot :: slots => { slot with choice := choice } :: rewriteChoice choice slots

theorem rewriteChoice_length (choice : Nat) (slots : List Slot) :
    (rewriteChoice choice slots).length = slots.length := by
  induction slots with
  | nil => rfl
  | cons _ tail ih => simp [rewriteChoice, ih]

theorem sameValue_rewrite (left right : Slot) (choice : Nat) :
    sameValue left { right with choice := choice } = sameValue left right := by
  simp [sameValue]

theorem valuesMatch_lengths (prev curr : List Slot) (h : valuesMatch prev curr = true) :
    prev.length = curr.length := by
  induction prev generalizing curr with
  | nil =>
    cases curr with
    | nil => rfl
    | cons => simp [valuesMatch] at h
  | cons headPrev tailPrev ih =>
    cases curr with
    | nil => simp [valuesMatch] at h
    | cons headCurr tailCurr =>
      simp [valuesMatch] at h
      have htail : valuesMatch tailPrev tailCurr = true := by
        cases hsame : sameValue headPrev headCurr <;> simp [hsame] at h <;> simpa using h
      simp [ih tailCurr htail]

theorem firstChange_none_of_valuesMatch (prev curr : List Slot)
    (h : valuesMatch prev curr = true) : firstChange prev curr = none := by
  induction prev generalizing curr with
  | nil =>
    cases curr with
    | nil => rfl
    | cons => simp [valuesMatch] at h
  | cons headPrev tailPrev ih =>
    cases curr with
    | nil => simp [valuesMatch] at h
    | cons headCurr tailCurr =>
      simp [valuesMatch] at h
      have hsame : sameValue headPrev headCurr = true := by
        cases hflag : sameValue headPrev headCurr <;> simp [hflag] at h
        rfl
      have htail : valuesMatch tailPrev tailCurr = true := by
        cases hflag : sameValue headPrev headCurr <;> simp [hflag] at h
        simpa using h
      simp [firstChange, hsame, ih tailCurr htail]

theorem choice_alone_does_not_change (prev curr : List Slot)
    (h : valuesMatch prev curr = true) : classify prev curr = .unchanged := by
  have hlen := valuesMatch_lengths prev curr h
  have hfirst := firstChange_none_of_valuesMatch prev curr h
  simp [classify, hlen, hfirst]

theorem valuesMatch_rewrite (prev curr : List Slot) (choice : Nat) :
    valuesMatch prev (rewriteChoice choice curr) = valuesMatch prev curr := by
  induction prev generalizing curr with
  | nil => cases curr <;> simp [valuesMatch, rewriteChoice]
  | cons headPrev tailPrev ih =>
    cases curr with
    | nil => simp [valuesMatch, rewriteChoice]
    | cons headCurr tailCurr =>
      simp [valuesMatch, rewriteChoice, sameValue, ih]

theorem rewritten_choice_alone_does_not_change
    (prev curr : List Slot) (choice : Nat) (h : valuesMatch prev curr = true) :
    classify prev (rewriteChoice choice curr) = .unchanged := by
  exact choice_alone_does_not_change prev (rewriteChoice choice curr)
    (by simpa [valuesMatch_rewrite] using h)

theorem firstChange_rewrite (prev curr : List Slot) (choice : Nat) :
    firstChange prev (rewriteChoice choice curr) =
      (firstChange prev curr).map fun pair => (pair.1, choice) := by
  induction prev generalizing curr with
  | nil => cases curr <;> rfl
  | cons headPrev tailPrev ih =>
    cases curr with
    | nil => rfl
    | cons headCurr tailCurr =>
      have hrew := sameValue_rewrite headPrev headCurr choice
      cases hflag : sameValue headPrev headCurr with
      | false => simp [firstChange, rewriteChoice, hflag, hrew]
      | true =>
        simp [firstChange, rewriteChoice, hflag, hrew, ih tailCurr]
        cases hfc : firstChange tailPrev tailCurr with
        | none => simp
        | some pair => cases pair <;> simp

theorem index_ignores_choice
    (prev curr : List Slot) (index oldChoice choice : Nat)
    (h : classify prev curr = .values index oldChoice) :
    classify prev (rewriteChoice choice curr) = .values index choice := by
  have hspec := (classify_values_iff prev curr index oldChoice).mp h
  apply (classify_values_iff prev (rewriteChoice choice curr) index choice).mpr
  refine ⟨?_, ?_⟩
  · simpa [rewriteChoice_length] using hspec.1
  · simp [firstChange_rewrite, hspec.2]

structure History where
  baseline : List Slot
  pending : Option (Nat × Nat)

def History.resolve (history : History) (snap : List Slot) : History :=
  match classify history.baseline snap with
  | .unchanged => history
  | .structureReset => { baseline := snap, pending := none }
  | .values index choice => { baseline := snap, pending := some (index, choice) }

theorem resolve_baseline_has_no_pending (snap : List Slot) :
    (History.resolve { baseline := snap, pending := none } snap).pending = none := by
  simp [History.resolve, classify_same_snapshot_is_unchanged]

theorem resolve_keeps_pending_when_unchanged
    (history : History) (snap : List Slot) (pending : Nat × Nat)
    (hpending : history.pending = some pending)
    (hchange : classify history.baseline snap = .unchanged) :
    (History.resolve history snap).pending = some pending := by
  simp [History.resolve, hchange, hpending]

theorem resolve_structure_reset_clears_pending
    (history : History) (snap : List Slot) (h : history.baseline.length ≠ snap.length) :
    (History.resolve history snap).pending = none ∧
      (History.resolve history snap).baseline = snap := by
  simp [History.resolve, classify_length_mismatch_resets history.baseline snap h]

theorem resolve_twice_is_stable (history : History) (snap : List Slot) :
    History.resolve (History.resolve history snap) snap = History.resolve history snap := by
  cases hchange : classify history.baseline snap with
  | unchanged => simp [History.resolve, hchange]
  | structureReset => simp [History.resolve, hchange, classify_same_snapshot_is_unchanged]
  | values index choice => simp [History.resolve, hchange, classify_same_snapshot_is_unchanged]

end ScopedAnimationProofs
