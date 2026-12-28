---
id: TASK-968
title: 変更のあるファイルだけに絞った状態で、CLI からフォルダーを開けるようにする
status: Done
assignee: []
created_date: '2026-12-25T15:30:59Z'
updated_date: '2026-12-26T05:28:12Z'
field_updated_at:
  status: '2026-12-26T05:28:12.347Z'
  content: '2026-12-26T05:28:12.347Z'
labels:
  - cli
milestone: m-10
dependencies: []
references:
  - BefoldApp/BefoldCLI/OpenCLIOptions.swift
  - BefoldApp/befold/App/CLIDisplayOverrides.swift
  - BefoldApp/befold/App/ViewerDisplayOptionsApplier.swift
  - docs/dev/cli-launch.md
  - TASK-540
  - TASK-700
priority: medium
type: feature
ordinal: 916000
workflow_history:
  - at: '2026-12-25T15:31:01Z'
    status: To Do
  - at: '2026-12-26T04:42:38Z'
    from: To Do
    status: In Progress
  - at: '2026-12-26T05:08:27Z'
    checked: {ac: [2, 3, 4, 5, 6]}
  - at: '2026-12-26T05:28:12Z'
    from: In Progress
    status: Done
    checked: {ac: [1]}
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
レビューしたいフォルダーで 1 行打つと、変更のあるファイルだけが並んだ窓が開くようにする（2026-12-26 のユーザーの提案。紹介動画 TASK-964 の冒頭を、GUI の操作ではなく CLI から始めたい）。今は `befold .` で開いてから ⌃⌘G を押す必要がある。

オプション名の案: `--changed-only` / `--no-changed-only`（Claude の案。TASK-540 では `--changed-files-only` だった）。

## 一度取りやめた経緯

TASK-540（アーカイブ済み）が `--diff` と `--changed-files-only` をまとめて扱い、2026-08-22 に取りやめている。理由は、差分表示が状態に依存し、起動時の指定が「指定したのに効かない」になりやすいことと、動機が無くなったこと。「覆すなら、状態に依存する指定を CLI がどう扱うかから決める」と書かれている。

その後 `--diff` は TASK-700 で CLI に入り、TASK-941 で「窓の値を立てるだけで、効くかは窓が決める」形になった。絞り込みも窓ごとの値なので、同じ形にできる見込み。残る論点は、git 管理外のフォルダーに指定したときの振る舞い。

## 実装の手がかり（2026-12-26 時点のコード）

- 受け口はある。`SidebarDisplayOverrides` は `showChangedFilesOnly` を持ち、`applied(to:)` も混ぜている。CLI 側の `CLIOpenOptions` と `CLIDisplayOverrides` に値が無いだけ
- 既存の窓に当てる経路は別にある。`ViewerDisplayOptionsApplier` と `SidebarDisplayState.applyCLIOverride` の両方に足さないと、開いている窓では黙って捨てられる（TASK-413 と同型）
- 絞り込みを入れるときは git の状態も要る。`--hidden-files` と同じ取り直しで足りるかを確かめる（`SidebarListingCoordinator` の `.toggleChangedFilesOnly`）
- 排他は `HiddenFilesFlag` と同じ `EnumerableFlag`。保存値は書き換えない
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 `befold --changed-only .` で、変更のあるファイルだけが並んだ窓が開く
- [x] #2 すでに開いている窓に対しても効き、保存値（次に開く窓の設定）は変わらない。どちらもテストがある
- [x] #3 git 管理外のフォルダーに指定したときの振る舞いを決め、テストで固定している
- [x] #4 `--no-changed-only` との同時指定がパース段階で弾かれる
- [x] #5 README の日英、配布サイトの CLI の説明、docs/dev/cli-launch.md と viewer-ui.md に載っている
- [x] #6 着手前に /review-design を回し、結果を Implementation Plan に反映している
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
# TASK-968 `--changed-only` / `--no-changed-only` の設計

対象は `befold --changed-only .` で、変更のあるファイルだけに絞った窓を開く機能である。読者は設計レビューの担当と実装者とする。調査は 2026-12-26、`origin/main` の 9592ec4d で行った。

