---
id: TASK-946.1
title: viewer.html を読み込むたびに現在の設定を送り、生成時の焼き込みとズーム定数の二重定義をなくす
status: Done
assignee: []
created_date: '2026-12-12T08:24:27Z'
updated_date: '2026-12-12T08:38:54Z'
labels:
  - refactor
dependencies: []
references:
  - https://github.com/YTommy109/befold/issues/813
documentation:
  - docs/dev/viewer-rendering-dataflow.md
parent_task_id: TASK-946
priority: medium
type: task
ordinal: 886000
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
WebView の生成時に ViewerWebViewFactory が WKUserScript（atDocumentStart）へ設定値を焼き込んでいる（コードフォント・CSV の数値表示・検索オプション・見出しジャンプのレベル・倍率）。user script は生成時に 1 回追加されるだけなので、直接 HTML モードから戻って viewer.html を読み直すと生成時の値が再注入され、その後に変えた設定が失われる（#813）。読み込み完了時に当て直しているのは倍率だけ。あわせて、ズームの範囲と刻みが ZoomStore と viewer-src/zoom.ts の両方にあり、契約テストで一致を見ているだけになっている。TASK-946 の分割の 1 つ目（AC #2・#4 を担う）。
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [x] #1 viewer.html を読み込み直したとき、その時点のコードフォント・CSV の数値表示・検索オプション・見出しジャンプのレベル・倍率が JS に届く（生成時の値に戻らない）
- [x] #2 可変の設定値は、読み込みのたびにその時点の値で user script を作り直して注入する（生成時の user script を使い回さない）
- [x] #3 ズームの範囲と刻みの情報源が Swift 側の 1 か所になり、JS 側の定数は削除される
- [x] #4 読み込み直しで設定が戻らないことを、修正を戻すと落ちるテストで確かめる
<!-- AC:END -->

## Implementation Plan

<!-- SECTION:PLAN:BEGIN -->
方針: JS は変えず、viewer.html を読み直す直前に、その時点の値で user script を作り直す（removeAllUserScripts → addUserScript）。読み込み後に evaluate で当て直す案は採らない（_mmdInit が atDocumentStart の値を読む順序を崩し、各 _mmdInit* に当て直しの口が要るため）。

1. 新しい型 SurfaceSettingsProjector（BefoldRenderKit、PageZoomProjector と同じ形で renderer が lazy に持つ）に、窓のライブの描画面設定（ViewerWebViewFactory.Options）を置く。surfaceOptions の組み立てもここへ移す。
   - Options.findOptions は FindOptionsPreference（参照）をやめ、値型 ViewerFindBridge.FindOptions にする。生成時は保存値、以後は JS のライブ値。
   - 更新元: BridgeMessageRouter の findOptionsChanged / jumpLevelsChanged（保存値への書き戻しに加えて）、WebViewDocumentRenderer.applyCodeFont / applyCsvNumberFormat（projector 経由で値を更新し、runWhenReady で JS を評価）。倍率は作り直しの時点の pageZoom.desired を使う。
2. RenderSurface に replaceUserScripts(_:) を足す。makeWebView の初回分も同じ口で入れる。
3. reloadViewerHTML で loadViewerHTML の前に replaceUserScripts を呼ぶ。
4. BefoldKit に ZoomLimits（0.5 / 2.0 / 0.25 / 1.0）を置き、ZoomStore の定数はこれを参照。user script window._mmdZoomLimits で JS へ渡し、zoom.ts の数値リテラルを消す。契約テストの一致検査は削除。viewer-test のハーネスは既定値を注入。

