---
id: TASK-937
title: README.md を現状の機能・配布経路に合わせて見直す
status: Done
assignee:
  - '@claude'
created_date: '2026-12-06T06:02:13Z'
updated_date: '2026-12-06T06:41:28Z'
labels:
  - docs
dependencies:
  - TASK-936
references:
  - README.md
priority: medium
type: docs
ordinal: 864000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
README は GitHub で最初に読まれる文書だが、機能の追加（差分表示・比較基準の切り替え・PDF・QuickLook など）や配布経路の移行（GitHub Releases から befold.degino.com へ。ADR decision-7）に合わせて全体を見直していない。ユーザーから「現状に合わせて見直したい」と要望があった（2026-12-06）。CLI の記載は TASK-936（CLI のオプション見直し）の結果に合わせるため、それに依存させる。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 README に記載した機能・対応形式・動作要件（macOS 14.2+）・インストール手順が現行の実装・配布経路と一致している
- [x] #2 README の CLI 記載が見直し後のオプションと一致している
- [x] #3 markdownlint-cli2 が通る
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
README の主張を 3 系統（形式・ショートカット / セキュリティ・配布 / 機能の過不足）に分けて実装と照合し、誤りと記載漏れを英日両方で該当箇所だけ直す。全面書き直しはしない（構成・推しどころはサイト側の TASK-939 が扱う）
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
## 照合結果（2026-12-06、コード参照）

誤りとして直したもの:
- befold path/to/dir: フォルダー内のファイルを開く → 一覧の窓を開く（v1.26.2、docs/dev/viewer-ui.md『ディレクトリを開く』）。一覧の窓に効く CLI オプションも明記
- 『通信はアップデート確認だけ』→ 確認とダウンロード。確認はサーバーが記録する（site/src/events.ts insertEvent。IP は保存せず site/src/lib/visitor.ts visitorTokenHash の日替わりハッシュ）
- 『Releases are ... notarized』→ befold.app が対象（.github/workflows/release.yml の notarytool は befold.zip = app。DMG は署名・公証していない）
- コードの拡張子 49 → 50、言語 30+ → 30（FileType.codeExtensionLanguages を数えて実測）
- Release バッジのリンク先を GitHub Releases からサイトの /download へ（ADR 0007。GitHub は旧版の更新用に残しているだけ）
- --compare は『パスがすべてフォルダーなら --diff 不要』

記載漏れを足したもの: .htm / .jpeg / XML（XSLT）、⌘1/⌘2/⌘3 の表示モード、差分の一列/左右（⌘\）と単語単位強調・レンダリング表示での差分、比較基準、QuickLook の対応形式（BefoldQuickLook/Info.plist）、検索オプション、ジャンプ ⇧⌘F、スライドモード、サイドバーのツリー（⌃⌘T）と変更のみ（⌃⌘G）と右クリックメニュー、フォルダーの一覧、ブックマーク編集 ⇧⌘D、⌘T、印刷 ⇧⌘P、数値表示の設定、英日対応・Universal

正しかったもの: セキュリティの WKContentRuleList / HTML の JS 無効 / DOMPurify + CSP / 書き込み経路なし / libgit2 はフックを実行しない / 本体は非サンドボックス・QuickLook はサンドボックス / Ed25519、macOS 14.2+、DMG 配布、謝辞の 8 ライブラリ（THIRD_PARTY_LICENSES.md と一致）、0.2s デバウンス、既存ショートカット

メニュー名の日本語は Localizable.xcstrings の ja 値（比較基準 / スライドモードで開く / ブックマークを編集…）に合わせた。markdownlint-cli2: 0 件

## 裏付けの区分（訂正）

上の照合結果のうち、自分でコード・文書を確かめたのは次のとおり: コードの拡張子数（FileType.codeExtensionLanguages を数えた）、公証の対象（release.yml）、更新の確認とダウンロードの記録（site/src/routes/public.tsx の recordEvent、site/src/events.ts insertEvent、site/src/lib/visitor.ts）、日本語のメニュー名（Localizable.xcstrings）、フォルダーの窓（docs/dev/viewer-ui.md『ディレクトリを開く』、FolderListingView、CHANGELOG #737）、XML の XSL 解決（file-type-display.md『XML（XSLT 変換）』）、QuickLook の対応 UTI（BefoldQuickLook/Info.plist）、スライドの前後キー（SlideKeyAction / native-app-design.md）、ジャンプ（viewer-ui.md）。それ以外（ショートカットの割り当て・セキュリティ機構・謝辞の一致など）はサブエージェント 3 本の報告に依っている。

修正: フォルダーの一覧の窓に効くオプションは列挙をやめ、効かないもの（CLIAppLauncher.documentOnlyOptionsIgnoredWarning と同じ）を書いた。通信の記述は記録項目の列挙をやめた（insertEvent は asOrg・UA 要約・チャネルも記録するため）。ダウンロードも recordEvent を呼ぶので『これらの通信を記録する』とした。

申し送り: サイトにも『通信はアップデート確認だけ』が残る。features.tsx・shared.tsx は TASK-938、landing.tsx は TASK-939 の Acceptance Criteria に追加した。アプリ内の文言（featureOverview.*）には同種の古い記述は無かった（grep）。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
README（英日）の記述を実装と照合し、誤りを直して記載漏れを足した。誤り: フォルダーを開くと一覧の窓になること、通信はアップデートの確認とダウンロードでサーバーが記録すること、公証の対象は befold.app であること、コードは 30 言語・50 拡張子であること、リリースバッジのリンク先（GitHub Releases → サイトの /download）、--compare のフォルダー例外。追記: 表示モード ⌘1〜3、差分（一列/左右・単語単位・レンダリング表示）と比較基準、XML、QuickLook の対応形式、検索オプション、ジャンプ、スライドモード、サイドバーのツリーと変更のみ、ブックマーク編集、印刷、数値表示の設定、英日対応・Universal。全面書き直しはしていない。markdownlint-cli2 0 件。サイトに残る同じ古い記述は TASK-938/939 の AC へ申し送った。
<!-- SECTION:FINAL_SUMMARY:END -->