## 結論

- 値は `CLIOpenOptions.showChangedFilesOnly: Bool?` として運び、窓のライブ値だけを変える。新しい状態は作らない。
- 既存の窓への適用は、並び順・不可視ファイル・変更のみの 3 値を 1 回の代入と 1 回の一覧取得にまとめる。値ごとの分岐は増やさず、今ある 2 つを 1 つに減らす。
- git 管理外では GUI と同じく全件を表示する。加えて CLI が標準エラーへ警告し、終了コードは 0 とする。
- 新しい窓で `--compare` と併用すると、全件が一瞬見える不具合がある。これも同じタスクで直す。

## 決定事項

設計レビューと指揮者の判断により、次のとおり決めた。

| 番号 | 論点 | 決定 |
|---|---|---|
| 1 | git 管理外に指定したとき | 全件を表示し、CLI が警告する。終了コードは 0 |
| 2 | `--compare` 併用時に全件が一瞬見える不具合 | このタスクで直す。行数の上限は上げない |
| 3 | 動画で変更ファイルを一覧に並べる方法 | このタスクでは扱わず、TASK-964 で決める |

論点 1 で警告を出さないと、「指定したのに黙って効かない」が残る。エラーにすると、CLI の近似判定が誤ったときに窓を開けなくなる。

論点 3 の背景は表示形式にある。リスト表示では、開いたフォルダー直下の変更ファイルと、変更を含むフォルダーだけが並ぶ。深い階層の変更ファイルまで開いて見せるのはツリー表示である。

## 値が通る経路

1. `ChangedOnlyFlag`（`EnumerableFlag`）がパースする。両方を指定すると、パース段階でエラーになる。
2. `OpenCLIOptions.cliOpenOptions` が `Bool?` へ変換する。未指定は nil で、窓の値を変えない。
3. `CLIRequestWire` が `CLIOpenOptions` を JSON で運ぶ。
4. `DocumentOpener.openPaths` が、ディレクトリなら `DocumentlessWindows.openFolder`、ファイルなら `ViewerWindowManager.openViewer` へ渡す。
5. `CLIDisplayOverrides` が値を受け、`sidebar` で `SidebarDisplayOverrides` へ写す。
6. 新しい窓は生成時に、既存の窓は `ViewerDisplayOptionsApplier.apply` で 1 回だけ当てる。

窓を開く分岐は 5 つある。どの分岐も `CLIOpenOptions` を丸ごと渡すので、分岐ごとの追加は要らない（コード参照: `ViewerWindowManager+OpenViewer.swift`、`DocumentlessWindows.swift`、`ViewerWindowBuilder.swift`）。

| 渡したもの | 分岐 | 当てる場所 |
|---|---|---|
| フォルダー | 新しい窓 | `ViewerWindowController.init` |
| フォルダー | 同じ一覧を出している窓 | `ViewerDisplayOptionsApplier` |
| ファイル | 新しい窓 | `ViewerWindowController.init` |
| ファイル | 同じファイルを開いている窓・タブ | `ViewerDisplayOptionsApplier` |
| ファイル | 起点が文書の無い窓 | `ViewerDisplayOptionsApplier` |

最後の分岐は CLI からは通らない。`openPaths` は起点の窓を渡さないためである。

ファイルを渡したときは、そのファイルの親フォルダーの一覧を絞り込む。開いている文書の行は、変更が無くても残る（コード参照: `FileListFilter.presentedPathKey`）。サイドバーの開閉は変えない。`--sort` と `--hidden-files` も同じ扱いである。

セッション復元の `SessionRestorer` も `options` を丸ごと渡す。ただし、本番の呼び出し元は既定値だけを渡す（文書参照: TASK-413 の Notes）。

## 足す箇所

