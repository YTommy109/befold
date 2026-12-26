---
id: TASK-957
title: スクリプトを含む HTML を開いたとき、スクリプトを実行していないことを画面で伝える
status: Done
assignee:
  - '@claude'
created_date: '2026-12-18T06:11:12Z'
updated_date: '2026-12-18T07:01:13Z'
labels: []
dependencies: []
references:
  - BefoldApp/BefoldRenderKit/DirectHTMLModeController.swift
  - README.md
priority: medium
type: feature
ordinal: 903000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
befold は HTML を直接表示するとき、安全のため文書内の JavaScript を実行しない（`DirectHTMLModeController` の `enter`。README にも記載）。画面には何も出ないため、スクリプトで中身を組み立てるページは、理由が分からないまま一部が欠けて見える。きっかけは kura3d の `renders/catalog/index.html`。画像をすべてスクリプトで生成しており、ブラウザでは表示されるのに befold では 1 枚も出ず、befold の不具合に見えた（原因はコードとページの内容から判断したもので、実機では未確認）。スクリプトを実行しない方針は変えない。文書ごとにスクリプトを許可する機能は、セキュリティ面の設計が別に要るため、このタスクの対象外とする。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 スクリプトを含む HTML を直接表示すると、スクリプトを実行していないため表示が欠ける場合があることが画面上で分かる
- [x] #2 スクリプトを含まない HTML と、JSON-LD など実行されないデータ用の script 要素だけを持つ HTML では案内が出ない
- [x] #3 別のファイルやソース表示へ切り替えると案内が消え、ファイルの変更による再読み込みではスクリプトの有無に合わせて案内が更新される
- [x] #4 案内が表示されていても、HTML 内のスクリプトは引き続き実行されない
- [x] #5 案内の文言が日本語と英語で用意され、VoiceOver で読み上げられる
- [x] #6 スクリプトの有無の判定と、案内の表示・非表示の切り替えをテストで検証している
- [x] #7 表示仕様の文書（docs/dev/file-type-display.md または docs/dev/viewer-ui.md）に案内の仕様が書かれている
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
データの流れ: 読み込み（ViewerLoadPipeline、メインアクター外）でスクリプトの有無を判定し、本文と同じ Outcome で ViewerContentState に着地させ、DocumentSurfaceStack が面の下に 1 行の案内を出す。
1. BefoldCore に HTMLScriptDetector を追加する。実行される script 要素（type が無い・空・JavaScript の MIME・module）だけを数え、コメント内と、データ用 script の本文は読み飛ばす
2. Outcome.text の hasDeclaredHTMLCharset: Bool? を HTMLTraits?（charset 宣言の有無・実行される script の有無）に置き換え、ViewerContentState も同じ値を持つ。stored property の数は増えない
3. ViewerContentState.showsScriptsDisabledNotice(isSourceMode:) で、出すかどうかを決める
4. HTMLScriptsDisabledNotice（SwiftUI）を DocumentSurfaceStack の面の下に置く。面の ZStack は作り替えない。レンダラ側へは渡さない
5. 文言（日英）・テスト・表示仕様の文書

設計レビュー（/review-design）:
1 判定の源: 中身の空ではなく script 要素の type で判定する。コメント・JSON-LD の本文・別名の要素（scripted-x）は誤検知の候補なので、ケースごとにテストする
2 不変条件: 面を破棄・再生成しない（TASK-266）。ZStack は常に同じ位置に残し、案内だけを条件付きにする
3 兄弟判断: JS を止める条件は DirectHTMLModeController.shouldEnter にある。全種別×表示モードで一致することをテストする。QuickLook（OneShotRenderer）は窓の UI を持たないので対象外
4 新しい状態の表示: 非対応（rejected）のときは HTMLTraits が nil になり、案内は出ない
5 順序: 本文と同じ applyDisplayState で着地するので、前のファイルの案内は残らない
6 コスト: 走査は読み込み 1 回につき 1 度、メインアクター外。<script を含まなければ即座に終わる
7 測るもの: AC4 は RenderSurfaceDispatchTests が isContentJavaScriptEnabled == false を固定済み
8 世代管理: 本文と同じ世代で置き換わるので、別の非同期状態は無い
9 粒度: 窓ごと（contentState が持つ）。保存する設定は無い
10 行数: ViewerContentState 260、DocumentSurfaceStack 233、ViewerLoadPipeline 244（上限 350）。プロトコル準拠・注入クロージャは増えない
対象外: onclick などの属性だけを持つ HTML、案内を閉じるボタン
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
採用した形: 読み込み時にスクリプトの有無を判定し、HTMLTraits（charset 宣言の有無を統合）として本文と同時に確定させる。stored property と Outcome の引数は増やしていない。レンダラには渡さない。
案内は面に重ねず下に並べた（文書の末尾や画面下に固定された要素を隠さないため）。閉じるボタンは付けていない。
検証: befoldTests 2120 / WebKit 8 / PDF 91 / CLI 82 件が成功。xcodebuild 成功。swiftlint は origin/main との差分なし。判定・着地・表示条件の分岐を 1 つずつ崩し、対応するテストが落ちることを確認した。10MB の走査は最適化ビルドで約 32ms（メインアクター外）。きっかけの kura3d カタログは「スクリプトあり」と判定される。
AC4: コントローラは変更していない。RenderSurfaceDispatchTests が isContentJavaScriptEnabled == false を固定している。案内の条件と shouldEnter の一致は ScriptsDisabledNoticeTests が見る。
AC5: 同じ構成の Label が AXStaticText の 1 要素になることを単体プローブで確認した。現れた瞬間の自動読み上げはしない（既存の状態表示と同じ）。VoiceOver 実機とアプリ実機では未確認（利用者の befold が起動中で、設定を共有するため開発版を起動しなかった）。見た目は面ごとのオフスクリーン描画（ライト）で確認した。
レビュー: responsibility-reviewer は責務の指摘なし。検出器の見落とし（属性値・title の中の <!--、引用符なしの値の中の引用符）は同じタスクで直した。accessibility-reviewer は必須の指摘なし。
残る限界: template の中と nomodule の script も数える。--!> で閉じたコメントの後ろは見落とす。

開発版の実機で、日本語の案内の表示・ダーク表示での読みやすさ・ソース表示への切替で消えることをユーザーが確認した（2026-12-18）。VoiceOver 実機は未確認。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
スクリプトを含む HTML をレンダリング表示すると、スクリプトを実行していないため表示が欠けることがある、という 1 行の案内を面の下に出すようにした。スクリプトを実行しない方針は変えていない。テスト 4 ターゲット・xcodebuild が成功し、swiftlint の差分はない。アプリ実機での表示はユーザーが確認済み。VoiceOver 実機での確認は残っている。
<!-- SECTION:FINAL_SUMMARY:END -->
