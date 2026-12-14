# 証明を日常の言葉で

この文書は、`proofs/ScopedAnimationProofs.lean` の定理が何を言っているかを、数式の読み方を前提にせず説明します。
識別子は模型・TLA+・Swift のテストを突き合わせるための名前です。

## 何を証明していて、何を証明していないか

証明の対象は模型です。ビューを、葉・バリア・スコープ・兄弟の四つで表し、トランザクションを「アニメーション欄・持ち主の印・無効化」の三つで表します。
トリガーは、型の番号・値の番号・曲線の番号を並べたリストです。深さにも、リストの長さにも、上限はありません。兄弟は二分木で枝分かれするので、有限の幅はすべて表せます。

これは Swift のソースを一行ずつ証明したものではありません。
模型と `ScopedAnimationDecision` が同じ規則を守るかは、Swift の網羅テストが見ます。
SwiftUI が画面の中でトランザクションを本当に届けるかは、Mac と iOS のホストテストが見ます。その届ける挙動は [SwiftUI の前提](../docs/swiftui-assumptions.md) に書いた観測であり、Lean の定理ではありません。

TLC（`Specs/ScopedAnimation.tla`）は、同じ種類の規則を、アニメーション 2 種・層 2 段のような有限の範囲で総当たりします。
Lean はその上限を外して、「どの深さでも、どの長さでも」を証明します。見ている規則の対応は下の表です。

DEBUG の「漏れ」や「別スコープを消した」という知らせは、動きの到達ではなく診断です。この模型には入れていません。診断の有無は Swift のテストが見ます。

依存は Lean 本体だけです。Mathlib は使いません。toolchain は `lean-toolchain` に固定しています。
`scripts/check-lean-proofs.sh` は、`sorry`・`admit`・`axiom` が証明ファイルに無いことを確認してから `lake build` します。

ローカルでは、elan を入れたうえでリポジトリのルートから次を実行します。

```sh
bash scripts/check-lean-proofs.sh
```

## 定理

「中身」は、そのノードを通過した直後のトランザクションです。さらに下のバリアや別スコープは、そこから先で再び外せます。

