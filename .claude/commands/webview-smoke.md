# /webview-smoke — WKWebView スモークテスト

CSP や `viewer.html` を触ったときの回帰を `scripts/webview-smoke.swift` で確かめる
（`befoldWebKitTests` の自動テストとは別に回す）。実アプリと同じ
`loadFileURL(allowingReadAccessTo:)` 経路で viewer.html を読み込み、GUI を
目視せずに以下を検証する。

## 実行

```bash
swift scripts/webview-smoke.swift
```

検証項目（正は `scripts/webview-smoke.swift` の各 check 関数）:

1. CSP 下で viewer-bundle.js がロードされ、公開関数がグローバルへ載る
2. `.mmd` が mermaid で SVG 描画される（遅延ロードが働く）
3. `.md` が markdown-it + DOMPurify で描画される（data: URI 画像、非 ASCII を含む長い文書を含む）
4. ソース表示が highlight.js でハイライトされる
5. 法令標準 XML が内蔵スタイルシートで XSLT 変換される
6. 外部画像が取得されず代替表示へ置き換わる（遮断は viewer 側の `replaceRemoteImages()` と
   ネイティブ側の `RemoteLoadBlocker`。file:// 読み込みでは CSP の `img-src` は効かない）
7. Markdown 内の data: iframe が DOMPurify または CSP でブロックされる
8. 印刷・PDF 保存で全文が出る
9. CSV（大きいものを含む）と Markdown の差分表示が描画される

markdown-it / highlight.js / DOMPurify はバンドル同梱でグローバルに出ないため、
「読み込めたか」ではなく**描画結果**で確認している（TASK-432.5）。

## 報告

- `PASS: ...` かつ exit 0 なら「✅ WebView スモークテスト通過」と報告する。
- `FAIL: ...` が出たら、どの検証項目で落ちたか（スクリプトロード / 描画 / CSP）を
  そのまま伝える。CSP を変更した直後の失敗なら、`viewer.html` の
  `Content-Security-Policy` メタタグを疑う。
