---
id: TASK-963
title: ファイルメニューに「新しいウィンドウ」（⌘N）を追加する
status: Done
assignee: []
created_date: '2026-12-24T11:36:41Z'
updated_date: '2026-12-24T13:42:39Z'
field_updated_at:
  status: '2026-12-24T13:42:39.550Z'
  content: '2026-12-24T13:42:39.550Z'
labels: []
dependencies: []
references:
  - BefoldApp/befold/App/DocumentlessWindows.swift
  - BefoldApp/befold/App/MainMenuBuilder.swift
documentation:
  - docs/dev/viewer-ui.md
priority: medium
type: feature
ordinal: 911000
workflow_history:
  - at: '2026-12-24T11:36:44Z'
    status: To Do
  - at: '2026-12-24T13:19:10Z'
    from: To Do
    status: In Progress
  - at: '2026-12-24T13:24:04Z'
    checked: {ac: [3, 4, 5, 6, 7, 8]}
  - at: '2026-12-24T13:42:39Z'
    from: In Progress
    status: Done
    checked: {ac: [1, 2]}
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
ブックマークを新しいウィンドウで開きたい、という要望（2026-12-24）。今のメニューには新しいタブ（⌘T）しか無く、ブックマークは手前が空タブならその中、文書タブなら隣の新しいタブで開く。別の窓で見るには、タブで開いてからタブを窓の外へドラッグする必要がある。

空の窓を開く「新しいウィンドウ」があれば、⌘N のあとにブックマークを選ぶだけで済む。Quick Open・Open Recent・⌘O も、手前が文書の無い窓ならその中で開くので、同じ手順で使える。

現状（2026-12-24 にコードと docs/dev/viewer-ui.md で確認）:
- ⌘N はメニューで使われていない
- 文書の無い窓は DocumentlessWindows.open(relativeTo:) が開く。今は起点の窓があれば必ずそのタブになる。独立した窓にする口を足せばよく、新しい窓の型は要らない見込み
- 起点の窓が無い ⌘T は、すでに独立した空の窓を開いている（ホームを起点にサイドバーを畳む）

着手前に決めること: ブックマークのファイルが別の窓で既に開いているとき、今の規則（TASK-916）ではその窓が前面に出て、空の窓が残る。⌘N で開いた窓でも同じだと「新しいウィンドウで開く」目的を果たせない。規則を保つか、空の窓の中で開くようにするかを利用者に確認する。

範囲外: ブックマークの項目を修飾キーつきで選んで直接新しいウィンドウで開く操作。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 ファイルメニューに「新しいウィンドウ」（英語は New Window、⌘N）があり、窓が 1 つも無いときも、スライド窓が手前のときも使える
- [x] #2 選ぶと、手前の窓のタブに入らず、独立した空の窓が前面に開く
- [x] #3 手前の窓があるときのサイドバーの起点・開閉の引き継ぎを決め、viewer-ui.md に書いてある
- [x] #4 開いた空の窓が手前のとき、どこにも開いていないブックマークを選ぶと、その窓の中で開く
- [x] #5 ⌘N の空の窓が手前のとき、別の窓で既に開いているブックマークを選ぶとその窓の中で開き、同じ窓の別のタブで既に開いていればそのタブを選ぶ。どちらもテストがある
- [x] #6 ⌘T とタブバーの + の動作は変わらない
- [x] #7 キーボードショートカットの一覧に ⌘N が載る
- [x] #8 文書もフォルダー一覧も出していない間、⌘N の窓のタイトルは「新しいウィンドウ」（英語は New Window）、⌘T の空タブは「新しいタブ」のままである
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
### 結論

- ⌘N の窓は「生成時に決まり以後変わらない事実」で見分ける。今ある事実からは導けない（下の表）。消す処理は要らない
- 窓を開く口は `DocumentlessWindows` に 1 つ足す。表示の間だけ自動タブ化を止める（止めないとシステム設定「常に」でタブに入る。実測）
- 判定は `ViewerWindowOpenPolicy` に 1 つ足し、`DocumentOpener` は要求の時点でそれを読む

### 1. ⌘N の窓の見分け方

今ある事実から導く案を 2 つ検討した。P1 = 文書が無く、タブが 1 枚（`ViewerTabGrouping.tabWindows(of:).count == 1`）。P2 = P1 かつ本文が `.empty`。P3 = 生成時の事実 かつ 文書が無い。「中で開く」になるものを ○ とする。

