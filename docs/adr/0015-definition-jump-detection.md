# ADR 0015: 定義ジャンプの検出は行の正規表現で行い、コメント・文字列の除外は highlight.js の字句状態に任せる

- ステータス: Accepted
- 日付: 2026-08-23（この文書は 2026-12-26 に decision-12 から起こした）
- backlog decision: decision-12
- 関連: TASK-485.4（この決定の実装）、TASK-485.23（JS/TS の短縮記法）、TASK-485.24（対応言語の追加）

<!-- constrained-by ../dev/viewer-ui.md -->

## Context

ソースコード表示で、関数・型の定義行へ前後に移動する機能（定義ジャンプ）を入れる。
ソース表示の表は `tr` で行を区切るが、「この行は定義である」という情報は持たない。

検出には 2 つの判定が要る。

- その行は定義の形をしているか
- その行は本当にコードか。`// func foo() {}` や、複数行文字列の中の `def x():` は定義ではない

### 現状（実測 / 2026-08-23 時点、highlight.js 11.11.1 の common ビルド）

- Swift と Python では `span.hljs-title.function_` が付くのは定義だけだった。
- JavaScript と TypeScript では `foo(1)` や `obj.method(2)` のような呼び出しにも同じクラスが付いた。
- `reflowSpanBalancedLines`（`BefoldApp/viewer-src/code-html.ts`）は、行末で開いたままの
  `<span>` を閉じ、次の行の先頭で開き直す。このため、複数行コメントや複数行文字列の途中の行も、
  自分の `td.line-content` の中に `hljs-comment` / `hljs-string` を持つ。

## Decision

1. 「その行は定義の形か」は、行のテキストに対する言語別の正規表現で決める。
   highlight.js のクラスはこの判定に使わない。
2. 「その行は本当にコードか」は、highlight.js が付けた `.hljs-comment` / `.hljs-string` で決める。
   コメントや文字列の開閉を、ジャンプ側で行をまたいで数えない。
3. 正規表現は 1 言語につき 1 本にまとめる。目印の列挙は全行を走査し、段階読み込みでは
   追記のたびに走るためである。先に行のテキストで候補を絞り、コメントか文字列を含む候補だけ、
   その部分を除いて判定し直す。
4. 対応言語の集合は JS の `FUNCTION_JUMP_LANGUAGES` と Swift の
   `FunctionJumpLanguages.supported` に置く。ずれは `ViewerFunctionJumpLanguageContractTests` が落とす。

JS/TS のメソッド短縮記法（`foo() {`）は、`if (x) {` と行の形が同じである。
この区別も highlight.js のクラスには頼らず、名前の位置に予約語が来ないことを正規表現で求める。

## Consequences

- 言語を足すときは、正規表現を 1 本書き、決定 4 の 2 か所へ言語名を足す。コメントと文字列の規則は書かない。
  最初の対応は swift / python / javascript / typescript で、go / rust / java / kotlin はこの方法で足した。
- 正規表現の書きやすさは言語で違う。Java のメソッドは戻り値の型から始まるので、キーワードを
  手がかりにできない。`型 名前(` の形で拾い、型の位置に来る予約語を除いている。
- 予約語の一覧に漏れがあると、制御構文や呼び出しを定義として拾う。
- highlight.js の出力の形に依存する。`BefoldApp/viewer-test/viewer-main-jump-function.test.ts` は、
  手書きの HTML ではなく `main.render()` を通した実際の出力で検証する。
- highlight.js が構文を正しく解釈できないファイルでは、コメントや文字列の中の行を拾うことがある。
  その場合は色分けも崩れるので、利用者は表示の異常に気づける。

## Alternatives

- highlight.js のクラス（`span.hljs-title.function_` / `.class_`）で定義を拾う:
  JS/TS では呼び出しと定義を区別できない。同じクラスの意味が言語によって変わる判定を、
  共通の経路に置くことになる。
- コメントと文字列の範囲を自前で追う: Markdown のソース表示の見出し検出は、コードブロックの開閉を
  上の行から順に追っている。これをプログラミング言語へ広げると、ブロックコメント・生文字列・
  ヒアドキュメント・テンプレートリテラルの規則を言語ごとに持つことになる。
  highlight.js が済ませた字句解析を、もう一度書くことになる。