設計レビュー（/review-design）:
1 判定の真実の源: 新しい述語は無い。
2 不変条件: 「設定は窓ごとのライブ値・保存値は次の窓の出発点」（ADR 0002）を守る。読み直しは保存値でなく窓のライブ値を使う（検索トグルを保存値から読み直すと、他の窓の変更を拾ってしまうため）。
3 消費経路: viewer.html を読む経路は生成時（WebKitRenderSurface.make）と reloadViewerHTML（呼び出しは DirectHTMLModeController.exit のみ）の 2 つ。WebContent プロセス終了は記録だけで読み直さない（範囲外）。設定の送り手はコードフォント・CSV（アプリ側から）と検索・見出し（JS から）の 4 つで全部を更新元にした。システムの文字サイズは作り直しのたびに読むので追従する。
4 表示: 新しい状態は無い。
5 順序: replaceUserScripts は同期で、loadViewerHTML の非同期の読み込みより前に終わる。読み直し中に届いたコードフォント・CSV の評価は runWhenReady で読み込み後に回る（値は user script にも入っている）。
6 高頻度: 作り直しは読み直しのときだけ（直接 HTML から戻る操作 1 回につき 1 回）。
7 測るもの: 偽の面が受け取った user script の文字列を測る。WKWebView の中身は測らない（removeAllUserScripts の効きは WebKit の契約）。
8 世代: 非同期で差し替える表示状態は増えない。
9 粒度: ライブ値は renderer（窓）ごとの projector に置き、共有の既定インスタンスを作らない。2 つの renderer で値が独立していることをテストで見る。
10 行数: ViewerRenderer グループ 377/400。直接足すと上限に迫るので、新しい型 SurfaceSettingsProjector に受け、renderer の増分は lazy var 1 つと surfaceOptions の移動（差し引き減）にとどめる。プロトコル準拠・注入クロージャは増えない。
<!-- SECTION:PLAN:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
実装:
- SurfaceSettingsProjector（BefoldRenderKit）が窓のライブ値 SurfaceSettings（コードフォント 2・CSV 2・検索トグル・見出しレベル）を持つ。WebKitRenderSurface.make(for:) が生成時の値を入れ、以後はアプリ側（コードフォント・CSV）と BridgeMessageRouter（検索・見出し、保存値への書き戻しと並べて）が更新する。
- ViewerRenderer.reloadViewerHTML が読み込み前に RenderSurface.replaceUserScripts でその時点の値から user script を作り直す。生成時と読み直しは ViewerWebViewFactory.installUserScripts の 1 経路。
- ZoomLimits（BefoldKit）がズームの範囲と刻みの唯一の情報源。window._mmdZoomLimits で注入し、zoom.ts の数値リテラルを消した。ZoomStore の定数は ZoomLimits を参照。JS テストは browserGlobals / ハーネスで既定値を注入。
- ViewerBridge.jsonLiteral を sortedKeys にした（同じ値から組んだスクリプトが呼ぶたびに変わり、比較できなかったため）。

責務レビュー（responsibility-reviewer）: Medium 2 件を対応。(1) surfaceOptions に入れた副作用を外し、登録は make(for:) へ移した。(2) projector が Options を丸ごと持っていたのを、可変の 6 値だけの SurfaceSettings に絞り、Options を let に戻した（倍率は pageZoom、features は renderer が持ち主）。Low の 2 件（WebViewDocumentRenderer に JS へ送る口が 2 つ残る・find/jump の二重書き）は、前者を TASK-946.2 で回収する。

検証:
- 修正を戻すと落ちる: replaceUserScripts の呼び出しを消す → reloadInjectsCurrentSettings と liveSettingsArePerRenderer が失敗。router の record を消す → reloadInjectsCurrentSettings が失敗。make(for:) の登録を消す → makingSurfaceSeedsLiveSettings が失敗。
- swiftlint は main と差分なし。ViewerRenderer グループ 387/400。
- 文書: viewer-rendering-dataflow.md に「設定値の注入」節を追加（yomiyasu lint は error 0、箇条書き比率の warn 1 件のみ）。native-app-design.md は BefoldRenderKit の内部型を列挙していないため更新不要。
<!-- SECTION:NOTES:END -->

## Final Summary

<!-- SECTION:FINAL_SUMMARY:BEGIN -->
viewer.html を読み直すたびに、窓のいまの設定値（コードフォント・CSV の数値表示・検索トグル・見出しレベル・倍率）で user script を作り直すようにした（#813）。窓のライブ値は SurfaceSettingsProjector が持つ。ズームの範囲と刻みは Swift の ZoomLimits だけが持ち、JS へ注入する。テスト: PDF 以外 2061 + 83、PDF 103、jest 822 件が通過。xcodebuild 成功、swiftlint は main と差分なし。
<!-- SECTION:FINAL_SUMMARY:END -->