| 窓 | 求める結果 | P1 | P2 | P3 |
|---|---|---|---|---|
| ⌘N の直後 | ○ | ○ | ○ | ○ |
| ⌘N のあとサイドバーでフォルダーへ移動 | ○ | ○ | × | ○ |
| ⌘N の窓に ⌘T でタブを足した（⌘N 側のタブ） | ○ | × | × | ○ |
| 上で足した ⌘T のタブ | × | × | × | × |
| 窓が無いとき・スライドが手前のときの ⌘T | × | ○ | ○ | × |
| ⌘T の空タブを切り離した窓、隣のタブを全部閉じて残った空タブ | × | ○ | ○ | × |
| `befold <ディレクトリ>` の窓 | × | ○ | × | × |

- P1 はフォルダーの窓と ⌘T を巻き込む。P2 はフォルダーを 1 回選ぶだけで ⌘N の扱いが消える（文書の無い窓でもフォルダー行の選択で本文は一覧になる: `DocumentOpenerFolderTests.selectingFolderRowInBlankPresentsListing`）
- 窓が無いときの ⌘T と ⌘N は同じ見た目・同じ中身の窓になるので、どんな導出でも区別できない。「⌘T は変えない」を守るなら、生成元の記録が要る

採用（P3）:
- `ViewerWindowOpening` に `case emptyWindow(sidebarAt: URL?)` を足す。本文とサイドバーの起点は `.empty` と同じ。網羅的な switch なので扱い漏れはコンパイルで落ちる
- `ViewerWindowController` に `let openedAsNewWindow: Bool` を足し、init で `opening` から決める。引数は増やさない（渡し忘れが起きない）。この 1 つを、ブックマークの扱いとタイトルの両方が読む
- 立つのは生成時だけ。以後変わらず、消す処理は無い。効くのは文書が無い間だけで、文書 → 文書無しの遷移は無いので（コード参照: `ViewerWindowOpening` の doc、`DocumentSource.requestedURL` への代入は 1 か所で非 nil）、文書が入れば自然に効かなくなる
- `ViewerWindowKind` には足さない。あちらは文書が入った後も効く種別で、この性質は最初の文書まで

### 2. 窓を開く口

`DocumentlessWindows.open` では `source` がサイドバーの引き継ぎ元とタブの結合先を兼ねる。新しい `openWindow(relativeTo:)` は引き継ぎ元としてだけ使う。

- 引き継ぎ元は今と同じ `tabSource` を通す。スライド窓も `inheritableSidebar` を返すので、通さないとスライドのフォルダーを引き継ぐ
- フォルダー・一覧・ツリーの展開は `SidebarInheritance.seed(from:opensAsTab: false)`。開閉は引き継がず、最後に操作した値（保存値）から始まる。引き継ぎ元が無ければホームから畳んで始める
- `ViewerTabGrouping.present` へは `asTabOf: nil` を渡す
- メニューは `AppDelegate.newWindow(_:)`。手前の窓は `ActiveViewerProvider.fromMainWindow()` から取る（Quick Open のパネルがキーでも元の窓を引ける。コード参照: 同 doc）。応答するのは AppDelegate だけで、`validateMenuItem` は対象外の項目に true を返すので、窓が無くてもスライドが手前でも選べる。スライドのキー監視は ⌘ 付きを無視する（`SlideKeyAction.action`）
- 位置は既存の処理でずれる（`ViewerWindowChrome.offsetFrameToAvoidOverlap`）

タイトル（ユーザーの決定 2026-12-24）: 文書もフォルダー一覧も出していない間、⌘N の窓は「新しいウィンドウ」（New Window）、⌘T の空タブは今のまま「新しいタブ」。

- 導出は `ViewerWindowChrome.applyURL` の 1 か所のまま、既定値の無い引数 `openedAsNewWindow` を足す。呼び出しは生成時（`makeWindow`。`opening` から渡す）と `ViewerWindowController.applyURLToWindow`（controller の値を渡す）の 2 か所だけ
- 生成時だけに当てると、フォルダーへ移動したあとそのフォルダーが消えて空の画面へ戻ったとき、「新しいタブ」に変わる。後者にも渡すのはこのため
- 文書かフォルダー一覧を出している間は、今と同じくその名前になる
- 文字列はメニュー項目と同じ `menu.file.newWindow` を使う（空タブが `menu.file.newTab` を使うのと同じ形）

