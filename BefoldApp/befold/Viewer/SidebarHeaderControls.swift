import BefoldKit
import SwiftUI

/// サイドバーヘッダーの操作行のボタン群。
///
/// 何をどこに出すかは `SidebarHeaderControlsModel` が決める。ここは受け取った記述を
/// 描いて、押されたら**どのボタンが押されたか(Kind)を発行するだけ**にしてある。
/// 押した先で何をするかの対応表は `SidebarHeaderView.selectControl(_:)` が 1 箇所で持つ。
///
/// **ボタンごとにクロージャを持たない(TASK-590)。** トグルごとの optional クロージャを
/// 並べると、対応の入れ替えや `{}` での埋め忘れがコンパイルを通り、ユニットテストの
/// 通らない場所(SwiftUI ビューの中)に配線が残る。Kind を 1 本で発行すれば、この型に
/// 残る判断は無くなり、対応表はテストで固定できる場所へ移る。
struct SidebarHeaderControls: View {
    /// 左群と右群のどちらを描くか。
    enum Placement {
        case leading
        case trailing
    }

    let controls: SidebarHeaderControlsModel
    let placement: Placement
    /// ボタンが押された。`.overflow` は `Menu` が自前で開くので、ここからは発行されない。
    let onSelectControl: (SidebarHeaderControl.Kind) -> Void
    /// ⋯ の項目が選ばれた。項目は自分が起こす切り替えを持っているので、**ここでも
    /// 対応表を挟まない**(TASK-592)。
    let onSelectOverflowItem: (SidebarDisplayChange) -> Void
    /// 「変更のあるファイルのみ」の ▾ で比較基準が選ばれた。
    let onSelectComparisonTarget: (GitComparisonTarget) -> Void

    var body: some View {
        ForEach(items, id: \.kind) { control in
            switch control.kind {
            case .overflow:
                overflowMenu(control)
            case .changedFilesOnly:
                changedFilesOnlyMenu(control)
            default:
                button(control)
            }
        }
    }

    private var items: [SidebarHeaderControl] {
        placement == .leading ? controls.leading : controls.trailing
    }

    /// - Parameter helpDetail: ツールチップの 2 行目(あれば)。
    private func button(_ control: SidebarHeaderControl, helpDetail: String? = nil) -> some View {
        let title = String(localized: String.LocalizationValue(control.helpKey), bundle: .l10n)
        return Button {
            onSelectControl(control.kind)
        } label: {
            icon(control)
        }
        .buttonStyle(.borderless)
        .help((control.kind.command?.tooltip(title) ?? title) + (helpDetail.map { "\n" + $0 } ?? ""))
    }

    private func overflowMenu(_ control: SidebarHeaderControl) -> some View {
        Menu {
            // チェックは Toggle で描く(TASK-932)。Button のラベルに `Label(_, systemImage:
            // "checkmark")` を置く形では、実機でチェックが 1 つも出なかった(#793)。
            // 並び順の 2 択も Toggle でよい——チェック済みの側を選び直しても
            // `setSortOrder` が同じ値を書くだけで、チェックは外れない。
            ForEach(controls.overflowItems, id: \.change) { item in
                Toggle(title(for: item), isOn: Self.overflowToggle(for: item, onSelect: onSelectOverflowItem))
            }
        } label: {
            icon(control)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(String(localized: String.LocalizationValue(control.helpKey), bundle: .l10n))
    }

    /// クリックで絞り込みの ON/OFF、▾ で比較基準を選ぶ。
    ///
    /// `Menu(primaryAction:)` は使わない: borderlessButton 風の描画ではアイコンの色(絞り込み
    /// 中のアクセント)が反映されず、項目のチェックも出なかった(TASK-678 の実機確認)。
    /// 本体は他と同じ `button()`、▾ は独立した `Menu` で、色とチェックは標準の経路に乗せる。
    private func changedFilesOnlyMenu(_ control: SidebarHeaderControl) -> some View {
        let basis = ComparisonTargetPresentation.title(for: controls.comparisonTarget)
        let degradedNote = controls.degradedComparisonBranch.map {
            String(format: String(localized: "toolbar.mode.diff.degraded", bundle: .l10n), $0)
        }
        let basisHelp = ([basis] + [degradedNote].compactMap(\.self)).joined(separator: "\n")
        return HStack(spacing: 0) {
            button(control, helpDetail: basisHelp)
            Menu {
                Picker(selection: Binding(
                    get: { controls.comparisonTarget },
                    set: onSelectComparisonTarget
                )) {
                    ForEach(controls.comparisonItems, id: \.self) { target in
                        Text(ComparisonTargetPresentation.title(for: target)).tag(target)
                    }
                } label: {
                    EmptyView()
                }
                .pickerStyle(.inline)
            } label: {
                Image(systemName: "chevron.down")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(basisHelp)
            .accessibilityLabel(String(localized: "menu.view.comparisonTarget", bundle: .l10n))
            .accessibilityValue(([basis] + [degradedNote].compactMap(\.self)).joined(separator: ". "))
        }
    }

    private func icon(_ control: SidebarHeaderControl) -> some View {
        Image(systemName: control.systemImage)
            .foregroundStyle(control.isAccented ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
    }

    /// ⋯ の項目の Toggle に渡す値。読むとチェックの有無(`isChecked`)、書くと項目の
    /// 切り替えを発行する。**書かれた値は使わない**——チェックはモデルが設定から導き直す
    /// (TASK-592)。テストから呼べるよう internal。
    static func overflowToggle(
        for item: SidebarOverflowItem, onSelect: @escaping (SidebarDisplayChange) -> Void
    ) -> Binding<Bool> {
        Binding(get: { item.isChecked }, set: { _ in onSelect(item.change) })
    }

    private func title(for item: SidebarOverflowItem) -> String {
        String(localized: String.LocalizationValue(item.titleKey), bundle: .l10n)
    }
}
