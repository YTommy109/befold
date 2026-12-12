@testable import BefoldRenderKit
import Foundation
import Testing

/// 評価の唯一の口（TASK-946.2）の振る舞い。
@MainActor
struct ViewerScriptPortTests {
    private typealias Stubs = ViewerRendererMessageStubs

    private struct ScriptError: Error {}

    @Test("viewer.html の準備前に送った評価は、準備完了まで保留されてから順に届く")
    func sendWaitsForReadiness() {
        let renderer = ViewerRenderer()
        let surface = Stubs.Surface()
        renderer.surface = surface

        renderer.scripts.send("a()", label: "a")
        renderer.scripts.send("b()", label: "b")
        #expect(surface.evaluatedScripts.isEmpty)

        renderer.readiness.markReady()
        #expect(surface.evaluatedScripts == ["a()", "b()"])
    }

    @Test("結果は onResult へ渡り、失敗のときは呼ばれない")
    func resultReachesCallerOnlyOnSuccess() {
        let renderer = ViewerRenderer()
        let surface = Stubs.Surface()
        renderer.surface = surface
        renderer.readiness.markReady()

        var received: [Double] = []
        surface.evaluateResult = .success(NSNumber(value: 0.5))
        renderer.scripts.send("pos()", label: "pos") { received.append(($0 as? NSNumber)?.doubleValue ?? -1) }
        surface.evaluateResult = .failure(ScriptError())
        renderer.scripts.send("pos()", label: "pos") { received.append(($0 as? NSNumber)?.doubleValue ?? -1) }

        #expect(received == [0.5])
    }
}