自動タブ化（着手前の実測 2026-12-24、macOS 27.3。同じ `tabbingIdentifier` の素の NSWindow 2 枚を出す小さなプログラムを `-AppleWindowTabbingMode` 付きで起動。befold 本体の結果は表の下）:

| 設定 | 対策なし | `allowsAutomaticWindowTabbing = false` の間に表示 |
|---|---|---|
| manual | 独立 | 独立 |
| always | **既存の窓のタブに入る** | 独立（対策を戻し、いったん隠して出し直しても独立のまま） |

- befold 本体（動作確認係、45421dca）: always で ⌘N は独立した窓になる。ただし対策を無効にしても独立だった（always の通常窓と、fullscreen 設定のフルスクリーン窓で各 1 回）。素の NSWindow と差が出る理由は未特定。対策は残す（指揮者の判断）
- 対策は `SessionRestorer.restoreLastSession` が既に使っている形。`ViewerTabGrouping.withoutAutomaticTabbing(_:)` へ出して両方で使う
- `tabbingMode = .disallowed` は使わない。戻し忘れると `tabSource` が nil を返し、その窓の ⌘T がタブにならない
- 手前の窓がフルスクリーンのとき（2026-12-24 に実測。同じく素の NSWindow のプログラム）: 設定が fullscreen・always・manual のどれでも、対策ありなら独立した窓になり、手前の窓と同じ見えているスペースでキーになった。新しい窓自体はフルスクリーンにならない。設定が fullscreen で対策なしだと、タブに入る
- 同じ場合の befold 本体（動作確認係）: プログラムと違い、新しい窓もフルスクリーンになり、専用のスペースへ切り替わる。fullscreen・always・manual とも同じ。既存の「新しいウィンドウで開く」も manual で同じ挙動なので、受け入れる（指揮者の判断）

### 3. 判定の置き場

- 現状、TASK-916 の判定は `DocumentOpener` の private な `openViewer` にある（`prefersExistingWindow && hasReusableWindow`）
- `ViewerWindowOpenPolicy.existingWindowScope(from:)` を足す。既存の窓を探す範囲を、要求と起点の組（`OpenRequest`）で返す。文書が入る前の ⌘N の窓なら「同じタブグループ」（`.newTab` とその窓）、ほかは「すべての窓」（`.currentTab` と起点なし）。どちらも既存の `reusableWindow` の表で引く
- `DocumentOpener.openViewer(for:)`（記憶済みリストの入口）が、手前の窓を取るのと同じ**要求の時点**で読む。待ち行列の中で読むと、同じブックマークを素早く 2 回選んだとき、2 回目は窓に文書が入った後になり、別の窓の古いタブが前面に出る。要求の時点なら 2 回目も範囲は同じグループで、1 回目が入った ⌘N の窓が選ばれる
- 中で開く処理は既存の `documentlessHost` のまま。Quick Open・⌘O・ドロップはもともと手前の空の窓で開くので変更なし。Finder と CLI は空の窓を使わないまま
- 解決中に ⌘N の窓が閉じたら `resolveOrigin` が起点なしに倒し、既存の窓があれば前面に出る（今の規則）

### 4. テスト（破ると落ちるもの）