| ファイル | 変更 |
|---|---|
| `OpenCLIOptions.swift` | `ChangedOnlyFlag` と `@Flag`、変換の 1 行 |
| `CLIOpenOptions.swift` | フィールド、`init`、`CodingKeys`、decode、encode |
| `CLIDisplayOverrides.swift` | フィールド、`sidebar`、`init(_:)` |
| `SidebarDisplayState.swift` | `applyCLIOverride` の引数を差し替える |
| `ViewerDisplayOptionsApplier.swift` | 2 つの分岐を 1 つにまとめる |
| `CLIAppLauncher.swift` | git 管理外の警告 |
| `ViewerWindowController.swift` | 行番号を当てる 2 行を `seed(_:)` の呼び出し 1 行へ替える |
| `ViewerWindowController+FileNavigation.swift` | 文書無しの窓で空振りになる適用を消す |

`CLIOpenOptions` の Codable は手書きなので、1 か所でも足し忘れるとワイヤで値が消える。encode は `encodeIfPresent` を使い、`false` も送る。`opensInNewWindow` の書き方に倣うと、`--no-changed-only` が届かない。

`requiresPaths` は変更しなくてよい。`self != CLIOpenOptions()` で判定しており、パス無しの指定と `--check` / `--bookmark` との併用は自動で弾かれる。`hasDocumentOnlyOptions` には加えない。フォルダーの窓にも効くためである。

## 単純化

今の `ViewerDisplayOptionsApplier` は、並び順と不可視ファイルを別々に当て、一覧を最大 2 回取り直す。3 つ目の分岐を足さず、次の形にまとめる。

```swift
let sidebar = overrides.sidebar
if sidebar != .none {
    controller.fileListModel.display.applyCLIOverride(sidebar)
    controller.sidebar.refreshFileList()
}
```

`applyCLIOverride(_:)` は `SidebarDisplayOverrides` を受け取り、`applied(to:)` の結果を 4 値へ代入する。新しい窓と同じ値を同じ関数で混ぜるので、`CLIDisplayOverrides.sidebar` に足した値は両方の窓へ届く。

変わる振る舞いが 1 つある。今の `--hidden-files` は窓の値と同じなら一覧を取り直さない。まとめた後は同じ値でも 1 回取り直す。`--sort` は今もそうしている。変更のみの指定では開き直すと git の状態も新しくなる。

CLI は `layoutMode` を渡さない。表示形式の切り替えには `SidebarLayoutTransition` の前後処理が要る。そのため、CLI から指定できるようにするときは、この経路に載せるだけでは足りない。`applyCLIOverride` のコメントに書く。

## 既存の窓に当てたとき

`--hidden-files` と同じ `refreshFileList()` で足りる。絞り込みがオンなら、`SidebarListingCoordinator.performListing` が一覧と git の状態を同じタスクで取り、一緒に反映する（コード参照）。

使い捨ての複製で実 git リポジトリを使って確かめた（実測）。窓を開いた後に 2 つ目のファイルを変更し、絞り込みをオンにして `refreshFileList()` を呼んだ。

| 時点 | 一覧 | 一覧の取得回数 |
|---|---|---|
| 適用前 | 全 2 件 | 1 |
| 値を変えた直後 | 前の状態で変更のある 1 件 | 1 |
| 取り直しの後 | 新しい変更を含む 2 件 | 2 |

- GUI のトグルは git の状態だけを取り直す。CLI は一覧も取り直すが、差は一覧の取得 1 回だけである。
- `--no-changed-only` でも git の状態を取り直す。GUI のオフでは省いているが、CLI は 1 つの窓に 1 回だけなので分岐を足さない。
- ツリー表示では、一覧が届いたときの `applyRows` が `revealChangedFolders()` を呼ぶ。変更を含むフォルダーが開くことはテストで固定する。
- `--compare` は一覧の取り直しより先に当たる。今の順序を保ち、テストで固定する。

## 絞り込まれない場合の扱い

TASK-540 は「指定したのに効かない」を理由に取りやめた。該当する場合と扱いを次のとおり決める。

| 場合 | 窓の表示 | 利用者への知らせ |
|---|---|---|
| git 管理外 | 全件 | CLI の警告 |
| git はあるが befold で扱えない | 全件 | なし |
| git の状態の取得に失敗 | 全件 | なし |
| `.git` ファイルが bare を指すフォルダーの直下 | 全件 | なし |
| 本体が一度開いたフォルダーを起動中に `git init` | 全件 | なし |
| 起動中の本体が旧版 | 保存値のまま | なし |
| 変更が 0 件 | 空の一覧 | 空状態の文言 |
| サイドバーが閉じている | 開くと絞り込み済み | なし |

