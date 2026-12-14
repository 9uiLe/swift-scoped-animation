import SwiftUI
import Testing

@testable import ScopedAnimation

extension AnimationScopeBehaviorTests {
    @Suite("前提")
    @MainActor
    struct Assumptions {
        @Test
        func transactionHooksCanRestoreAStrippedAnimation() {
            let model = ProbeModel()
            let recorder = TransactionRecorder()
            let hosted = TestHost.host(RestoredTransactionProbe(model: model, recorder: recorder))
            defer { hosted.close() }
            TestHost.pumpRunLoop()

            recorder.clear()
            withAnimation(.linear(duration: 0.2)) {
                model.inner.toggle()
            }
            TestHost.pumpRunLoop()

            #expect(recorder.hasAnimation("s7-child"))
        }

        @Test
        func valueTransactionHooksAnimateOnlyTheirTrackedValue() {
            let model = ProbeModel()
            let recorder = TransactionRecorder()
            let hosted = TestHost.host(ValueTransactionProbe(model: model, recorder: recorder))
            defer { hosted.close() }
            TestHost.pumpRunLoop()

            recorder.clear()
            model.outer.toggle()
            TestHost.pumpRunLoop()

            #expect(!recorder.hasAnimation("s8-child"))

            recorder.clear()
            model.inner.toggle()
            TestHost.pumpRunLoop()

            #expect(recorder.hasAnimation("s8-child"))
        }
    }
}