| テスト | 落ちる条件 |
|---|---|
| 別の窓で開いているファイルを記憶済みリストから開く。⌘N の窓 / ⌘N のあとフォルダーへ移動 / ⌘N に ⌘T を足した後の ⌘N 側 → 中で開く（2 枚）。⌘T の空タブ / 窓が無いときの ⌘T / フォルダーの窓 / ⌘N の窓に足した ⌘T → 既存の窓（1 枚、空の窓は残る） | 判定を P1・P2 に変える、または規則を全部の空の窓へ広げる |
| どこにも開いていないファイルは ⌘N の窓の中で開く | 起点を渡さない |
| 同じ窓の別のタブで開いているファイルは、記憶済みリストからならそのタブを選び（別の窓でも開いていても同じ）、Quick Open なら空の窓の中で開く | 範囲を「探さない」にする |
| ⌘N の窓で同じ項目を続けて 2 回選んでも、別の窓のグループの選択タブが変わらず、窓も増えない | 判定を待ち行列の中へ移す（枚数では見えないので、ファイルを選択されていないタブに置き、選択タブで測る） |
| ⌘N の窓に文書が入った後は、今の規則（既存の窓を前面）に戻る | 文書の有無を見ない |
| 手前に文書の窓があっても ⌘N はそのタブに入らない。⌘N の窓からの ⌘T はそのタブになる | `asTabOf` に起点を渡す / `tabbingMode` を残す |
| 窓が表示された瞬間（`isVisible` の通知）の `allowsAutomaticWindowTabbing` が false、戻った後は元の値（元が true・false の両方）。⌘T では元の値のまま | 対策を外す（システム設定はテスト中に差し替えられなかったので、結合の有無ではなくこれを測る） |
| サイドバー: フォルダーと展開は引き継ぎ、開閉は保存値。窓なし・スライドが手前ならホームで畳む | `opensAsTab: true` にする / `tabSource` を外す |
| タイトル: ⌘N の窓は `menu.file.newWindow`、⌘T の空タブ（起点あり・窓が無いとき）は `menu.file.newTab` | 空の窓のタイトルを 1 つにまとめる / 窓の事実を渡さない |
| ⌘N の窓でフォルダーの一覧を出し、そのフォルダーが消えて空の画面へ戻ると、タイトルも「新しいウィンドウ」に戻る | 生成時だけタイトルを当てる |
| File メニューの ⌘N の項目とアクション。Help の一覧に載る | 項目を消す |

`BlankDocumentTabTests` と `DocumentTabOpeningIntegrationTests` の既存のテストは変えない（AC #6）。

### 5. 文書と表示

- `docs/dev/viewer-ui.md` の空タブの節: ⌘N、タイトル、引き継ぎ、記憶済みリストの例外。`docs/dev/native-app-design.md`: `DocumentlessWindows` と `ViewerWindowOpenPolicy` の行。`SidebarInheritance` の行は実装時に要否を見る
- `Localizable.xcstrings`: `menu.file.newWindow`（新しいウィンドウ / New Window）。File メニューの先頭、New Tab の上に置く
- アプリ内のショートカット一覧はメニューから作るので自動で載る（`HelpShortcutSections`）。アプリ内の機能説明は主力機能だけなので変えない
- サイト: `site/src/views/shortcuts.ts`、`site/src/views/feature-sections.ts` のタブの項、`site/test/shortcuts.test.ts` の期待表（全件一致なので足さないと落ちる）。README.md / README.ja.md のタブの行

### 決まったこと（2026-12-24）

ユーザーの決定:
- 窓が無いとき・スライドが手前のときも ⌘T は変えない
- ⌘N の窓だけタイトルを「新しいウィンドウ」にする
- ブックマークの管理パネルから開く場合は今回の範囲外

指揮者の判断:
- ⌘N の窓でも、選んだファイルが同じ窓の別のタブで既に開いていれば、そのタブを選ぶ
- Open Recent のフォルダーは変えない（別の窓で開き、空の窓が残る）

### 動作確認係に頼むこと

- 起動引数 `-AppleWindowTabbingMode always` で、⌘N が独立した窓になるか
- 手前の窓がフルスクリーンのときの ⌘N
- スライドが手前のとき、窓が無いときの ⌘N
- ⌘N → Bookmarks メニュー → 別の窓で開いているファイル

### 範囲外で見つけたこと（直さない）

- 既存の「新しいウィンドウで開く」は自動タブ化を止めていないが、befold 本体では設定が「常に」でもタブに入らなかった（動作確認係）。着手前の「タブに入る見込み」は外れていた
- 同じファイルが 2 つの窓にあるとき、記憶済みリストからは先に開いた窓が前面に出る（`reusableWindow` の `.currentTab` は候補の先頭）。⌘N で重複が作りやすくなり、目にする機会が増える
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
決定（2026-12-24、ユーザー）: ⌘N で開いた空の窓では、別の窓で既に開いているブックマークもその窓の中で開く。TASK-916 の「既存の窓を前面に出す」規則は ⌘N の窓には適用しない。
決定（2026-12-24、指揮者。ユーザーには未確認）: ⌘T の空タブと befold <ディレクトリ> の窓の動作は変えない。Open Recent はブックマークと同じ扱い。サイドバーは「新しいウィンドウで開く」と同じ引き継ぎで、窓が無いとき・スライド窓が手前のときはホームから畳んで始める。
設計（レビュー前）: ⌘N の窓は生成時の不変の事実で見分ける。タブの枚数や本文の状態からは、窓が無いときの ⌘T やフォルダーの窓と区別できないため。
着手前の実測（2026-12-24、素の NSWindow のプログラム。befold 本体の結果は下の「動作確認」）: AppleWindowTabbingMode=always では対策なしの新しい窓が既存の窓のタブに入り、表示の間だけ allowsAutomaticWindowTabbing を false にすると独立した。

