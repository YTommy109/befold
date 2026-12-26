---
updated_date: '2026-12-26T11:19:04Z'
date: '2026-08-23T16:28:00Z'
id: decision-12
title: 定義ジャンプの検出は行の正規表現で行い、コメント・文字列の除外は highlight.js の字句状態に任せる
status: accepted
---
## Context
<!-- SECTION:CONTEXT:BEGIN -->
本文は ADR に置く（docs/adr/0015-definition-jump-detection.md）。
<!-- SECTION:CONTEXT:END -->
## Decision
<!-- SECTION:DECISION:BEGIN -->
「この行は定義か」は言語別の行テキスト正規表現で決め、「その行は本当にコードか」は highlight.js の .hljs-comment / .hljs-string のスパンで決める。hljs-title などのクラスは定義の判定に使わない。正規表現は 1 言語につき 1 本にまとめる。対応言語の集合は JS の FUNCTION_JUMP_LANGUAGES と Swift の FunctionJumpLanguages.supported に置き、ずれは ViewerFunctionJumpLanguageContractTests が落とす。
<!-- SECTION:DECISION:END -->
## Consequences
<!-- SECTION:CONSEQUENCES:BEGIN -->
言語の追加は正規表現 1 本と 2 か所の言語名で済み、コメント・文字列の規則は書かない。highlight.js の出力の形に依存するので、テストは実際の出力で検証する。
<!-- SECTION:CONSEQUENCES:END -->

## Alternatives

<!-- SECTION:ALTERNATIVES:BEGIN -->
highlight.js のクラスで定義を拾う / コメントと文字列の範囲を自前で追う（ADR に理由）
<!-- SECTION:ALTERNATIVES:END -->

