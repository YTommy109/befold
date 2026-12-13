@testable import befold
import BefoldKit
import BefoldTestSupport
import Foundation
import Testing

/// 窓の出発点は束の保存値から窓ごとに作る(TASK-945.2)。束に出発点そのものを置くと、
/// 2 枚目以降の窓が束を作った時点の値から始まり、ここで落ちる。
@Suite
@MainActor
struct WindowDefaultIntegrationTests {
    @Test("窓で変えた行番号と見出しジャンプのレベルは、後から開いた窓の出発点になる")
    func laterWindowStartsFromValuesRecordedByEarlierWindow() throws {
        let file = URL(fileURLWithPath: "/mock/first.mmd")
        let second = URL(fileURLWithPath: "/mock/second.mmd")
        let fixture = MockedViewerWindowManager(files: [file, second])
        defer { fixture.closeAll() }
        let first = try #require(fixture.manager.openViewer(for: file))
        let initialLineNumbers = first.store.showLineNumbers

        first.store.showLineNumbers = !initialLineNumbers
        first.headingJump.recording.record(HeadingJumpLevels(levels: [2]))
        let later = try #require(fixture.manager.openViewer(for: second, disposition: .newWindow))

        #expect(later.store.showLineNumbers == !initialLineNumbers)
        #expect(later.headingJump.initialValue == HeadingJumpLevels(levels: [2]))
        #expect(first.headingJump.initialValue == .default)
    }
}
