---
id: TASK-970
title: ボタンをクリックしたときに、対応するショートカットを画面下部に短く表示する
status: Done
assignee: []
created_date: '2026-12-27T09:21:55Z'
updated_date: '2026-12-28T11:49:35Z'
field_updated_at:
  status: '2026-12-28T11:49:35.264Z'
  content: '2026-12-28T11:49:35.264Z'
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
  - at: '2026-12-28T11:21:49Z'
    checked: {ac: [2, 3, 6, 9]}
  - at: '2026-12-28T11:49:35Z'
    from: In Progress
    status: Done
    checked: {ac: [1, 4, 5, 7, 8]}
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
- [x] #1 キーのあるボタンを押すと、機能名とキーが画面下部の中央に短く出て自動で消える(VoiceOver やスペースキーでボタン自体を押したときも含む。戻る / 進むはマウスだけ)
- [x] #2 ショートカットキーとメニューの操作、キーの無いボタンでは出ないことをテストで固定している
- [x] #3 続けてクリックしたときは最後の 1 つだけが出る
- [x] #4 設定画面でオン・オフを切り替えられ、開いている窓にもすぐ効く
- [x] #5 表示中も下の本文をクリック・スクロールできる
- [x] #6 キーの表記は TASK-969 と同じ仕組みから引いている
- [x] #7 スライドの窓での扱いと既定値を実機で確かめて決め、理由を記録している
- [x] #8 VoiceOver と視差効果を減らす設定での動きを確認している
- [x] #9 docs/dev/viewer-ui.md に載っている
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
設計(2026-12-28)。設計レビューの指摘 5 点と、実装で変えた点を反映済み。実測の環境は macOS 27.3.1 / Swift 6.4.4。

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
| 戻る / 進む | `HistoryButtonView.mouseDown` の `clickedInside` の枝 | `onNavigate` は長押しメニューと共用なので使わず、クリック専用の `onClick` を足す。クリックの枝は `onClick` だけを呼び、その中で表示と `navigateHistory` の両方を行う。長押し・右クリックのメニューで選んだときは、1 段の移動と限らずキーと対応しないので出さない |
| ツリー表示・変更のあるファイルのみ | `SidebarHeaderView.selectControl` の先頭 | 呼ぶのは `SidebarHeaderControls.button` だけ(rg で確認)。引数を Kind から `SidebarHeaderControl` に替え、機能名は記述から引く。`applyDisplayChange` はメニューと共用なので置かない |
| PDF 検索の前へ / 次へ | `PDFFindOverlay.navButton` のクロージャ | `model.moveToNext()` は Enter と ⌘G も通るので置かない |

標準の `.toggleSidebar` は TASK-969 のツールチップの対象外で、アクションも AppKit が持つので対象外。web 面の検索バーも対象外(タスクの対象は PDF の検索バー)。

(b) マウスか、VoiceOver・スペースキーでボタン自体を押したか: **区別しない(どちらでも出す)**。
- 決定(2026-12-28、指揮者): 出す。戻る / 進むだけは対象外。`HistoryButtonView` は自前の `mouseDown` でだけ動き、VoiceOver などマウス以外の押下では元から動かない(既存の制約で、ここでは直さない)
- 出しても読み上げの邪魔にならない(5)。キーでボタンまで移動して押す人は、ショートカットを知ると得をする人でもある
- 区別するには `NSApp.currentEvent` が要るが、古い値が残る。実測: 検証用の小さなアプリで、クリックの 0.85〜1.7 秒後に `performClick` や AX の押下で動かしたアクションでも `currentEvent` は `leftMouseUp` のままだった。種類だけでは見分けられず、経過時間のしきい値という推測が要る
- 未確認: スペースキーでの押下は検証用アプリでアクションが動かず、測れていない

## 2. 表示の部品