| 定理 | 日常の言葉 | TLA+ | Swift |
| --- | --- | --- | --- |
| `barrier_strips_animation` | バリアを出た直後、アニメーション欄は空。印と無効化はそのまま | `BOUNDARY-STRIP` | `DecisionSpecTests.boundaryContract`、`AnimationBarriersTests` |
| `barrier_ignores_anim` | バリアの出力は、入ってきたアニメーション欄の中身を見ない | `BOUNDARY-STRIP` | 同上 |
| `animation_under_barrier_independent` | バリアの下は、木がどれだけ深く枝分かれしていても、入ってきたアニメーション欄を変えても結果が変わらない | `BOUNDARY-STRIP`、`PIPELINE-UNSTAMPED-DIES` | `AnimationBarriersTests`、`DecisionSpecTests.pipelineContract` |
| `unstamped_dies_at_boundary` | 印のないアニメーションは、最初の境界で消える | `PIPELINE-UNSTAMPED-DIES` | `DecisionSpecTests.pipelineContract` |
| `animation_inside_barrier_is_paired` | バリアの内側で観測されるアニメーションは、無いか、持ち主の印と組になっている | `PIPELINE-UNSTAMPED-DIES`、`RESOLVER-PAIRS-STAMP` | `DecisionSpecTests.pipelineContract` |
| `scope_selection_reaches_content` | 無効化されていなければ、スコープが選んだアニメーションと、そのスコープの印が中身に届く | `RESOLVER-PAIRS-STAMP` | `DecisionSpecTests.resolverAndProxyContract`、`AnimationValuesTests.testValueDrivenScopeBlocksAncestorsAndAnimatesItsValueWithStamp` |
| `scope_feeds_child` | 子の木が受け取るのは、そのスコープを通過した直後のトランザクションそのもの | `RESOLVER-PAIRS-STAMP` | 同上 |
| `direct_leaf_sees_scope_animation` | 直下の葉は、そのスコープ自身のアニメーションを観測する | `RESOLVER-PAIRS-STAMP` | 同上 |
| `matching_scope_restores` | 選択が無いスコープでも、印の持ち主が自分なら、印の中のアニメーションを戻す | `BOUNDARY-RESTORE-OWNER` | `DecisionSpecTests.boundaryContract`、`AnimationProxiesTests.testProxyAnimationOverrideIsUsedWhenBoundaryRestores` |
| `mismatched_scope_strips` | 印の持ち主が自分でなく、自分の選択も無いなら、アニメーションは空のまま、印は残る | `PIPELINE-INNER-STRIPS-OUTER` | `DecisionSpecTests.pipelineContract` |
| `nested_mismatch_strips_outer` | 外側が自分のアニメーションを付けても、持ち主の違う内側はそれを実行しない。印は外側のまま残る | `PIPELINE-INNER-STRIPS-OUTER` | `AnimationProxiesTests.testNestedScopeBoundaryLetsInnerScopeWin`、`AnimationValuesTests.testNestedValueDrivenScopeStripsAncestorValueAnimationAtDescendantBoundary` |
| `nested_mismatch_after_any_barriers` | 外側と内側の間にバリアが何枚あっても、同じことが起きる | `PIPELINE-INNER-STRIPS-OUTER`、`BOUNDARY-STAMP-PASSES` | 同上、`AnimationProxiesTests.testProxyDrivenScopeWorksBelowAnimationBarrier` |
| `nested_inner_selection_owns_result` | 内側に自分の選択があれば、結果は内側のアニメーションと内側の印になる | `PIPELINE-INNER-STRIPS-OUTER`、`RESOLVER-PAIRS-STAMP` | `AnimationValuesTests.testValueDrivenScopeRestampsEqualAnimationForInnerScopeOwnership` |
| `nested_distinct_inner_is_not_outer` | 内側の選択が外側と違う値なら、内側のアニメーション欄は外側の値ではない | `PIPELINE-INNER-STRIPS-OUTER` | 同上 |
| `boundary_keeps_stamp` | 境界は印を消さず、無効化も変えない | `BOUNDARY-STAMP-PASSES` | `DecisionSpecTests.boundaryContract` |
| `afterBarriers_stamp` | バリアを何枚通しても印は変わらない | `BOUNDARY-STAMP-PASSES` | 同上 |
| `afterBarriers_disables` | バリアを何枚通しても無効化は変わらない | `PIPELINE-DISABLES-HOLDS` | `DecisionSpecTests.pipelineContract` |
| `afterBarriers_succ_anim` | バリアを 1 枚以上通したあとのアニメーション欄は空 | `BOUNDARY-STRIP` | `AnimationBarriersTests` |
| `underBarriers_observes_child` | バリアを重ねた木のいちばん内側では、その枚数だけ通したトランザクションが見える | `BOUNDARY-STAMP-PASSES` | 模型を木へ戻すための対応。ホストテストは `AnimationBarriersTests` |
| `owner_restores_below_barrier` | バリアはアニメーションを空にするが印は残し、その下の持ち主のスコープが戻す | `PIPELINE-OWNER-RESTORES` | `AnimationProxiesTests.testProxyDrivenScopeWorksBelowAnimationBarrier`、`DecisionSpecTests.pipelineContract` |
| `owner_restores_after_any_barriers` | バリアが何枚続いても、一致する持ち主はその印を戻せる | `PIPELINE-OWNER-RESTORES` | 同上 |
| `pass_respects_disables` | 無効化されていると、境界はアニメーションを空のままにし、印を付け替えない | `PIPELINE-DISABLES-HOLDS` | `DecisionSpecTests.pipelineContract` |
| `deliveries_respect_disables` | 入口が無効かつアニメーション空なら、木のどこを観測してもアニメーションは空で、印は入口のまま | `PIPELINE-DISABLES-HOLDS` | 同上 |
| `disables_holds_under_barrier` | 無効化されたトランザクションは、バリアの下のどの深さでもアニメーションしない | `PIPELINE-DISABLES-HOLDS` | `AnimationProxiesTests.testProxyDrivenScopeHonorsDisabledAnimations`、`AnimationValuesTests.testValueDrivenScopeHonorsDisabledAnimations` |
| `disables_holds_under_scope` | スコープの下でも同じ | `PIPELINE-DISABLES-HOLDS` | 同上 |
| `resolver_leaves_unchanged_without_selection` | 選ぶアニメーションが無いとき、値の適用はトランザクションをそのまま返す | `RESOLVER-LEAVES-UNCHANGED` | `DecisionSpecTests.resolverAndProxyContract` |
| `resolver_skips_when_disabled` | 無効化中は、選択があっても値の適用は何もしない | `RESOLVER-LEAVES-UNCHANGED`、`PIPELINE-DISABLES-HOLDS` | 同上 |
| `pass_is_paired` | 境界を 1 枚通した出力は、アニメーションが無いか、印とそのアニメーションが組になっている | `RESOLVER-PAIRS-STAMP`、`BOUNDARY-STRIP` | `DecisionSpecTests.boundaryContract` |
| `paired_reaches_every_descendant` | 入口がすでにその組なら、子孫のどこを見ても組のまま | `RESOLVER-PAIRS-STAMP` | 同上 |
| `proxy_pairs_stamp` | 操作で渡すアニメーションは、持ち主の印と同じ一つの選択 | `PROXY-STAMPED-PAIR` | `DecisionSpecTests.resolverAndProxyContract`、`AnimationProxiesTests.testProxyDrivenScopeStampsWithTransaction` |
| `proxy_restores_at_owner` | その操作は、持ち主のスコープでアニメーションに戻る | `PROXY-STAMPED-PAIR`、`BOUNDARY-RESTORE-OWNER` | `AnimationProxiesTests.testProxyAnimationOverrideIsUsedWhenBoundaryRestores` |
| `proxy_dies_at_other_scope` | 別の持ち主のスコープでは、その操作のアニメーションは走らない | `PIPELINE-INNER-STRIPS-OUTER` | `AnimationProxiesTests.testInnerProxyDoesNotAnimateOuterScopeRegion` |
| `classify_same_snapshot_is_unchanged` | 同じトリガー配列をもう一度見ても、変化ではない | `TRIGGER-BASELINE` | `DecisionSpecTests` のトリガー、`AnimationTriggersTests.testEmptyTriggerScopeBehavesAsNamedBoundary` |
| `resolve_baseline_has_no_pending` | 最初の基準を自分自身と比べても、採用は始まらない | `TRIGGER-BASELINE` | 同上 |
| `classify_length_mismatch_resets` | 個数が変わったら、値の変化としては扱わない | `TRIGGER-STRUCTURE-RESET` | `AnimationTriggersTests` の要素数変更、`DecisionSpecTests` |
| `resolve_structure_reset_clears_pending` | 個数が変わったときは採用結果を捨て、基準だけを新しい並びに替える | `TRIGGER-STRUCTURE-RESET` | 同上 |
| `earliest_change_wins` | 先頭の値が違えば、後ろがいくつ変わっても採用は先頭 | `TRIGGER-LOWEST-INDEX`、`TRIGGER-REJECTED-INDEPENDENT` | `AnimationTriggersTests.testMultiTriggerScopePrefersFirstTriggerOnSimultaneousChange`、`testThreeTriggerScopePrefersFirstChangedTrigger` |
| `later_change_does_not_move_winner` | 先頭が同じなら、採用位置は尾の採用位置を一つ後ろへずらしただけ。尾のさらに後ろの変化では位置が動かない | `TRIGGER-LOWEST-INDEX`、`TRIGGER-REJECTED-INDEPENDENT` | 同上 |
| `classify_zero_means_head_diff` | 採用位置が 0 なら、先頭の値か型が違っていて、曲線は現在の先頭のもの | `TRIGGER-LOWEST-INDEX` | 同上 |
| `classify_peels_matching_head` | 先頭が同じで採用があるなら、採用は尾のどこかであり、位置は尾より 1 大きい | `TRIGGER-LOWEST-INDEX` | 同上 |
| `classify_values_iff` | 「値の変化として採用した」は「長さが同じで、最初の違いがその位置」と同じこと。途中の言い換え | `TRIGGER-LOWEST-INDEX` | `DecisionSpecTests` |
| `type_tag_difference_is_a_change` | 値の番号が同じでも、型の番号が違えば変化。長さに上限はない | `TRIGGER-TYPE-IDENTITY` | `DecisionSpecTests` の型の同一性 |
| `choice_alone_does_not_change` | 型と値だけが一致する並びは、曲線が違っても変化ではない | `TRIGGER-ANIMATION-IS-CONFIG` | `DecisionSpecTests`、`AnimationTriggersTests` |
| `rewritten_choice_alone_does_not_change` | 曲線を別の番号へ書き換えても、値と型が同じなら変化は始まらない | `TRIGGER-ANIMATION-IS-CONFIG` | 同上 |
| `index_ignores_choice` | 値の変化があるとき、曲線を書き換えても採用位置は変わらず、曲線の番号だけが現在のものになる | `TRIGGER-ANIMATION-IS-CONFIG` | 同上 |
| `firstChange_rewrite` | 上の書き換えが、最初の違いの位置を動かさないことの計算 | `TRIGGER-ANIMATION-IS-CONFIG` | 同上 |
| `resolve_keeps_pending_when_unchanged` | 値が同じ再評価では、保留中の採用を捨てない | `TRIGGER-RETAIN-PENDING` | `DecisionSpecTests` |
| `resolve_twice_is_stable` | 同じスナップショットを二度解決しても、結果は一度目のまま | `TRIGGER-RETAIN-PENDING` | 同上 |
| `firstChange_self` | 配列と自分自身の最初の違いは無い | `TRIGGER-BASELINE` | 途中計算 |
| `valuesMatch_lengths` | 値と型が一致すると判定した二つの配列は、長さも同じ | `TRIGGER-BASELINE` | 途中計算 |
| `firstChange_none_of_valuesMatch` | 値と型が一致するなら、最初の違いは無い | `TRIGGER-ANIMATION-IS-CONFIG` | 途中計算 |
| `valuesMatch_rewrite` | 曲線だけ書き換えても、値と型の一致は変わらない | `TRIGGER-ANIMATION-IS-CONFIG` | 途中計算 |
| `sameValue_rewrite` | 一つの要素について、曲線を変えても値と型の比較は同じ | `TRIGGER-ANIMATION-IS-CONFIG` | 途中計算 |
| `rewriteChoice_length` | 曲線の書き換えは個数を変えない | `TRIGGER-STRUCTURE-RESET` | 途中計算。個数が変わるのは並びに要素を足したときだけ |

`TRIGGER-REJECTED-INDEPENDENT` は、「採用しなかった変化をメモしても、採用位置は変わらない」です。
この模型はメモを持たず、最初の違いだけを返します。`earliest_change_wins` と `later_change_does_not_move_winner` が、後ろの変化では位置が動かないことを、配列長の上限なしで言っています。
