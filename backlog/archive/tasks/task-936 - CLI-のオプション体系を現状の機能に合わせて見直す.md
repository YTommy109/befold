---
id: TASK-936
title: CLI のオプション体系を現状の機能に合わせて見直す
status: Done
assignee:
  - '@claude'
created_date: '2026-12-06T06:02:10Z'
updated_date: '2026-12-06T06:15:05Z'
labels:
  - cli
dependencies: []
references:
  - docs/dev/cli-launch.md
  - BefoldApp/BefoldCLI
priority: medium
type: task
ordinal: 863000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
CLI のオプションは機能を足すたびに追加されてきた（直近では #736 で --diff / --compare / --line / --new-window を追加）。個々のフラグの実装と文書は一致しているが、名前・組み合わせ・既定値が全体として今の機能構成に合っているかは見直していない。ユーザーから「現状に合わせて見直したい」と要望があった（2026-12-06）。どこが不自然かはまだ特定していないため、棚卸しから始める。README とサイトの CLI 記載はこのタスクの結果を前提にするので、そちらより先に済ませる。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 現行の全サブコマンド・オプションを一覧にし、それぞれ見直しの要否（残す / 改名 / 統合 / 廃止）を理由つきで Notes に記録している
- [x] #2 改名・廃止するオプションについて、既存の呼び出し（スキル・スクリプト・利用者の手癖）との互換の扱いを決めている
- [x] #3 見直し後の befold --help と docs/dev/cli-launch.md が実装と一致している
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
1. 棚卸し: befold --help（ビルド済み befold-cli）の全 16 オプションを、GUI 側の適用規則（ViewerDisplayOptionsApplier）・用語（Localizable.xcstrings のキー）・呼び出し元（README / サイト / befold-review スキル）と突き合わせる
2. --hidden-files / --no-hidden-files を --sort と同じ「パス必須の窓単位の上書き」に揃える: CLIOpenOptions.requiresPaths の例外を外し、DocumentOpener.openPaths のパス無し分岐を撤去する（TASK-480.3 以降、アプリ全体設定ではなくなっているため）
3. help の abstract（Mermaid/Markdown viewer）を現行機能に合わせ、--compare の help から重複した値の列挙を外し、パス必須エラーの文言をフラグ列挙なし（ドリフト源）にする
4. テスト: --hidden-files をパス必須フラグの表へ移す（パス無し・--check/--bookmark 併用で 64 になる）
5. docs/dev/cli-launch.md と README.md / README.ja.md の『アプリ全体設定』記述、cli-launch.md の古い記述（@main / CLIOpenOptions の所属 / CLIAppLauncher.run）を実装に合わせる
6. 棚卸し結果と互換の判断を Notes に記録する

設計レビュー（/review-design）: (1) requiresPaths = self != CLIOpenOptions() は『何か指定したか』の判定で、既定値が全項目未指定と一致するので中身の形による誤判定は無い (2) CLIAppLauncher の『paths 空かつ options 既定なら activate のみ』は、validate 後は options 非既定 ⇒ paths 非空になるため矛盾しない。旧 CLI がパス無し hidden-files を送った場合（更新途中の版ずれのみ）は openSequentially の空ガードで無言 no-op になるが、許容する (3) requiresPaths の利用者は validate() のみ。兄弟判定 hasDocumentOnlyOptions はフォルダー向け警告用で hidden-files を含まないまま正しい (4) 新しい状態は利用者向けエラーだけで、文言を更新する (5)-(8) 非同期・キャッシュ・高頻度経路に触れない (9) 担保: hidden-files をパス必須フラグの表へ入れる。パス無し・--check/--bookmark 併用の両テストで落ちる (10) 削除のみで行数・責務は増えない
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
## 棚卸し（2026-12-06、befold-cli --help の実出力。-h/--help・--version を除く 15 項目）

裏付け: 用語は befold/Resources/Localizable.xcstrings のキー（toolbar.mode.source / preview / diff、toolbar.mode.diff.target.parentBranch / defaultBranch / head、sidebar.sortOrder.foldersFirst / alphabetical、menu.view.showHiddenFiles、menu.view.toggleSidebar）と一致。適用規則は ViewerDisplayOptionsApplier。