知らせが無い場合は、起きる条件が限られるので許容する。

窓の値は git 管理外でもオンのまま残す。その窓でリポジトリの中へ移ると、絞り込みが始まる。`--diff` と同じく、CLI は窓の値を立て、効くかどうかは窓が決める（文書参照: TASK-941）。

### git 管理外

GUI の今の挙動は全件表示である。ヘッダーのボタンは出ず、メニュー項目は無効になる（実測: `SidebarChangedFilesOnlyIntegrationTests.changedFilesOnlyDegradesOutsideRepository`、`SidebarDisplayMenuStateTests`）。複製した窓でも、値はオン、一覧は全件、`canFilterChangedFiles` は false だった（実測）。

アプリから CLI へ理由を返す仕組みは無い。ACK が運ぶのは `requestID` だけで、窓を開く前に返る（コード参照: `CLIRequestWire`、文書参照: `docs/dev/cli-launch.md`）。CLI は libgit2 にもリンクしない（コード参照: `Package.swift`）。

そこで、CLI が自分で調べて警告する。フォルダー、またはファイルの親フォルダーから上へ `.git` を探し、見つからないパスが 1 つでもあれば次の 1 行を出す。出す場所は文書向けの指定の警告（TASK-930.8）と同じ `CLIAppLauncher.run` である。

```text
warning: --changed-only needs a Git repository; all files are shown for paths outside one.
```

- `.git` はディレクトリとファイルの両方を認める。worktree では `.git` がファイルになる。
- 親フォルダーを取ってから、シンボリックリンクを解決する。逆の順だと、リポジトリ内にある外向きリンクのファイルで誤って警告する。
- `--no-changed-only` では警告しない。
- 判定は警告にだけ使い、送る値は変えない。本体の判定と食い違っても、窓の表示には影響しない。

この判定は近似である。壊れたリポジトリや befold が扱えない形式では警告は出ない。`.git` を持たないベアリポジトリでは本体の判定と食い違いうる。

### 変更が 0 件

サイドバーも本文の一覧も「変更されたファイルはありません」と解除方法を示す（コード参照: `SidebarEmptyState`、`FolderListingView`）。git 管理外とは区別される（実測: `SidebarChangedFilesOnlyIntegrationTests.filterAppliesInCleanRepository`）。新しい文言は要らない。

「変更」は窓の比較基準に対する差である。既定は親ブランチなので、ブランチでコミット済みの変更も残る。未コミットの変更だけなら `--compare head` を併用する。単独で併用できるのはフォルダーだけを開くときで、ファイルでは `--diff` も要る。このパースの規則は変えない。

## `--compare` 併用時の不具合

新しい窓は最初の一覧取得を始めた後に `--compare` を当てる。最初の git の結果は比較基準が違うため捨てられ、一覧だけが先に出る。

`.head` の取得を 500 ミリ秒遅らせた複製で確かめた（実測）。`--compare head` では一覧が届いた時点で全 2 件が見え、取得が済むと 1 件になった。`--compare` 無しでは最初から 1 件だった。遅延を入れない実機で見えるかは未確認である。

直し方は `ViewerStore` を作った直後に比較基準を代入することである。行番号の上書きとまとめて `CLIDisplayOverrides.seed(_:)` に置き、窓の `init` からは 1 行で呼ぶ。後の `setComparisonTarget` は同じ値なので何もせず、最初の取得が正しい基準を使う。複製にこの 1 行を足すと、一覧が届いた時点で 1 件になり、関連する 45 件のテストも通った（実測）。

`ViewerStore.comparisonTarget` のコメントは、書き込み口を `setComparisonTarget` だけとしている。窓の生成時の代入を例外として書き足す。

## 互換

