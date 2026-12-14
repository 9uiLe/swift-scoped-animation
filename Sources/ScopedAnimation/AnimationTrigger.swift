import ScopedAnimationDecision
import SwiftUI

/// ``AnimationScope`` に渡す、値とアニメーションの組です。
///
/// ``animation(_:value:)`` で作成し、
/// ``AnimationScope/init(name:triggers:content:)`` に渡してください。
///
/// ```swift
/// AnimationScope(
///   name: "Board",
///   triggers: [
///     .animation(.easeOut(duration: 0.12), value: selectedPoints),
///     .animation(.spring(response: 0.35, dampingFraction: 0.7), value: hintPoints),
///   ]
/// ) {
///   BoardView()
/// }
/// ```
public struct AnimationTrigger {
    let animation: Animation
    let value: TriggerValue

    func hasSameValue(as other: Self) -> Bool {
        value == other.value
    }

    /// `value` が変わったときに使うアニメーションを宣言します。
    public static func animation(_ animation: Animation, value: some Equatable) -> AnimationTrigger
    {
        AnimationTrigger(animation: animation, value: TriggerValue(value))
    }
}
