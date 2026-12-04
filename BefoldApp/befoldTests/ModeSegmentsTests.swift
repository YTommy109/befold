@testable import befold
import Testing

/// ツールバーのモード切替セグメントの、AppKit を介さない規則(TASK-934)。
@MainActor
@Suite
struct ModeSegmentsTests {
    @Test("側のセグメントのシンボル")
    func sideSymbols() {
        #expect(ModeSegments.symbol(for: .rendered) == "doc.richtext")
        #expect(ModeSegments.symbol(for: .source) == "chevron.left.forwardslash.chevron.right")
    }

    /// 選択位置は側だけで決まる。`firstIndex(of:)` で引くと差分モードが見つからず、
    /// ソース差分の表示中に無言でレンダリング側が選ばれる。
    @Test("差分表示中もセグメントは差分を出している側を指す")
    func segmentIndexFollowsSide() {
        #expect(ModeSegments.all[ModeSegments.index(for: .diff)] == .source)
        #expect(ModeSegments.all[ModeSegments.index(for: .renderedDiff)] == .rendered)
        #expect(ModeSegments.all[ModeSegments.index(for: .source)] == .source)
        #expect(ModeSegments.all[ModeSegments.index(for: .rendered)] == .rendered)
    }
}