決定（2026-12-24、ユーザー）: ⌘T は窓が無いとき・スライドが手前のときも変えない。⌘N の窓だけ、空の間のタイトルを「新しいウィンドウ」（New Window）にし、⌘T の空タブは「新しいタブ」のまま。ブックマークの管理パネルから開く場合は今回の範囲外。
決定（2026-12-24、指揮者）: Open Recent のフォルダーは ⌘N の窓でも変えない（別の窓で開き、空の窓が残る）。

決定（2026-12-24、指揮者。設計レビューを受けて）: ⌘N の窓でも、選んだファイルが同じ窓の別のタブで既に開いていれば、そのタブを選ぶ（空の窓は残す）。Quick Open などほかの入口は変えない。

実装（2026-12-24）: ⌘N の窓は ViewerWindowOpening.emptyWindow で始め、ViewerWindowController.openedAsNewWindow に残す。既存の窓を探す範囲は ViewerWindowOpenPolicy.existingWindowScope が要求の時点で決める。自動のタブ化は ViewerTabGrouping.withoutAutomaticTabbing で表示の間だけ止め、SessionRestorer も同じ口を使う。
型グループの行数: ViewerWindowController は 899 → 904、MainMenuBuilder は 467 → 468。参照の無いメンバーは見つからず相殺できなかったので、上限を実測値へ上げ、理由を type-group-exceptions.txt に書いた。
検証: 仮実装で新しいテストが落ちることを確かめてから本実装を入れた。実装を 11 か所、1 つずつ壊し、どれも対応するテストが落ちた。swift test は befoldTests 2153 件・WebKit 9 件・PDF 92 件・CLI 82 件が成功。xcodebuild 成功。swiftlint の新規違反 0 件（既存の init の行数超過が 47 → 48 行）。サイトのテスト 443 件成功。
responsibility-reviewer: High / Medium なし。Low 2 件（文書の有無を policy 側でも見る、Origin を OpenRequest へ改名）は直した。
動作確認（2026-12-24、befold 本体、45421dca。アプリ内からの合成入力）: 9 項目とも期待どおり。スライドが手前、窓なし、フォルダーの引き継ぎ、日英の文言、always での再起動後の復元を含む。
- always で ⌘N は独立した窓になる。withoutAutomaticTabbing を無効にしても独立だった（always の通常窓と、fullscreen 設定のフルスクリーン窓で各 1 回）。素の NSWindow のプログラムと差が出る理由は未特定。対策は残す（指揮者の判断）
- 手前の窓がフルスクリーンなら新しい窓もフルスクリーンになり、専用のスペースへ切り替わる（fullscreen・always・manual とも）。既存の「新しいウィンドウで開く」と揃っているので受け入れる（指揮者の判断）
- 既存の「新しいウィンドウで開く」も always でタブに入らなかった
差分レビュー: 指摘なし。
未確認: 物理キーでの ⌘N と、システム設定を実際に「常に」へ変えたときの動作（確認は起動引数で行った）。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
ファイルメニューに「新しいウィンドウ」（⌘N）を追加した。手前の窓のタブに入らない独立した空の窓を開き、そこでブックマークや Open Recent から選んだファイルは、別の窓で開いていてもこの窓の中で開く。同じ窓の別のタブで開いていれば、そのタブを選ぶ。空の間のタイトルは「新しいウィンドウ」。⌘T の動作は変えていない。自動テストと befold 本体での動作確認は済み。物理キーでの ⌘N と、システム設定を実際に「常に」へ変えた確認はしていない。
<!-- SECTION:FINAL_SUMMARY:END -->
