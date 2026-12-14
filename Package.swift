// swift-tools-version: 6.2

import PackageDescription

// Linux では SwiftUI をビルドできない。仕様検査だけ行うときは
// SCOPED_ANIMATION_DECISION_ONLY=1 を付け、判断の核とその網羅テストだけをビルドする。
let decisionOnly = Context.environment["SCOPED_ANIMATION_DECISION_ONLY"] == "1"

let decisionTarget: Target = .target(name: "ScopedAnimationDecision")
let decisionTests: Target = .testTarget(
    name: "ScopedAnimationDecisionTests",
    dependencies: ["ScopedAnimationDecision"]
)
let animationTarget: Target = .target(
    name: "ScopedAnimation",
    dependencies: ["ScopedAnimationDecision"]
)
let animationTests: Target = .testTarget(
    name: "ScopedAnimationTests",
    dependencies: ["ScopedAnimation"]
)

let package = Package(
    name: "ScopedAnimation",
    platforms: decisionOnly
        ? nil
        : [
            .iOS(.v17),
            .macOS(.v14),
            .tvOS(.v17),
            .watchOS(.v10),
            .visionOS(.v1),
        ],
    products: decisionOnly
        ? [
            .library(name: "ScopedAnimationDecision", targets: ["ScopedAnimationDecision"])
        ]
        : [
            .library(name: "ScopedAnimation", targets: ["ScopedAnimation"])
        ],
    targets: decisionOnly
        ? [decisionTarget, decisionTests]
        : [decisionTarget, animationTarget, decisionTests, animationTests],
    swiftLanguageModes: [.v6]
)