| オプション | 判断 | 理由 |
|---|---|---|
| --check | 残す | GUI を起動しない判定。ViewerLoadPipeline へ委譲済み |
| --bookmark | 残す | GUI 起動中は転送、未起動なら直書き。経路は妥当 |
| --source / --preview / --diff | 残す | GUI の 3 モードと 1 対 1。排他は EnumerableFlag で構造的に保証 |
| --compare | 残す（help だけ直す） | 値は GUI の比較基準 3 つと一致。help に手書きの値列挙と ArgumentParser の (values:) が二重に出ていたので手書き側を削除 |
| --line | 残す | ソース表示専用。path:LINE を採らない理由は cli-launch.md に記載済み |
| --line-numbers / --no-line-numbers | 残す | 窓単位の上書き |
| --sidebar / --no-sidebar | 残す | 窓単位の上書き。文書・フォルダー窓の両方に効く |
| --sort | 残す | 窓単位の上書き。値は GUI と一致 |
| --hidden-files / --no-hidden-files | **パス必須へ変更** | TASK-480.3 で窓単位の上書きになったのに、CLI だけが『アプリ全体設定』としてパス無しを許していた。コード参照: パス無しでは前面の文書窓にしか効かない（ActiveViewerProvider.fromMainWindow は ViewerWindowController しか返さないので、フォルダー一覧窓だけなら無言 no-op。GUI 実機では未確認）。実測: --check --hidden-files a.md は黙って exit 0 だった |
| --new-window | 残す | 開き方の指定 |
| --version / -h | 残す | ArgumentParser 標準 |
| abstract | 改める | 『Mermaid/Markdown viewer.』は現行の対応形式に合っていない |

改名・統合はなし。名前と値が GUI の用語と揃っており、改名は互換の負担だけを生むため。

GUI にあって CLI に無い機能（スライドモードで開く・新規タブで開く・ツリー表示・変更ファイルのみ・差分の左右表示）は追加候補として記録するに留める。要望が無く、本タスクの範囲（既存オプションの見直し）外のため。

## 互換の扱い（AC #2）

- 廃止・改名するオプションはなし。変わるのは --hidden-files / --no-hidden-files を**パス無し**、または --check / --bookmark と組み合わせた呼び出しだけで、exit 64 と理由つきのエラーになる。黙って無視するより、適用先が無いことを伝えるほうを選んだ（他の表示オプションと同じ規則）
- 既存の呼び出し元: befold-review スキルは befold <paths> と -- しか使わない。scripts / サイトに該当の呼び出しは無い（grep で確認）。README の『アプリ全体設定なのでパス無しで使える』の 1 文は本タスクで削除した
- 版ずれ: 更新途中の旧 CLI がパス無しの hidden-files を送った場合、本体の DocumentOpener.openPaths は何もしない（空パスは openSequentially のガードで落ちる）。一時的な組み合わせに限られるため許容する

## 検証

- swift test --filter befoldCLITests: 83 件成功
- swift test --filter 'DocumentOpener|SessionRestorer|CLIRequest|DisplayOptions': 33 + 26 件成功
- 実バイナリ: befold --hidden-files → 64、--check --hidden-files a.md → 64、--bookmark --no-hidden-files a.md → 64、--check a.md → 0
- swiftformat --lint / swiftlint（変更ファイル）/ markdownlint-cli2: 0 件
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
CLI の全 15 オプション（-h/--help・--version を除く）を GUI の用語・適用規則と突き合わせて棚卸しした（表は Notes）。改名・統合・廃止はなし。--hidden-files / --no-hidden-files だけが、TASK-480.3 で窓単位の上書きになった後もアプリ全体設定扱いでパス無しを許しており、パス無しでは前面の文書窓にしか効かず、--check との併用は黙って捨てられていた。そのため他の表示オプションと同じくパス必須にした（requiresPaths = 何か指定したか、DocumentOpener のパス無し分岐を撤去）。あわせて help の abstract を現行の対応形式に改め、--compare の値の二重表記と、フラグを列挙していたエラー文（ドリフト源）を簡素化した。cli-launch.md の古い記述（@main・CLIOpenOptions の所属・パス無し hidden-files）と README の該当 1 文も直した。検証: swift test --skip PDF 2039 件 + CLI 83 件成功、実バイナリでパス無し・--check 併用が 64 になることを確認。互換: パス無しの --hidden-files は exit 64 になる（呼び出し元はスキル・スクリプト・サイトに無し）。
<!-- SECTION:FINAL_SUMMARY:END -->