| 組み合わせ | 結果 |
|---|---|
| 旧 CLI と新しい本体 | キーが無く nil。窓の値を変えない |
| 新しい CLI と旧本体 | 未知のキーは無視され、保存値のまま開く |

CLI の実体はアプリの中にあり、`/usr/local/bin/befold` はそこへの symlink である。版がずれるのは、更新前の本体が起動したままの間に限られる。`--diff` を足したときと同じ扱いとして許容する（文書参照: `docs/dev/cli-launch.md`）。

## 保存値を書き換えない担保

`applyCLIOverride` は窓のライブ値だけを変える。保存値へ書くのは `SidebarListingCoordinator.applyDisplayChange` で、利用者が変えたキーだけを記録する（コード参照: `SidebarDisplayRecorder`）。そのため、CLI で絞り込んだ窓で不可視ファイルを切り替えても、絞り込みの値は保存されない。

CLI で絞り込んだ窓から後で開く窓やタブは、保存値から始まる。`SidebarDisplayOverrides` を本番で作るのは `CLIDisplayOverrides.sidebar` だけで、起点の窓からの引き継ぎには使われていない（コード参照）。`native-app-design.md` とコードコメントは引き継ぎにも使うと書いており、実装と合わない。文書の行は今回更新するので、あわせて直す。

## 足し忘れで落ちる仕組み

- 全オプションを指定した値に nil が無いことを `Mirror` で確かめ、その値をワイヤで往復させる。判定は `displayStyle == .optional` かつ `children` が空であること。`opensInNewWindow` は Optional でないので別に確かめる。
- 全オプションから作った `CLIDisplayOverrides` にも nil が無いことを同じ方法で確かめる。
- 新しい窓と既存の窓を、それぞれ期待値のリテラルと比べる。互いに比べるだけだと、写し忘れても両方が保存値のままで一致する。
- 今ある `optionFieldsAreEnumeratedExhaustively` に新しいフィールドを足す。

## 先に書くテスト

| テスト | 確かめること |
|---|---|
| `BefoldCLICommandTests` | 2 つのフラグの変換と同時指定のエラー |
| `BefoldCLIOptionValidationTests` | パス必須とフィールドの一覧 |
| `CLIRequestWireTests` | 全フィールドと `false` の往復、旧 JSON は nil |
| `ChangedOnlyWarningIntegrationTests`（新設） | 警告の有無と終了コード 0 |
| `ViewerWindowManagerDisplayOverridesTests` | 新旧の窓がそれぞれ期待値になる |
| `ViewerDisplayOptionsApplierTests` | 未指定なら変えず、一覧の取得は 1 回 |
| `SidebarCLIOverrideRecordingTests` | 絞り込みの値が保存されない |
| `ChangedOnlyFolderWindowIntegrationTests`（新設） | フォルダーの新旧の窓が実 git で絞られる |
| 同上 | git 管理外では全件が残る |
| 同上 | ツリー表示の既存の窓で変更フォルダーが開く |
| `CLIComparisonTargetOrderTests`（新設） | git の状態を指定の基準でだけ取る |

警告のテストにはリポジトリ直下、下位フォルダー、`.git` がファイルの worktree、シンボリックリンク（リポジトリへ入る・外へ出る）、管理外を含める。

## 型グループの行数

閾値は本番コードで 350 行である（コード参照: `scripts/check-type-group-size.sh`）。追加後は見積もりを示す。

| 型グループ | 現在 | 追加後 |
|---|---|---|
| `CLIOpenOptions` | 151 | 約 160 |
| `OpenCLIOptions` | 159 | 約 182 |
| `CLIAppLauncher` | 138 | 約 165 |
| `CLIDisplayOverrides` | 37 | 約 41 |
| `ViewerDisplayOptionsApplier` | 48 | 約 43 |
| `SidebarDisplayState` | 67 | 約 70 |
| `ViewerWindowController` | 904 | 903 |

プロトコル準拠と注入クロージャは増えない。stored property は値型の 2 つに 1 つずつ増え、どちらも既存の関心に属する。

## 更新する文書