- 流用の調査: 短く出て自動で消える部品は無い。`PDFPageIndicatorModel` は PDF の間ずっと出る表示で、消すタイマーを持たない。`HTMLScriptsDisabledNotice` は面の下に常設。viewer の削除バナーとエラーパネルは web 面の中だけ(`viewer-ui.md`「通知表示」)。見た目(`.regularMaterial`、角丸 8、`.separator` の枠)だけを既存のオーバーレイに揃える
- `App/ShortcutHintModel.swift`(@MainActor @Observable、窓に 1 つ): `text: String?`、`buttonClicked(_ command: ButtonCommand?, title:)`、消去の Task。文字列は `ButtonCommand.tooltip(_:in:)` をそのまま使い、ツールチップと同じ「行番号を表示 (⌘L)」にする。コマンドが nil、キーが引けない、設定がオフ、スライドのどれかなら何もしない
- 連続クリック: 前の消去 Task を取り消し、`text` を置き換えて計り直す。積み重ねる入れ物を持たない。Task は取り消し後に `text` を消さない
- 出す時間は 2 秒(実機確認のうえで決定)。テストで短くできるよう init で渡す
- 機能名は**押す前**の状態のもの(押す前のツールチップと同じ)。host へ委譲する前に呼ぶ。ツールバーの機能名は `ViewerToolbarHost.toolbarTitle(of:)` の 1 か所で決め、ツールチップ(`apply*State`)と表示の両方がそこから引く
- `Viewer/ShortcutHintOverlay.swift`: `ViewerContentView` の ZStack の最後に下端中央で重ねる。`DocumentSurfaceStack` はフォルダー一覧と空タブの間 opacity 0 になるので置かない。`text` はこの View の中だけで読む(`ViewerContentView` の body で読むと、表示のたびに描画面まで評価し直す)
- 位置: 下から 44pt。左下の PDF ページ表示(余白 12 + 高さ約 22)、HTML の案内(1 行)、web 面の「続きを読み込む」バナー(`.mmd-truncated-banner`、下端固定で中央にボタン)のどれよりも上になる見込み。PDF 検索バーと回転は右上なので重ならない。窓の最小幅は 400pt なので 1 行で省略表示にする。高さはコードからの概算。PDF のページ表示と重ならないことは実機で確認し、残りは未確認
- 下の本文: `.allowsHitTesting(false)`。実測: 検証用アプリで、表示の真下の hitTest は `WKWebView` を返した。同じ使い方の前例は `DocumentSurfaceStack` で WebView の上に重なる PDF 面。本文と PDF は実機で確認し、フォルダー一覧の上は未確認
- 動き: 不透明度だけの短い出し入れ。`accessibilityReduceMotion` がオンならアニメーション無し

## 3. 設定

