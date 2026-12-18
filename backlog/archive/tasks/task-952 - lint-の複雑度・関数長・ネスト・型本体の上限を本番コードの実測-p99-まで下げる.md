---
id: TASK-952
title: lint の複雑度・関数長・ネスト・型本体の上限を本番コードの実測 p99 まで下げる
status: Done
assignee:
  - '@claude'
created_date: '2026-12-12T01:41:48Z'
updated_date: '2026-12-12T01:47:40Z'
labels:
  - lint
dependencies: []
priority: medium
type: chore
ordinal: 871000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
複雑度と関数・型の大きさの上限が、実際のコードよりかなり緩い。SwiftLint の warning は CI を落とさないため、実際に効いているのは error の値（複雑度 20・関数長 100）だけで、FuzzyMatcher.swift は複雑度 15・関数長 72 行で warning を出したまま放置されていた。2026-12-12 の実測（SwiftLint 0.65.0 / oxlint、依存パッケージを除く本番コード）では、Swift の複雑度 p99 は 10・最大 15、関数長 p99 は 35・最大 72、型本体の最大は 232。TS は複雑度の最大 20、関数行数の最大 148、ネストの最大 4。上限を p99 付近まで下げ、超過している数件を直して回帰を止める。テストコードの上限は据え置く。ファイル行数は別タスク（窓クラスの統合と一緒に行う）。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 SwiftLint の cyclomatic_complexity が warning 8 / error 10、function_body_length が warning 40 / error 60、type_body_length が warning 200 / error 250 になっている
- [x] #2 本番コードの oxlint の complexity が 15、max-lines-per-function が 100、max-depth が 3 になっている（テストの上限は従来どおり）
- [x] #3 BefoldApp と site の npm run lint、swift build がこの上限で通り、本番コードの SwiftLint の error が 0 件
- [x] #4 上限を超えていた関数の分割で振る舞いが変わっていないことを既存のテスト（swift test の該当分・npm test）で確かめている
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
1. BefoldApp/.swiftlint.yml の複雑度・関数長・型本体を下げ、befoldTests / befoldCLITests に従来値の入れ子設定を置く
2. ルートの .oxlintrc.json の complexity 15・max-lines-per-function 100・max-depth 3 に下げ、各面のテスト override で complexity 20・max-depth 4 に戻す
3. 超過していた本番コードを分割する（Swift: FuzzyMatcher 1 関数 / viewer-src 8 件 / site 7 件）
4. swift build（ビルドツールプラグインが入れ子設定を読むことの確認を含む）・npm run lint・npm test・該当する swift test で検証する
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
検証（2026-12-12）:
- SwiftLint（本番 + 入れ子設定のテスト）: error 0 件、上限に関する warning 11 件（warning は CI を落とさない）
- swift build --build-tests: exit 0
- BefoldApp / site: npm run lint・format:check が exit 0
- viewer: npm test 29 suites / 822 tests 通過、typecheck:viewer 通過、viewer-bundle.js 再生成済み
- site: npm test 18 files / 440 tests 通過、typecheck 通過。分割したビュー 5 ページの出力 HTML が変更前後でバイト一致
- FuzzyMatcher: swift test --filter FuzzyMatcherTests 13 件通過。既存テストはスコアの絶対値を見ていないため、変更前後の実装を並べてランダム入力 30 万件で score と matchedIndices を照合し、不一致 0 件

判断:
- テストの上限は befoldTests / befoldCLITests の入れ子 .swiftlint.yml で従来値に戻した。SwiftLint のビルドツールプラグインは --config を渡さず、ファイル位置から設定を探すので入れ子が効く
- XcodeGen は入れ子の .swiftlint.yml をテストバンドルのリソースに取り込むため、project.yml の sources で除外した
- oxlint の complexity / max-depth は、テストの override で従来値（20 / 4）に戻した
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
複雑度・関数長・ネスト・型本体の上限を、本番コードの実測 p99 付近まで下げた。SwiftLint は error を複雑度 10・関数長 60・型本体 250 に、oxlint は complexity 15・関数行数 100・max-depth 3 にした。テストの上限は従来値のまま。超過していた本番コード 16 件（Swift 1・viewer-src 8・site 7）は、振る舞いを変えずに分割した。ファイル行数の引き下げは TASK-953 で行う。
<!-- SECTION:FINAL_SUMMARY:END -->
