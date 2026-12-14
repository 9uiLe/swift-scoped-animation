import Foundation

/// トリガーの比較に使う、具象型を保った値です。
///
/// `Int` と `Optional<Int>` のように相互にキャストできる型も別の値として扱います。
package struct TriggerValue: Equatable {
    private let type: ObjectIdentifier
    private let value: Any
    private let equals: (Any) -> Bool

    package init<Value: Equatable>(_ value: Value) {
        type = ObjectIdentifier(Value.self)
        self.value = value
        equals = { other in
            guard let otherValue = other as? Value else {
                return false
            }
            return value == otherValue
        }
    }

    package static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.type == rhs.type && lhs.equals(rhs.value)
    }
}
