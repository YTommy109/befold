---
id: TASK-970
title: ボタンをクリックしたときに、対応するショートカットを画面下部に短く表示する
status: In Progress
assignee: []
created_date: '2026-12-27T09:21:55Z'
updated_date: '2026-12-28T10:48:22Z'
field_updated_at:
  content: '2026-12-28T10:48:22.638Z'
  status: '2026-12-28T10:48:22.638Z'
labels: []
dependencies:
  - TASK-969
priority: low
type: feature
ordinal: 917000
workflow_history:
  - at: '2026-12-27T09:21:58Z'
    status: To Do
  - at: '2026-12-28T10:48:22Z'
    from: To Do
    status: In Progress
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
ツールチップ（TASK-969）は、カーソルを止めて待った人にしか見えない。機能を覚えてすぐクリックする人はキーに気づかないので、クリックした直後に、同じ操作のショートカットを画面下部の中央へ短く出す。

## 形

- ツールバー、サイドバーのヘッダー、PDF の検索バーのボタンをマウスでクリックしたときに、機能名とキーを数秒出して消す。キーやメニューから操作したときは出さない
- 続けてクリックしたら積み重ねず、最後の 1 つに差し替える
- 表示中も下の本文をクリック・スクロールできる
- キーの無いボタンでは何も出さない
- 設定画面（SettingsView、⌘,）にオン・オフの項目を足す。既定はオン

## 懸念と、着手時に決めること

- 本文の下端に一時的に重なる。差分やモードを続けて切り替えるときに読む妨げにならないか、出す時間と大きさを実機で決める。妨げになるなら既定をオフにするか、同じボタンでは数回までに限る
- スライドの窓では、人に見せている画面に出ることになる。出すかどうかを決める
- 視差効果を減らす設定がオンのときは、動きを付けずに出し入れする
- 既存の PDF のページ表示や検索バーと重ならない位置にする
- 新しい表示設定を足す変更なので、着手前に /review-design を回す
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 キーのあるボタンをマウスでクリックすると、機能名とキーが画面下部の中央に短く出て自動で消える
- [ ] #2 キーやメニューからの操作と、キーの無いボタンでは出ないことをテストで固定している
- [ ] #3 続けてクリックしたときは最後の 1 つだけが出る
- [ ] #4 設定画面でオン・オフを切り替えられ、開いている窓にもすぐ効く
- [ ] #5 表示中も下の本文をクリック・スクロールできる
- [ ] #6 キーの表記は TASK-969 と同じ仕組みから引いている
- [ ] #7 スライドの窓での扱いと既定値を実機で確かめて決め、理由を記録している
- [ ] #8 VoiceOver と視差効果を減らす設定での動きを確認している
- [ ] #9 docs/dev/viewer-ui.md に載っている
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
設計のみ(2026-12-28)。実装はレビューの確認後。実測の環境は macOS 27.3.1 / Swift 6.4.4。

## 結論

- ボタンの入口だけが呼ぶ 1 つのメソッド `ShortcutHintModel.buttonClicked(_:title:)` を置く。キーとメニューの経路はここを通らないので、イベントの種類は見ない
- 表示は窓ごとの `ShortcutHintModel` と、`ViewerContentView` の最前面に重ねる `ShortcutHintOverlay` が持つ
- スライドの窓では出さない。既定はオン。VoiceOver には見せず、読み上げもしない

## 1. クリックの見分け方

2 つに分けて決める。

(a) ボタンか、キー・メニューか: 入口で決まる。メニューとキーは `ViewerWindowController` / `AppDelegate` の @objc アクションへ直接届き、ボタンは次の入口を通る(コード参照)。

| ボタン | 呼ぶ場所 | 備考 |
| --- | --- | --- |
| 行番号・差分・左右分割・ブックマーク | `ViewerToolbarController+Actions` の `*ItemClicked` | 同じ selector を » メニューの項目も使う。`sender is NSMenuItem` なら呼ばない |
| レンダリング / ソース | `modeSegmentChanged` | セグメントだけが呼ぶ |
| 戻る / 進む | `HistoryButtonView.mouseDown` の `clickedInside` の枝 | `onNavigate` は長押しメニューと共用なので使わず、クリック専用の `onClick` を足す。長押し・右クリックのメニューで選んだときは、1 段の移動と限らずキーと対応しないので出さない |
| ツリー表示・変更のあるファイルのみ | `SidebarHeaderView.selectControl` の先頭 | 呼ぶのは `SidebarHeaderControls.button` だけ(rg で確認)。引数を Kind から `SidebarHeaderControl` に替え、機能名は記述から引く。`applyDisplayChange` はメニューと共用なので置かない |
| PDF 検索の前へ / 次へ | `PDFFindOverlay.navButton` のクロージャ | `model.moveToNext()` は Enter と ⌘G も通るので置かない |

標準の `.toggleSidebar` は TASK-969 のツールチップの対象外で、アクションも AppKit が持つので対象外。web 面の検索バーも対象外(タスクの対象は PDF の検索バー)。

