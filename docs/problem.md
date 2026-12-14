# 問題

[English](#problem)

SwiftUI で一つの部品にアニメーションを足すと、その動きが隣の部品まで届くことがあります。
コードを読んでも、どこまでが意図した動きで、どこからがもらい事故なのかが分かりません。
ScopedAnimation は、**アニメーションの影響が及ぶ境界**をビューの構造で宣言するためのライブラリです。

## 起きること

親に付けたアニメーションは、その子がレイアウトで押し出される変化にも乗ります。
次の画面では、詳細を開くばねが、進捗バーの位置まで動かします。進捗バーはその動きを頼んでいません。

```swift
struct Dashboard: View {
    @State private var showDetail = false
    @State private var progress = 0.2

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Button(showDetail ? "閉じる" : "詳細") {
                showDetail.toggle()
            }
            if showDetail {
                Text("詳細")
            }
            ProgressView(value: progress)
        }
        .animation(.spring, value: showDetail)
    }
}
```

`showDetail` が変わるとき、`VStack` 全体のトランザクションにばねが載ります。
詳細の出し入れで進捗バーがずれると、そのずれもばねで動きます。

境界を宣言すると、詳細の領域だけが自分のアニメーションを持ち、進捗バーは外からのアニメーションを受け取りません。

```swift
VStack(alignment: .leading, spacing: 16) {
    AnimationScope(.spring, value: showDetail, name: "Detail") {
        Button(showDetail ? "閉じる" : "詳細") {
            showDetail.toggle()
        }
        if showDetail {
            Text("詳細")
        }
    }
    ProgressView(value: progress)
        .animationBarrier()
}
```

バリアは進捗の値そのものを止めません。止めるのは、外から来たアニメーションです。

## 約束すること

1. スコープとバリアの境界は、外から来たアニメーションを取り除く。
2. スコープは、自分の値の変化か、自分の明示的な操作のときだけアニメーションを与え、持ち主の印を付ける。
3. 入れ子の境界は、印の持ち主が自分と一致するときだけ、そのアニメーションを戻す。一致しなければ、外側のアニメーションは内側では走らない。
4. DEBUG では境界を表示し、観測点を通る印のないアニメーションを報告する。

公開 API の細目は [設計](../HANDOFF.md)、規則の日常語は [仕様の説明](specs.ja.md)、証明との対応は [証明の説明](../proofs/README.md) です。

## 約束しないこと

- SwiftUI がトランザクションをいつも同じ道筋で届けること。これは観測された前提であり、Apple の保証ではありません。必要な挙動と、それを見るテストは [SwiftUI の前提](swiftui-assumptions.md) にあります。Lean も TLC も、この届ける部分は証明しません。
- 状態の変化を領域の中だけに閉じること。状態を読むビューは、スコープの外でも更新されます。
- プロキシの操作が、境界のない領域へ届かないこと。届きます。受け取りたくない領域には、スコープかバリアを置きます。
- 独自の曲線、物理演算、エフェクト集。動きの種類は SwiftUI の `Animation` です。
- フレームレートやレイアウトコストの制御。
- ソース全体を解析して、漏れを自動で直すこと。診断は、置いた観測点を通ったものだけを見ます。
- 境界より下の修飾子が、自分でアニメーションを作り始めることの禁止。境界の効力は、宣言した位置までです。
- 補間、行の再利用、中間フレームが正しいこと。テストが確かめるのは、渡されたアニメーションと印です。

## 模型と実装の間

Lean は、境界・印・トリガー採用を表した模型について、木の深さや配列の長さに上限を置かず証明します。
TLC は、同じ種類の規則を有限個の値で総当たりします。
Swift の網羅テストは、判断関数の戻り値がその規則と一致するかを見ます。
Mac と iOS のホストテストは、SwiftUI が実際にトランザクションを届けるかを見ます。

Lean が証明するのは模型です。Swift のソースを一行ずつ証明しているわけではありません。
模型と Swift をつなぐのはテストです。SwiftUI の伝播そのものは、観測とホストテストの範囲に残します。

---

# Problem

[日本語](#問題)

Adding an animation to one SwiftUI component can move a neighboring component as well.
Reading the source does not show where the intended motion ends.
ScopedAnimation is a library for declaring **the boundary of an animation's influence** in the view tree.

## What happens

An animation placed on a parent also applies to layout shifts it causes in its children.
In the screen below, the spring that opens the detail also moves the progress bar.
The progress bar did not ask for that motion.

```swift
struct Dashboard: View {
    @State private var showDetail = false
    @State private var progress = 0.2

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Button(showDetail ? "Close" : "Detail") {
                showDetail.toggle()
            }
            if showDetail {
                Text("Detail")
            }
            ProgressView(value: progress)
        }
        .animation(.spring, value: showDetail)
    }
}
```

When `showDetail` changes, the spring is on the transaction for the whole `VStack`.
If the progress bar is pushed by the detail appearing, that shift springs too.

Declaring the boundary gives the detail region its own animation, and the progress bar does not accept an animation that came from outside.

```swift
VStack(alignment: .leading, spacing: 16) {
    AnimationScope(.spring, value: showDetail, name: "Detail") {
        Button(showDetail ? "Close" : "Detail") {
            showDetail.toggle()
        }
        if showDetail {
            Text("Detail")
        }
    }
    ProgressView(value: progress)
        .animationBarrier()
}
```

The barrier does not freeze the progress value. It removes an animation that arrived from outside.

## What the library promises

1. A scope or barrier boundary removes an animation that came from outside.
2. A scope supplies an animation, and stamps its owner, only for its own value change or its own explicit action.
3. A nested boundary restores that animation only when the stamp's owner is itself. Otherwise the outer animation does not run inside.
4. DEBUG draws the boundary and reports an unstamped animation that passes an observation point.

The API contract is [HANDOFF.md](../HANDOFF.md). The rules in everyday language are [docs/specs.ja.md](specs.ja.md) (Japanese). How the proofs line up is [proofs/README.md](../proofs/README.md) (Japanese).

## What it explicitly does not promise

- That SwiftUI always delivers a transaction along the same path. That delivery is an observed assumption, not a guarantee from Apple. The required behavior and the tests that watch it are in [docs/swiftui-assumptions.md](swiftui-assumptions.md). Neither the Lean proofs nor TLC prove this delivery.
- That a state change stays inside the region. Views that read the state still update outside the scope.
- That a proxy action fails to reach a region with no boundary. It does reach it. Place a scope or a barrier on a region that should not accept it.
- Custom curves, physics, or an effect catalog. Motion uses SwiftUI's `Animation`.
- Frame rate or layout cost.
- A whole-program analysis that repairs leaks. Diagnostics see only what passes an observation point you place.
- Stopping a modifier below the boundary from starting an animation of its own. A boundary applies where it is declared.
- That interpolation, row reuse, or in-between frames are correct. Tests check the animation and the stamp that were passed in.

## Between the model and the implementation

Lean proves a model of boundaries, stamps, and trigger selection for every finite tree depth and every list length.
TLC exhaustively checks the same kind of rule on a finite set of values.
Swift tests check that the decision functions return those rules.
Host tests on Mac and iOS check that SwiftUI actually delivers the transaction.

Lean proves the model. It does not prove the Swift source line by line.
Tests are what tie the model to the Swift code. SwiftUI's own propagation stays in the observed assumptions and the host tests.
