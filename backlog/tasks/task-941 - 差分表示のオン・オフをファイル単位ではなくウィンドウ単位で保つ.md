---
id: TASK-941
title: 差分表示のオン・オフをファイル単位ではなくウィンドウ単位で保つ
status: Done
assignee:
  - '@claude'
created_date: '2026-12-07T08:57:26Z'
updated_date: '2026-12-07T09:33:52Z'
labels: []
dependencies: []
priority: medium
type: enhancement
ordinal: 868000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
レビューでは、差分を表示したままファイルを次々に切り替えて見たい。いまは表示モード(差分の有無を含む)を WindowPresentationMemory が窓ごと・ファイルごとの表(displayModes)で覚えている(TASK-565)。このため差分を出してから別ファイルへ移ると、そのファイルの記憶(既定はレンダリング表示)へ戻り、差分が外れる。差分のオン・オフだけを窓の状態にするのか、レンダリング/ソースの側も含めて窓単位にするのかは、着手時に決める(コード種別は常にソース表示になる、片側の差分しか描けない種別がある、といった制約は TASK-934 の switchingSide / togglingDiff と supported(for:) が扱っている)。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 差分を表示した窓でサイドバーなどから別ファイルへ切り替えると、移った先でも差分が表示される
- [x] #2 差分を外した窓では、別ファイルへ切り替えても差分は表示されない
- [x] #3 移った先の種別で差分を描けない場合は、差分を描ける側へ寄せるか差分なしで表示し、窓の差分オンの状態は失われない(別の描けるファイルへ戻れば差分が出る)
- [x] #4 別の窓の差分のオン・オフには影響しない
- [x] #5 上の振る舞いを確かめるテストがあり、viewer-ui.md の記述が新しい振る舞いに合っている
- [x] #6 CLI の --diff で開いた窓では、別ファイルへ切り替えても差分が表示される。--source / --preview は窓の差分をオフにする
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
方針(ユーザー合意): 差分の有無だけを窓単位にし、レンダリング/ソースの側はこれまでどおりファイル単位で覚える。
1. WindowPresentationMemory の displayModes(ファイル → 4 値)を、ファイル → 側(isSourceMode の Bool)の表と、窓に 1 つの showsDiff に分ける。displayMode(for:) は「そのファイルの側 + 窓の差分」を合成し、setDisplayMode(_:for:) は側をファイルへ、差分を窓へ書き分ける。公開 API は変えないので、呼び出し側(ViewerDocumentPresenter.setDisplayMode / performFileSwitch / restoredDisplayMode)は触らない
2. 降格は従来どおり restoredDisplayMode → ViewerDisplayMode.supported(for:) の 1 箇所。差分を描けない種別(画像など)へ移っても降格は記憶を書き換えないので、窓の差分オンは残る(AC #3)。Mermaid のようにソース側しか差分を描けない種別は .renderedDiff → .diff に降格される
3. 窓の差分を書くのは setDisplayMode(ユーザー操作)だけ。CLI の --diff / applyDisplayMode は記憶を書かない既存規則(ADR 0002)のまま
4. テスト: WindowPresentationMemoryTests に、差分が別ファイルへ持ち越される・側はファイルごと・差分オフも持ち越す・降格しても窓の差分は残る、の各ケース。ViewerWindowController 経由でファイル切替後に差分が出る結合テスト 1 本。窓 2 つが独立していることは memory が窓ごとに 1 個(既存)で担保、テストで確認
5. 文書: ADR 0002 の分類(差分のオン・オフは窓の状態、保存値なし=新しい窓はオフ)、native-app-design.md の WindowPresentationMemory 行、viewer-ui.md の表示モードの節
6. 検証: swift test --skip PDF、swiftlint-baseline、markdownlint、doc 系 pre-commit、修正を戻すとテストが落ちることの確認

設計レビュー(/review-design)の結果:
1 真実の源: 窓の差分はユーザー操作(setDisplayMode)が書いた値で、内容の有無は見ない。降格は種別の事実で決める supported(for:) のまま
2 不変条件: 4 値の型、setDisplayMode が唯一の入口、保存値を読むのは提示開始(オープン ViewerWindowController の init 経路・performFileSwitch)だけ、の 3 つは変えない。降格は記憶を書かない。リネームはライブ値を引き継ぐ(記憶を読まない)まま。migrate は側の表だけを移す(窓の差分はパスに紐づかない)
3 消費側: displayMode(for:) を読むのは restoredDisplayMode だけで、呼び出し元はオープンと performFileSwitch(履歴の戻る/進むも performFileSwitch を通る)。cmd+U の戻り先(sourceToggleReturn)はファイル単位のままで影響なし。CLI の --diff は記憶を書かない既存規則のまま(この起動限りの上書き)。したがって --diff で開いた窓でファイルを切り替えると差分は付かない。報告時に別論点として示す
4 表示: 新しい状態は増えない。差分を描けない種別(画像など)を表示中は、ツールバーの差分ボタンはオフに見える(実際の表示どおり)。差分を描ける種別へ戻れば再びオンになる
5 順序: performFileSwitch の順序は変えない。差分の取得は従来どおり、読み込み完了後の更新経路が行う(ファイルに .diff を覚えていた従来の切替と同じ経路)
6 高頻度: 追加は定数時間の合成 1 回だけ
7 測るもの: memory 単体テストに加え、窓コントローラでファイルを切り替えた後の store.displayMode を測る結合テストを置く
8 非同期: openFile が diffContent を捨て、refreshDiff が着地時に URL を照合する(既存)。なお openFile が .unavailable に落とす点は TASK-942(ちらつき)の候補原因で、本タスクでは触らない
9 粒度: WindowPresentationMemory は ViewerDocumentPresenter が let で 1 個だけ作り、注入口もデフォルト引数も無いので窓ごとが構造で守られている。窓 2 つが独立していることをテストで確認する
10 行数: WindowPresentationMemory 91 → 約 105 行、ViewerDocumentPresenter 312 は変わらない。stored property は 1 つ(showsDiff)増えるが、既存の関心である「窓の生存期間だけの表示の記憶」に属する。準拠・クロージャは増えない

修正(実装後の見直し): 計画 3 の「窓の差分を書くのは setDisplayMode」を改め、書くのは ⌘3(ViewerDocumentPresenter.toggleDiff)だけにした。setDisplayMode は側だけを書く(WindowPresentationMemory.setSourceSide)。理由: ⌘1 / ⌘2 / ⌘U で差分を描けない側(Mermaid のレンダリング側、CSV のソース側)へ移ると switchingSide が差分を外し、それが窓の差分オフとして書かれて、次のファイルから差分が付かなくなっていた。画像を挟む降格で窓の値を残すのと同じ考え方に揃えた
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
実装: WindowPresentationMemory の表を、ファイル → 側(Bool)の表と窓に 1 つの showsDiff に分けた。displayMode(for:) / setDisplayMode(_:for:) / restoredDisplayMode(for:) の形は変えていないので、呼び出し側(ViewerDocumentPresenter・performFileSwitch・オープン)は無変更。降格は supported(for:) の 1 箇所のまま。
テスト: ViewerWindowControllerSourceModeTests の diffModeIsRememberedPerFile(旧粒度を固定していた)を diffOnOffIsKeptPerWindow(swift→swift→png→swift、差分オフの持ち越し)と sideIsStillRememberedPerFileUnderDiff(md 2 つで側はファイルごと)に置き換えた。WindowPresentationMemoryTests に窓単位の差分・降格を挟んだ持ち越しの 2 件を足し、startsEmpty で新しいインスタンス(=別の窓)が差分を引き継がないことを見る。実装を HEAD に戻すと新しい単体テスト 2 件が落ち、戻すと通ることを確認。2 窓が独立していることは ViewerWindowManagerDiffTests.diffModeStaysWithinWindow(既存)も通っている。
検証: swift test --skip PDF 2042 件成功(known issue 1 件は既存)、swiftlint の main とのベースライン差分ゼロ(45→45)、swiftformat --lint 全ターゲット 0 件、markdownlint・check-doc-citations・check-doc-symbols 成功、site の format:check と vitest 440 件成功。PDF 分離テストは PDF に触れていないので回していない。
文書: ADR 0002(差分の有無を窓の状態へ。保存値は持たず新しい窓はオフ、CLI --diff は書かない)、native-app-design.md の WindowPresentationMemory 行、viewer-ui.md の表示モードの節、機能紹介の文言(featureOverview.displayModes.detail の日英)、配布サイトの Git 差分表示の説明。追記文は yomiyasu で推敲した。
未実施: 実機での手動確認(サイドバーからの切替で差分が持ち越されること)。
別論点: CLI の --diff で開いた窓は、記憶を書かない既存規則(ADR 0002)のため、ファイルを切り替えると差分が付かない。必要なら別タスクで扱う。TASK-942(ちらつき)の候補原因として、ViewerStore.openFile が diffContent を .unavailable に落とす点を確認した(本タスクでは触っていない)。

見直しで直したこと: (1) 差分オンの窓で Mermaid へ移って ⌘1 を押すと、窓の差分まで消えていた。テスト choosingSideWithoutDiffKeepsWindowDiff で再現し(修正前に落ちることを確認)、窓の差分を書くのを toggleDiff だけにした。setDisplayMode が窓の差分も書く形へ一時的に戻すと、このテストが落ちることも確認した。(2) 切替後に差分本文が取得されることを ViewerWindowControllerDiffPendingTests.fetchesDiffForSwitchedFileWhileDiffIsOn で実測した(取得は読み込み完了 → refreshGitStatuses → gitContextDidChange → refreshDiff の既存経路が運ぶ)。テストの切替先を .swift にしたのは、フィクスチャが全ファイルに同じ内容を入れるため。種別と内容が同じだと ViewerContentState.applyDisplayState が変化なしとして false を返し、onContentReloaded が出ない。(3) 既存テスト 2 件(selectingDiffModeOnCodeFileStillTransitions / toggleSourceViewRoundTripPreservesDiffMode)は、差分を出す入口を製品と同じ toggleDiff に直した。
再検証: swift test --skip PDF 2044 件成功、swift test --filter PDF 103 件成功、swiftlint の main との差分ゼロ(45 件)、swiftformat 0 件、markdownlint・doc-citations・doc-symbols 成功。追記した文は yomiyasu で推敲した。
別の問題として見つけたもの(本タスクの変更より前からある): 種別と内容がまったく同じ 2 ファイルの間を差分オンで切り替えると、読み込み完了の通知が出ないため、切替先の差分本文が取得されない(openFile が捨てたまま .unavailable)。
未決: CLI の --diff で開いた窓は窓の差分を書かないため、ファイルを切り替えると差分が外れる。ユーザーに判断を仰ぐ。
未実施: 実機での手動確認。

実機確認(2026-12-07、Debug ビルド、/run と同じ -derivedDataPath .build/xcode): 変更ありの 4 ファイル(alpha.swift / beta.swift / gamma.md / chart.mmd)を置いた検証用リポジトリで、System Events から ⌘3・⌘1・Quick Open(⌘P、同じ窓の switchFile を通る)を操作した。各段階で、ツールバーの差分ボタンの AXValue と表示メニューのチェックを読んだ。⌘3 オン → beta → gamma で差分オンが持ち越された(gamma.md はレンダリング差分)。gamma で ⌘3 オフ → alpha でもオフ。alpha で ⌘3 オン → chart.mmd ではソース差分。chart.mmd で ⌘1 を押すとレンダリング表示になり差分は外れ、beta.swift へ移ると差分オンに戻った。beta.swift の窓の画像で、差分の本文(-let b = 1 / +let b = 2)が描かれていることを確かめた。差分ボタンの AX の説明は状態に関わらず「変更を表示」のままだった(状態は AXValue に出る)。TASK-934 で入った既存の表記で、本タスクの変更ではない。

ユーザー判断(2026-12-07): CLI の --diff は、その窓の差分オンとして扱う。これに合わせ、--source / --preview は差分なしの表示を明示した指定なので、窓の差分オフとして書く。こうしないと、差分オンの窓を --source で開き直しても、次のファイルでまた差分が出る。applyCLIDisplay で、降格前の指定から WindowPresentationMemory.showsDiff を書く(--diff で画像を開いても窓の差分は残る)。表示の側は従来どおり記憶へ書かない。テスト: ViewerWindowControllerCLIOptionsTests に diffOverrideTurnsWindowDiffOn(画像を --diff で開き、swift へ切り替えると差分)と sourceOverrideTurnsWindowDiffOff を足し、修正前に落ちることを確認した。文書: ADR 0002 の窓の状態の規則、cli-launch.md、README.md / README.ja.md。追記した文は yomiyasu で推敲した。再検証: swift test --skip PDF 2046 件、--filter PDF 103 件、swiftlint の main との差分ゼロ、swiftformat 0 件、markdownlint・doc 検査成功。CLI 経由の実機確認はしていない(新しい窓の init と既存窓への再適用は、どちらも applyCLIDisplay の 1 箇所を通り、init 経路はテストで通している)。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
差分のオン・オフを窓単位で保つようにした。レンダリング/ソースの側はファイル単位のまま(ユーザー合意)。WindowPresentationMemory が側をファイルごと、差分の有無を窓に 1 つ持ち、復元時に合成して supported(for:) で降格する。窓の差分を書くのは ⌘3(toggleDiff)と CLI の表示指定(--diff はオン、--source / --preview はオフ。ユーザー判断)だけで、側の切替や差分を描けない種別への降格では消えない。新しい窓は差分オフで始まる。テスト・ADR 0002・設計文書・viewer-ui.md・cli-launch.md・README・機能紹介文言・配布サイトを更新。swift test 2046 件・PDF 103 件・swiftlint 差分ゼロ。実機でも Swift / Markdown / Mermaid をまたぐ切替で、差分の持ち越しと本文の描画を確かめた。
<!-- SECTION:FINAL_SUMMARY:END -->