(b) マウスか、VoiceOver・スペースキーでボタン自体を押したか: **区別しない(どちらでも出す)**。
- 出しても読み上げの邪魔にならない(5)。キーでボタンまで移動して押す人は、ショートカットを知ると得をする人でもある
- 区別するには `NSApp.currentEvent` が要るが、古い値が残る。実測: 検証用の小さなアプリで、クリックの 0.85〜1.7 秒後に `performClick` や AX の押下で動かしたアクションでも `currentEvent` は `leftMouseUp` のままだった。種類だけでは見分けられず、経過時間のしきい値という推測が要る
- 「マウスだけ」を厳密に守る場合の代案: `buttonClicked` の中で `leftMouseUp` かつ発生から 0.5 秒以内を条件に足す(実測では本物のクリックは 5 ミリ秒以内)。変更は 1 か所で済む
- 未確認: スペースキーでの押下は検証用アプリでアクションが動かず、測れていない

## 2. 表示の部品

- 流用の調査: 短く出て自動で消える部品は無い。`PDFPageIndicatorModel` は PDF の間ずっと出る表示で、消すタイマーを持たない。`HTMLScriptsDisabledNotice` は面の下に常設。viewer の削除バナーとエラーパネルは web 面の中だけ(`viewer-ui.md`「通知表示」)。見た目(`.regularMaterial`、角丸 8、`.separator` の枠)だけを既存のオーバーレイに揃える
- `App/ShortcutHintModel.swift`(@MainActor @Observable、窓に 1 つ): `text: String?`、`buttonClicked(_ command: ButtonCommand?, title:)`、消去の Task。文字列は `ButtonCommand.tooltip(_:in:)` をそのまま使い、ツールチップと同じ「行番号を表示 (⌘L)」にする。コマンドが nil、キーが引けない、設定がオフ、スライドのどれかなら何もしない
- 連続クリック: 前の消去 Task を取り消し、`text` を置き換えて計り直す。積み重ねる入れ物を持たない。Task は取り消し後に `text` を消さない
- 出す時間は仮に 2 秒。init で渡し、実機で決める
- 機能名は**押す前**の状態のもの(押す前のツールチップと同じ)。host へ委譲する前に呼ぶ。ツールバーの機能名は `applyState` の中で組み立てているので、`ViewerCommandTitles` へ移して両方から使う
- `Viewer/ShortcutHintOverlay.swift`: `ViewerContentView` の ZStack の最後に下端中央で重ねる。`DocumentSurfaceStack` はフォルダー一覧と空タブの間 opacity 0 になるので置かない。`text` はこの View の中だけで読む(`ViewerContentView` の body で読むと、表示のたびに描画面まで評価し直す)
- 位置: 下から 44pt。左下の PDF ページ表示(余白 12 + 高さ約 22)、HTML の案内(1 行)、web 面の「続きを読み込む」バナー(`.mmd-truncated-banner`、下端固定で中央にボタン)のどれよりも上になる見込み。PDF 検索バーと回転は右上なので重ならない。窓の最小幅は 400pt なので 1 行で省略表示にする。高さはコードからの概算で、実機で確かめる
- 下の本文: `.allowsHitTesting(false)`。実測: 検証用アプリで、表示の真下の hitTest は `WKWebView` を返した。同じ使い方の前例は `DocumentSurfaceStack` で WebView の上に重なる PDF 面。PDF 面とフォルダー一覧は未確認(実機)
- 動き: 不透明度だけの短い出し入れ。`accessibilityReduceMotion` がオンならアニメーション無し

## 3. 設定

- `SettingKeys.showsClickShortcutHint = AppSetting<Bool>.bool("ShowsClickShortcutHint", default: true)`。新しいキーだけなので移行は無い(`.claude/rules/userdefaults.md`)
- `ShortcutHintPreference`: 値を溜めず、`isEnabled` の get / set で毎回 storage を読み書きする。モデルはクリックのたびに読むので、開いている窓へ配る処理(`GlobalDisplayBroadcaster`)も SettingsView の onChange も要らない
- 配線: `AppStores` → `ViewerWindowDependencies`(既定値なし)→ `ViewerWindowController.init` → モデル。`SettingsView` にも必須引数で渡す
- View への受け渡し: `ViewerToolbarHost` と `FileListViewDelegate` に `var shortcutHint: ShortcutHintModel { get }` を足し、コントローラの 1 つのプロパティで両方を満たす。`ViewerContentView` → `DocumentSurfaceStack` → `PDFFindOverlay` は必須引数
- 文言(SettingsView の末尾に Section を足す)

| キー | ja | en |
| --- | --- | --- |
| `settings.shortcutHint.section` | キーボードショートカット | Keyboard Shortcuts |
| `settings.shortcutHint.toggle` | ボタンをクリックしたときにショートカットを表示 | Show shortcut when clicking a button |

## 4. スライドの窓

出さない。`ViewerWindowKind.showsShortcutHint`(`self == .viewer`)をモデルの init に渡す。ツールバーもサイドバーも無く(`hasToolbar` / `allowsSidebar` が false)、出るとしても PDF の検索バーの前へ / 次へだけなので、失うものが小さい。反対の根拠は見つからなかった。通常の窓を画面共有する人は設定でオフにできる。