- `README.md` と `README.ja.md`: オプションの列挙と、git 管理外・比較基準の説明
- `site/src/views/feature-sections.ts`: 「ターミナルから」の日英
- `docs/dev/cli-launch.md`: フィールドの列挙、警告、互換
- `docs/dev/viewer-ui.md`: フォルダーの窓に効くオプションの列挙
- 同じ文書の「表示 4 値」: CLI も `applyDisplayChange` を通るという記述が実装と違うので直す
- `docs/dev/native-app-design.md`: `CLIDisplayOverrides`、`SidebarDisplayOverrides`、`SidebarDisplayState` の行
- `docs/adr/0002-presentation-state-and-capabilities.md`: CLI のオプションを挙げた箇所
- `scripts/type-group-exceptions.txt`: 上限を 903 へ下げ、理由を足す

## 設計レビューの観点との対応

`/review-design` の項目に沿って自分で点検した。レビュー担当の指摘 7 件はすべて採用し、この文書へ反映した。

| 項目 | 結果 |
|---|---|
| 1 判定の真実の源 | 窓は今の判定を使う。CLI の近似は警告専用 |
| 2 既存の不変条件 | 一覧と git の同時反映を保つ。比較基準の競合を直す |
| 3 消費経路の列挙 | 5 分岐が 2 か所に集まる |
| 4 新しい状態の表示 | 0 件は既存の文言、管理外は警告 |
| 5 順序の変化 | 比較基準の代入だけが早まる |
| 6 高頻度経路 | 該当なし。CLI の要求ごとに 1 回だけ動く |
| 7 測るものの一致 | 窓の絞り込みは実 git で確かめる |
| 8 非同期の世代管理 | 今の世代番号と比較基準の照合を使う |
| 9 粒度の担保 | 窓ごとの値。保存値のテストで守る |
| 10 行数と責務 | 上の表のとおり |

## 実測の条件と未確認の点

- 今のコードで関連テスト 78 件が通った。内訳は本体 62 件と CLI 16 件である。
- 複製での実測は作業ツリーの外へ写したパッケージで行った。SwiftLint プラグインは複製でだけ外した。作業ツリーのコードは変えていない。
- 既存の窓の実測は `apply(.toggleChangedFilesOnly)` で値を変えて代用した。新しい `applyCLIOverride` は実装時のテストで確かめる。
- 実機での見え方は未確認である。未起動からの起動、起動済み、フォルダーの窓の再利用を動作確認で見る。
- libgit2 1.9.2 も探す前に実パスへ直す（レビュー担当がソースで確認）。
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
設計を Implementation Plan に記録した(コード未変更)。befold-reviewer の設計レビューと、指揮者の判断 3 点(git 管理外の警告、--compare 併用時の不具合を含めるか、動画のツリー表示)が済めば実装に着手できる。

## 実装（2026-12-26）
方針: Implementation Plan のとおり。新しい状態は作らず、窓のライブ値 showChangedFilesOnly だけを変える。既存の窓への適用は、並び順・不可視・変更のみを 1 回の代入と 1 回の一覧取得へまとめた。

設計から変えた点:
- 比較基準を CLIDisplayOverrides.seed(_:) で先に入れたため、文書無しの窓の applyCLIDisplay が空振りになった。beginInitialPresentation から消した（responsibility-reviewer の Low 1）
- CLIAppLauncher の警告 2 種を warnings(paths:options:) へまとめた（run の行数と複雑度で swiftlint の新規警告が出たため）
- SidebarDisplayState.applyCLIOverride は変わらない値へ代入しない。手元（Xcode 27.3）では比較を外してもテストが落ちず、同値の代入は通知されなかった。CI は 26.6 で同じとは確かめられないため残した

