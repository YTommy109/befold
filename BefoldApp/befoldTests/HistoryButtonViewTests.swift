import AppKit
@testable import befold
import BefoldTestSupport
import Testing

/// 履歴ボタンの押し方ごとに、1 段の移動が何回届くか(TASK-971)。
///
/// 窓を通すと、二重に届いても履歴の端で止まって見分けられないことがあるので、ここで数える。
@Suite(testTimeLimit())
@MainActor
struct HistoryButtonViewTests {
    /// `entries` は空にする。履歴メニューを開く押し方でも、メニューが開いて止まることがない。
    private func clickCount(isEnabled: Bool, by press: HistoryButtonPress) throws -> Int {
        var clicks = 0
        let button = HistoryButtonView(
            systemImage: "chevron.left", accessibilityLabel: "back", primaryOffset: -1,
            onClick: { clicks += 1 }, onNavigate: { _ in }
        )
        button.updateState(isEnabled: isEnabled, entries: [])
        try ShortcutHintFixture().press(button, by: press)
        return clicks
    }

    @Test(
        "クリックとマウス以外の押し方は 1 回だけ届き、メニューを開く押し方と外で離す操作は届かない",
        arguments: HistoryButtonPress.allCases
    )
    func enabledButton(press: HistoryButtonPress) throws {
        #expect(try clickCount(isEnabled: true, by: press) == (HistoryButtonPress.primary.contains(press) ? 1 : 0))
    }

    @Test("無効なボタンは、どの押し方でも届かない", arguments: HistoryButtonPress.allCases)
    func disabledButton(press: HistoryButtonPress) throws {
        #expect(try clickCount(isEnabled: false, by: press) == 0)
    }
}