## 5. VoiceOver

`.accessibilityHidden(true)` とし、アナウンスも送らない。押した結果の読み上げに割り込ませないため。キーはツールチップ(help)で既に渡している。

## 6. テストと実機

テスト(変更前に落ちることを確かめる):
- AC #2: ツールバーの全ボタンについて、sender がコントロールなら `text` が押す前のツールチップと一致し、sender が » の項目なら nil。対象は `ViewerToolbarController.layout` から列挙し、ボタンを足して呼び忘れると落ちる
- AC #2: コントローラのメニューアクション(`toggleLineNumbers` など `ButtonCommand` の全件)を直接呼んでも nil
- AC #2: 履歴ボタンのメニュー項目を選んでも `onClick` は呼ばれない
- AC #2: サイドバーは `selectControl` に全 Kind を渡し、`command` のあるものだけ出る。nil のコマンド、キーを外したメニューでも出ない
- AC #3: 2 回呼ぶと後の 1 つだけが残り、1 回目の消去 Task は取り消し済み。表示時間 0 を渡して Task を待つと消える
- AC #4: 同じ storage の設定を切り替えると、作成済みのモデルの次のクリックから効く。2 窓でも同じ。既定はオン。`SharedDependencyDefaultsTests` の一覧に足す
- AC #6: 文字列が `ButtonCommand.tooltip` と一致し、メニューのキーを変えると変わる
- 決定 4: `.slide` では出ない(`ViewerWindowKindTests` とモデルの両方)
- 決定 1(PDF): `PDFFindOverlay` を NSHostingView に載せ、ボタンを `performClick` して出ることを見る。検証用アプリでは SwiftUI のボタンが NSButton として見つかり、動いた。テスト環境で安定しなければ実機の項目へ移す
- `SettingsViewSnapshotTests` は項目の追加に合わせて直す

実機(動作確認係):
1. 5 種類の入口をマウスで押して出る。フルスクリーンのツールバーでも出る
2. 表示中に真下をクリック・スクロール・文字選択できる(web、PDF、フォルダー一覧)
3. 連続クリック(差分、モード、検索の次へ)で読む邪魔にならないか。時間と大きさを決める
4. 重なり: PDF のページ表示(幅 400pt の窓)、「続きを読み込む」バナー、HTML の案内
5. キー、メニュー、» メニュー、履歴の長押しメニューでは出ない
6. 設定の切り替えが開いている 2 窓にすぐ効く
7. スライドの窓の PDF 検索バーで出ない
8. 視差効果を減らす設定で動きが無い。VoiceOver で読まれず、押した結果の読み上げが途切れない。スペースキーでの押下
9. ライトとダークでの見え方

## 7. より単純な形の検討

- 採用: イベントの判定を無くす(1b)、設定値を溜めず一括反映を無くす(3)、文字列をツールチップと共用する(2)
- 不採用: 窓の `sendEvent` やイベントモニターで一括して拾う。押された場所からコマンドへの対応表が新たに要り、セグメントと履歴ボタンは自前の追跡ループで mouseUp を受け取る
- 不採用: `currentEvent.window` から窓を引いて受け渡しを省く。フルスクリーンのツールバーは別の窓に載る可能性があり(未確認)、隠れた経路になる
- 不採用: ツールバーの `toolTip` を読み取って表示する。キーが無い場合を文字列からは見分けられない

## /review-design の項目

1. 判定の源: 入口という事実で決める。文字列やイベントの形で決めない
2. 不変条件: 文書の状態と描画面に触れない
3. 消費経路: 上の表の 5 入口。ツールバーとサイドバーは列挙テストで漏れを落とす
4. 新しい状態の表示: 「出ない」は従来の見た目と同じで、追加の文言は不要
5. 順序: 機能名は委譲の前に取る。押す前のツールチップとの一致テストで固定
6. 高頻度経路: クリック時だけ動く。常駐の監視は無い
7. 測るもの: モデルの `text` を測る。見た目は実機
8. 世代: 消去 Task の取り消しで担保
9. 粒度: 設定はアプリ全体(既定値なしの必須引数)、モデルは窓ごと
10. 行数(`scripts/check-type-group-size.sh` の実測): `ViewerToolbarController` 336 / 350。呼び出しで約 10 行増え、機能名の移動で減らして 350 以内に収める。`ViewerWindowController` 903(上限も 903)。プロパティと init で約 4 行増えるので、実装時に `scripts/type-group-exceptions.txt` を理由つきで実測値へ更新する。新しい責務は新しい型に置く

文書は `docs/dev/viewer-ui.md`(「ボタンのツールチップ」の後)と `docs/dev/native-app-design.md` の部品表を更新する。
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
キーは ButtonCommand.shortcut(in:) から引ける（TASK-969）。表示の処理は ViewerToolbarController に足さず別の型に置く。型グループが 336 行で、上限 350 行に近い。
<!-- SECTION:NOTES:END -->