AC の証拠:
- #2: ChangedOnlyFolderWindowIntegrationTests.existingWindowFollowsBothFlags / existingTreeWindowRevealsChangedFolders、ViewerWindowManagerDisplayOverridesTests（新旧の窓を期待値のリテラルと比較し、保存値が初期値のままであること）、SidebarCLIOverrideRecordingTests.changedOnlyIsNotRecorded
- #3: 全件を表示し CLI が警告、終了コード 0。outsideRepositoryShowsEverything と ChangedOnlyWarningIntegrationTests
- #4: BefoldCLICommandTests.invalidArgumentsThrow
- #5: README.md / README.ja.md / site/src/views/feature-sections.ts / docs/dev/cli-launch.md / viewer-ui.md（native-app-design.md と ADR 0002 も更新）
- #6: 設計レビューの指摘 7 件をすべて採用し、Implementation Plan へ反映
- #1: 未チェック。新しい窓が実 git で絞られることは newWindowShowsOnlyChanges で確かめたが、実機の確認が残る

検証:
- 実装前に落ちることを確認（本体 33 件中 11 issues、CLI 59 件中 12 issues。落ちたのは新しいテストと拡張したテスト）
- 修正を戻す変異 9 種（sidebar と init(_:) の写し忘れ、seed の比較基準、取り直し無し、比較基準の順序、encode / decode の書き忘れ、symlink の解決順・解決無し）は、どれもテストが落ちた
- befoldTests 2164 件（既知の issue 1 件は BlockingGateTests が意図して記録するもの）/ befoldWebKitTests 9 件 / befoldPDFTests 92 件 / befoldCLITests 85 件が通過。xcodebuild 成功
- swiftlint の新規警告ゼロ（ViewerWindowController の init が 48 → 47 行）。swiftformat 0 件。型グループ 904 → 903 行で上限も 903 へ下げた
- site: lint / format:check / typecheck / test（443 件）通過
- responsibility-reviewer: High / Medium なし。Low 2（警告の別ファイル化）は 3 つ目の警告を足すときでよいとの判断で見送り

差分レビュー（7de4001b、2026-12-26）: コードとテストに不具合なし。軽微 2 件（cli-launch.md の旧本体の説明、applyCLIDisplay のコメント）と任意 2 件（README・サイト・CLI ヘルプに「変更のあるファイルを含むフォルダー」を明記、ChangedOnlyWarningIntegrationTests に testTimeLimit）を修正した。

## 実機確認（2026-12-26、befold-verifier、7de4001b の Debug ビルド）
不合格 0 件。7de4001b より後に変えた製品コードは、コメントと CLI ヘルプの文言だけ。
- 合格: 未起動・起動済み × リスト・ツリーでの絞り込み（AC #1）、開いている窓での on / off（窓は増えない）、--compare head 併用の最終状態、git 管理外（警告 1 行・終了コード 0・全件）、ファイルを渡したとき、ツリーで変更フォルダーが開くこと、別の窓と保存値への影響なし、変更 0 件の文言、--diff --compare / --sort / --hidden-files の回帰、同時指定のエラー（64）と --help
- 確認できず: --compare 併用で全件が一瞬出ないこと。録画では修正前の版でも全件が写らず、見分けられなかった。根拠は自動テスト
- 見ていない: ダーク表示と日本語表示（新しい画面や文言は足していない）

比較基準の順序の変異試験: 修正前の順序（seed で入れず、init の後の applyCLIDisplay で当てる）へ戻すと、CLIComparisonTargetOrderTests の「新しい窓は、最初から指定の基準で 1 回だけ取る」が落ちた。取得した基準は [.parentBranch, .head]（期待は [.head]）。

最終状態の検査: befoldTests 2164 件 / befoldWebKitTests 9 件 / befoldPDFTests 92 件 / befoldCLITests 85 件が通過、xcodebuild 成功。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
befold --changed-only / --no-changed-only を追加した。サイドバーを、変更のあるファイルとそれを含むフォルダーだけに絞って開く。新しい窓にも開いている窓にも効き、保存値は変えない。git 管理外では全件を表示し、CLI が標準エラーへ警告する（終了コード 0）。

あわせて、新しい窓で --compare を併用すると絞り込む前の全件が見えうる不具合を、比較基準を最初の一覧取得より先に入れる形（CLIDisplayOverrides.seed）で直した。この修正の根拠は自動テストで、実機では修正前後の差を見分けられなかった。

README の日英、配布サイト、docs/dev、ADR 0002 を更新した。
<!-- SECTION:FINAL_SUMMARY:END -->
