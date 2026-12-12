// Swift（ViewerBridge）が window へ注入する値の型宣言（TASK-432.4）。
//
// ここに書くのは「JS 側から見た受け取り方」だけで、注入する側の単一情報源は
// BefoldKit/ViewerBridge.swift にある。値そのものの一致は
// befoldTests/ViewerBridgeContractTests.swift が成果物 viewer-bundle.js を読んで
// 照合しており、この宣言と Swift がずれた場合はそちらが落ちる。
//
// すべて省略可能（? 付き）にしてあるのは、注入しないホストが実在するため。
// QuickLook 拡張のような機能限定ホストは一部のスクリプトを流さない。
// 「注入されていない」を型の上で消すと、実行時に undefined を掴む経路が
// 型検査を素通りする。

/// ViewerBridge.hostFeaturesScript(loadMore:spaceScroll:referenceActivation:) が注入する
/// ホスト機能フラグ。キー名の一致は ViewerBridgeContractTests が
/// `_mmdHostFeatures, "<key>"` の形で成果物を照合して担保している。
interface ViewerHostFeatures {
  loadMore?: boolean;
  spaceScroll?: boolean;
  referenceActivation?: boolean;
}

/// ViewerRenderOptions.Truncation（Swift）。段階読み込みの状態。
interface ViewerTruncation {
  isTruncated: boolean;
  lineCount: number;
  failed: boolean;
}

/// ViewerRenderOptions（Swift）。描画のたびに render() の第 4 引数で届く表示オプション。
/// Swift は nil の項目（diff / docPath / restoreScroll）をキーごと省く。
interface ViewerRenderOptions {
  mode: 'rendered' | 'source';
  lineNumbers: boolean;
  diff?: string | null;
  diffLayout: 'inline' | 'side-by-side';
  truncation: ViewerTruncation;
  docPath?: string | null;
  restoreScroll?: number;
}

/// ViewerBridge.imageStringsScript(bundle:) が注入する画像まわりの文言。
interface ViewerImageStrings {
  blockedRemote?: string;
}

/// ViewerBridge.uiStringsScript(bundle:) が注入する viewer 共通 UI の文言。
interface ViewerUIStrings {
  // バーのモード名。キーは bar-mode.ts の MODES の要素。
  modes?: Record<string, string>;
  zoomOut?: string;
  zoomReset?: string;
  zoomIn?: string;
  csvResizeColumn?: string;
  csvResizeHint?: string;
  csvScrollHorizontally?: string;
  frontMatter?: string;
}

/// ViewerBridge.bannerStringsScript(bundle:) が注入する段階読み込みバナーの文言。
interface ViewerBannerStrings {
  showing?: string;
  loadMore?: string;
  loadError?: string;
}

/// ViewerBridge.findStringsScript(bundle:) が注入する検索バーの文言（8 キー）。
interface ViewerFindStrings {
  placeholder?: string;
  previous?: string;
  next?: string;
  matchCase?: string;
  matchWholeWord?: string;
  useRegularExpression?: string;
  close?: string;
  withinDisplayedRange?: string;
}

/// ViewerBridge.jumpStringsScript(bundle:) が注入する文書内ジャンプバーの文言。
interface ViewerJumpStrings {
  previous?: string;
  next?: string;
  close?: string;
  withinDisplayedRange?: string;
  /// 見出しレベルのトグルの説明。`{level}` を 1 / 2 / 3 で置換して使う。
  headingLevel?: string;
}

/// ViewerBridge.FindOptions（検索の 3 トグル）。
interface ViewerFindOptions {
  caseSensitive?: boolean;
  wholeWord?: boolean;
  useRegex?: boolean;
}

/// WKWebView が挿す message handler の口。ハンドラは Swift 側で
/// BridgeMessage.requiresInteractiveBridging によって選択的に登録されるため、
/// 名前で引いた結果が存在しないことがある。
interface WebKitMessageHandlers {
  [name: string]: { postMessage(payload: unknown): void } | undefined;
}

interface Window {
  webkit?: { messageHandlers?: WebKitMessageHandlers };

  // ZoomLimits.script（全体ズームの範囲と刻みの唯一の情報源）
  _mmdZoomLimits?: { min: number; max: number; step: number; default: number };
  // ViewerBridge.initialZoomScript(_:)
  _mmdInitialZoom?: number | null;
  // ViewerBridge.systemFontSizeScript(_:)
  _mmdSystemFontSize?: number | null;
  // ViewerBridge.monoFontFamilyScript(_:) — 未設定は空文字で注入される
  _mmdMonoFontFamily?: string;
  // ViewerBridge.codeFontSizeScript(_:) — 未カスタマイズは null が注入される
  _mmdCodeFontSize?: number | null;
  // ViewerBridge.csvNumberGroupingScript(_:) — 未注入のホスト(QuickLook 拡張)では
  // undefined になり、JS 側の既定(オン)で描く
  _mmdCsvGrouping?: boolean | null;
  // ViewerBridge.csvNegativeStyleScript(_:) — 値は BefoldKit の CsvNegativeStyle の
  // rawValue。未注入・未知の値は JS 側で 'plain' へ倒す
  _mmdCsvNegativeStyle?: string;
  // ViewerBridge.hostFeaturesScript(loadMore:spaceScroll:referenceActivation:)
  _mmdHostFeatures?: ViewerHostFeatures;
  // ViewerBridge.bannerStringsScript(bundle:)
  _mmdBannerStrings?: ViewerBannerStrings;
  // ViewerBridge.imageStringsScript(bundle:)
  _mmdImageStrings?: ViewerImageStrings;
  // ViewerBridge.uiStringsScript(bundle:)
  _mmdUIStrings?: ViewerUIStrings;
  // ViewerBridge.initialFindOptionsScript(_:)
  _mmdInitialFindOptions?: ViewerFindOptions;
  // ViewerBridge.findStringsScript(bundle:)
  _mmdFindStrings?: ViewerFindStrings;
  // ViewerBridge.jumpStringsScript(bundle:)
  _mmdJumpStrings?: ViewerJumpStrings;
  // ViewerBridge.initialJumpLevelsScript(_:) が注入する保存済みの見出しレベル
  // （["h1","h2","h3"] 形式。空配列は「3 つとも OFF」で、未注入とは別）
  _mmdInitialJumpLevels?: string[] | null;
}