- `SettingKeys.showsClickShortcutHint = AppSetting<Bool>.bool("ShowsClickShortcutHint", default: true)`。新しいキーだけなので移行は無い(`.claude/rules/userdefaults.md`)
- `ShortcutHintPreference`: 値を溜めず、`isEnabled` の get / set で毎回 storage を読み書きする。モデルはクリックのたびに読むので、開いている窓へ配る処理(`GlobalDisplayBroadcaster`)も SettingsView の onChange も要らない
- 配線: `AppStores` → `ViewerWindowDependencies`(既定値なし)→ `ViewerWindowController.init` → モデル。`SettingsView` にも必須引数で渡す
- View への受け渡し: `ViewerToolbarHost` と `FileListViewDelegate` に `var shortcutHint: ShortcutHintModel { get }` を足し、コントローラの 1 つのプロパティで両方を満たす。`ViewerContentView` → `DocumentSurfaceStack` → `PDFFindOverlay` は必須引数
- 文言(SettingsView のコードフォントのプレビューと数値表示の間に Section を足す)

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
- 共通: モデルの init で「メニューの取得元」を受け取り、テストは `MainMenuFixture` のメニューを渡す。`NSApp.mainMenu` は差し替えない(並行する他のテストと共有しているため)
- 共通: 「出ない」テストは、同じモデルで先にボタンから出ることを確かめ、消してから否定側を試す
- AC #2: `ButtonCommand` の全件(default の無い switch)について、メニューが起こす操作を有効な状態で呼び、操作が効いたことと、出ないことを見る。`toggleSidebarTreeLayout` / `toggleChangedFilesOnly` は `AppDelegate` のアクションで、メインウィンドウが要るので、中で呼ぶ 1 行 `sidebar.applyDisplayChange(_:)` を直接呼んで全件に含める
- AC #1: 戻る / 進むは `HistoryButtonView.mouseDown(with:)` を実際に通す。mouseUp は `NSApp.postEvent` で積まず、テスト用の窓の `nextEvent` から返す(積む形は、テストのプロセスが残りを実行せず終了コード 0 で終わった)
- AC #2: 履歴ボタンのメニュー項目を選んでも `onClick` は呼ばれない
- AC #2: サイドバーは `selectControl` に全 Kind を渡し、`command` のあるものだけ出る。nil のコマンド、キーを外したメニューでも出ない
- AC #3: 2 回呼ぶと後の 1 つだけが残り、1 回目の消去 Task は取り消し済み。表示時間 0 を渡して Task を待つと消える
- AC #4: 同じ storage の設定を切り替えると、作成済みのモデルの次のクリックから効く。2 窓でも同じ。既定はオン。`SharedDependencyDefaultsTests` の一覧に足す
- AC #6: 文字列が `ButtonCommand.tooltip` と一致し、メニューのキーを変えると変わる
- 決定 4: `.slide` では出ない(`ViewerWindowKindTests` とモデルの両方)
- AC #1(PDF): 押下の処理を internal の `PDFFindOverlay.stepClicked(forward:)` に出し、テストから直接呼ぶ。NSButton は探さない
- `SettingsViewSnapshotTests` は項目の追加に合わせて直す

実機(動作確認係):
1. 5 種類の入口をマウスで押して出る。フルスクリーンのツールバーでも出る
2. 表示中に真下をクリック・スクロール・文字選択できる(web、PDF、フォルダー一覧)
3. 連続クリック(差分、モード、検索の次へ)で読む邪魔にならないか。(決定: 2 秒、既定オンのまま)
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
10. 行数(`scripts/check-type-group-size.sh` の実測): `ViewerToolbarController` 336 / 350。呼び出しで約 10 行増え、機能名の移動で減らして 350 以内に収める。`ViewerWindowController` 903(上限も 903)。プロパティと init で増えるので(実測 906)、 `scripts/type-group-exceptions.txt` を理由つきで実測値へ更新した。新しい責務は新しい型に置く

文書は `docs/dev/viewer-ui.md`(「ボタンのツールチップ」の後)と `docs/dev/native-app-design.md` の部品表を更新する。
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
キーは ButtonCommand.shortcut(in:) から引ける（TASK-969）。表示の処理は ViewerToolbarController に足さず別の型に置く。型グループが 336 行で、上限 350 行に近い。

AC #1 と #2 の文言を変えた(2026-12-28)。元は「マウスでクリックすると」「キーやメニューからの操作では出ない」。VoiceOver やスペースキーでボタン自体を押したときも出すと決めたため、「ボタンを押すと出る。ショートカットキーとメニューでは出ない」に合わせた。マウスかどうかを NSEvent で見分ける案は、NSApp.currentEvent に前のクリックが残る(実測)ので採らない。

## 実装の検証(2026-12-28)

- テスト: 最終コードで befoldTests 2185、befoldWebKitTests 9、befoldPDFTests 92、befoldCLITests 85 がすべて成功(known issue 1 件は既存の BlockingGateTests)。表示を出す処理を空にした状態で落ちることを、実装前に確認
- 配線を外す・判定を壊す変更で落ちることも確認: 各ボタンの呼び出し、» メニューの除外、履歴メニューとの分離、押す前の機能名、設定とスライドの判定、消去 Task の取り消し
- swiftformat 0 件、型グループの行数は閾値以内、xcodebuild 成功。swiftlint は新しい指摘なし。既存の ViewerWindowController.init の長さの警告が 47 行から 48 行になった(init での生成 1 行)
- 責務レビュー(responsibility-reviewer): High 0 件。M-1(機能名の決め方が 2 か所)は `ViewerToolbarHost.toolbarTitle(of:)` へ一本化。L-1 / L-3 / L-6 はコメントを直した。L-2 / L-4 / L-5 / L-7 は任意の指摘で、現状のままとした
- `SettingsViewSnapshotTests` は、画像の上下の端 1 行を文字の行に数えないよう直した。Section を足して高さが変わり、最下行の窓の縁が濃く描かれて見本の行と取り違えたため。右端が揃うことの条件は緩めていない

## 実機で確かめる項目(未チェックの AC)

- #1 表示の位置と見え方、#4 設定画面での切り替え、#5 下の本文の操作、#7 スライドの窓と既定値、#8 VoiceOver と視差効果を減らす設定。判定の部分(#1 の文言と自動で消えること、#4 の作成済みの窓への反映、#7 のスライドで出ないこと)は自動テストで固定済み

l10n の検査: 2 つのカタログとも en / ja の漏れと書式指定子の不一致は 0 件

差分レビューの軽微な 3 点を反映: 狭い窓でもキーが残るよう文言の省略を中央にした。本番の組み立てが NSApp.mainMenu からキーを引くことをテストで固定した(配線を { nil } にすると落ちることを確認)。ViewerWindowDependencies の doc の改行を直した。befoldTests は 2186 件が成功

## 実機確認(2026-12-28)

d0d11675 の Debug ビルド、英語表示、ダーク。利用者が手で操作して確認した(自動操作はアクセシビリティ API が拒否されて使えなかった)。

- #1 / #3: ツールバー、戻る / 進む、サイドバーのボタンで出る。続けて押すと最後の 1 つだけになり、約 2 秒で消える
- #2: ⌘L、View メニュー、履歴の長押しでは出ない
- #4: 設定のオン・オフが、開いている 2 つの窓に次の操作から効く
- #5: 本文と PDF で、表示の真下のスクロール・クリック・文字選択が普段どおり効く。PDF のページ表示と重ならない
- #7: スライドの窓では出ない。既定はオン、表示時間は 2 秒のままに決定(利用者)。使ってみて読む妨げにならなかったため。起動時に一度だけ尋ねる案は、実物を見る前では判断しにくく、ファイルを開く起動に割り込み、設定で切れば足りるため見送った
- #8: 視差効果を減らす設定では動きが付かない。VoiceOver では表示が読み上げられず、ボタンの読み上げも途切れない

実機で未確認: 日本語表示、ライトでの見え方、フルスクリーン、幅の狭い窓での省略のされ方、「続きを読み込む」と HTML の案内との重なり、フォルダー一覧の上での操作。スペースキーでボタンを押したときに出ることは、確認の結果に記載が無い(マウスと同じアクションを通る作り)。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
ショートカットのあるボタンを押すと、機能名とキーを本文の下端中央に 2 秒出すようにした。ツールチップは待った人にしか見えず、すぐ押す人がキーに気づかないため。ショートカットキーとメニューの操作、キーの無いボタン、スライドの窓では出さない。設定(⌘,)でオフにでき、既定はオン。

表示の状態は窓ごとの `ShortcutHintModel`、見た目は `ShortcutHintOverlay`、設定は `ShortcutHintPreference` が持つ。文言は TASK-969 のツールチップと同じ仕組みから引く。

検証: befoldTests 2186 件ほか全ターゲットが成功、swiftlint の新規指摘 0 件、xcodebuild 成功。利用者が実機で確認した。未確認の項目(ライト、フルスクリーン、狭い窓など)は Notes にある。
<!-- SECTION:FINAL_SUMMARY:END -->
