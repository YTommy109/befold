// 検索バー。クエリ・トグル・ヒット一覧・現在位置・開閉・段階読み込み中の
// すべてをコントローラのクロージャに閉じ、外部からは公開メソッド経由でのみ触れる。

import { claimBar, isBarOpen, registerBar, releaseBar } from './bar.js';
import { _MSG_FIND_OPTIONS_CHANGED, _mmdPostMessage } from './bridge.js';
import type { FindMatches } from './find-highlight.js';
import { clearNativeHighlights } from './find-highlight.js';
import {
  applyFindHostSettings,
  findInputElement,
  moveFindHighlight,
  renderFindCount,
  searchDocument,
  wireFindControls,
} from './find-host.js';
import { buildFindRegExp, clearFindCache } from './find-scan.js';
import type { FindOptions } from './find-scan.js';
import { keptMatchIndex, nextMatchIndex, prevMatchIndex } from './navigation.js';

// _createFindController が返す公開メソッド。他モジュール（truncation.ts /
// keyboard.js / render.js / init.js）はこの形だけを見る。
interface FindController {
  isOpen(): boolean;
  open(): void;
  close(): void;
  next(): void;
  prev(): void;
  refresh(resetToFirst?: boolean): void;
  invalidate(): void;
  applyHostSettings(): void;
  initControls(): void;
  setTruncated(value: boolean): void;
}

// 開閉状態は bar.ts が一元管理する（検索バーとジャンプバーは同時に開かない）。
function isFindBarOpen(): boolean {
  return isBarOpen('find');
}

// 検索欄にキー入力が届く状態か。activeElement だけでは足りない:
// サイドバーへ移っても WebView 内の activeElement は入力欄のまま残るため、
// 文書自体がフォーカスを持つか（hasFocus）も併せて見る（TASK-485.29）。
function isFindInputFocused(): boolean {
  return document.hasFocus() && document.activeElement === findInputElement();
}

// コントローラの内部状態。クロージャ群で共有していた値をここにまとめ、
// 状態を読み書きする手続きはモジュール関数として外に出す。
interface FindState {
  options: FindOptions;
  query: string;
  matches: FindMatches;
  currentIndex: number;
  // 段階読み込み中(まだ全チャンクを読み終えていない)かどうか。setTruncated が更新する。
  truncated: boolean;
}

// 現在位置の表示（件数）。描画は find-host.ts へ渡す。
function updateFindCount(state: FindState): void {
  renderFindCount(state.query, state.currentIndex, state.matches.length, state.truncated);
}

function highlightFindCurrent(state: FindState): void {
  if (state.currentIndex < 0) return;
  var current = state.matches.at(state.currentIndex);
  if (current) moveFindHighlight(current);
}

// 現在位置を移し、ハイライトと件数表示を揃える(next/prev/refresh 共通)。
function moveFindTo(state: FindState, index: number): void {
  state.currentIndex = index;
  highlightFindCurrent(state);
  updateFindCount(state);
}

// 入力・トグル変更のたびに呼ばれる: 現在のハイライトをクリアして再検索する。
// suppressAutoHighlight を true にすると、1件目への自動ハイライト・スクロールを行わない
// (呼び出し元が位置確定後に自分でハイライトする場合に使う。refreshFind 参照)。
function runFind(state: FindState, suppressAutoHighlight?: boolean): void {
  state.query = findInputElement().value;
  // クエリが空・不正で walk に入らない経路でも、前のハイライトは消す。
  clearNativeHighlights();
  state.matches = searchDocument(state.query, state.options);
  state.currentIndex = state.matches.length > 0 ? 0 : -1;
  if (state.currentIndex === 0 && !suppressAutoHighlight) {
    highlightFindCurrent(state);
  }
  updateFindCount(state);
}

// render() / _renderSource() の末尾から呼ばれる: バーが開いていれば
// 同じクエリ・トグルのまま新しい DOM に対して再検索する。
// resetToFirst が真の場合は1件目に位置をリセットする(モード切替時: レンダリング結果と
// ソースコードとで DOM 構造に連続性がないため、位置維持に意味がない)。
// 省略時は可能な限り現在位置を維持する(ライブリロード追従)。
// runFind には suppressAutoHighlight=true を渡し、1件目への自動スクロールを抑止した上で、
// 位置確定後にここで1回だけ highlightFindCurrent() を呼ぶ(二重スクロール防止)。
function refreshFind(state: FindState, resetToFirst?: boolean): void {
  clearFindCache();
  var previousIndex = resetToFirst ? 0 : state.currentIndex;
  runFind(state, true);
  if (state.matches.length > 0) {
    moveFindTo(state, keptMatchIndex(previousIndex, state.matches.length));
  }
}

// 描画で DOM を捨てる前に、古いハイライトと索引を破棄する。
function invalidateFind(state: FindState): void {
  clearNativeHighlights();
  clearFindCache();
  state.matches = [];
  // Keep currentIndex so refresh can restore the user's place after rendering.
}

// トグルボタン共通のハンドラ: 状態を反転し、見た目を更新し、Swift へ永続化を依頼して再検索する。
function toggleFindOption(state: FindState, optionName: keyof FindOptions, buttonId: string): void {
  var options = state.options;
  options[optionName] = !options[optionName];
  document.getElementById(buttonId)!.classList.toggle('active', options[optionName]);
  _mmdPostMessage(_MSG_FIND_OPTIONS_CHANGED, {
    caseSensitive: options.caseSensitive,
    wholeWord: options.wholeWord,
    useRegex: options.useRegex,
  });
  runFind(state);
}

function _createFindController(): FindController {
  var state: FindState = {
    options: { caseSensitive: false, wholeWord: false, useRegex: false },
    query: '',
    matches: [],
    currentIndex: -1,
    truncated: false,
  };

  function run(suppressAutoHighlight?: boolean): void {
    runFind(state, suppressAutoHighlight);
  }

  function refresh(resetToFirst?: boolean): void {
    refreshFind(state, resetToFirst);
  }

  function invalidate(): void {
    invalidateFind(state);
  }

  function next(): void {
    if (state.matches.length === 0) return;
    moveFindTo(state, nextMatchIndex(state.currentIndex, state.matches.length));
  }

  function prev(): void {
    if (state.matches.length === 0) return;
    moveFindTo(state, prevMatchIndex(state.currentIndex, state.matches.length));
  }

  function toggleOption(optionName: keyof FindOptions, buttonId: string): void {
    toggleFindOption(state, optionName, buttonId);
  }

  function applyHostSettings(): void {
    applyFindHostSettings(state.options);
  }

  function initControls(): void {
    wireFindControls({
      run: run,
      next: next,
      prev: prev,
      close: close,
      toggleOption: toggleOption,
    });
  }

  function open(): void {
    claimBar('find');
    document.getElementById('mmd-find-panel')!.style.display = 'flex';
    var input = findInputElement();
    input.value = state.query;
    input.focus();
    input.select();
    // 段階読み込み中(truncated)でも未読み込み部分は検索対象にせず、
    // 表示済み DOM のみを検索する(件数表示は updateFindCount が「表示範囲内」を付与する)。
    run();
  }

  function close(): void {
    releaseBar('find');
    document.getElementById('mmd-find-panel')!.style.display = 'none';
    // 再度開くときは同じ文書の索引を再利用する。描画・追記時は閉じていても破棄する。
    clearNativeHighlights();
    state.matches = [];
    state.currentIndex = -1;
  }

  // 段階読み込み状態の変化を件数表示(「表示範囲内」ラベル)へ反映する。
  // バナー自体の表示切替は _mmdSetTruncated が担う。
  function setTruncated(value: boolean): void {
    state.truncated = value;
    // 検索バーが開いていれば「表示範囲内」ラベルの表示/非表示を即座に反映する。
    // (通常は appendChunk 後の _mmdFindRefreshAfterRender が再検索するが、
    // それより先に評価されるため、ここでも件数表示だけ更新しておく)
    if (isFindBarOpen()) {
      updateFindCount(state);
    }
  }

  return {
    isOpen: isFindBarOpen,
    open: open,
    close: close,
    next: next,
    prev: prev,
    refresh: refresh,
    invalidate: invalidate,
    applyHostSettings: applyHostSettings,
    initControls: initControls,
    setTruncated: setTruncated,
  };
}

var _mmdFind = _createFindController();

// Escape や、別のバーを開いたときの自動クローズはレジストリ経由で届く。
registerBar('find', {
  close: function (): void {
    _mmdFind.close();
  },
});

// 以下は名前で公開する入口で、コントローラへの委譲だけを行う。Swift が
// evaluateJavaScript で直接呼ぶものは無い。⌘F は _mmdToggleBarMode を通り
// （TASK-485.28）、_mmdOpenFind はそこ（bar-mode.ts の openMode）から使われる。
// ⌘G / ⇧⌘G は bar-mode.ts の _mmdBarNextIfOpen / _mmdBarPrevIfOpen が
// 開いているバーを見て _mmdFind.next / prev へ振り分ける（TASK-485.34）。
function _mmdInitFind(): void {
  _mmdFind.applyHostSettings();
}

function _mmdOpenFind(): void {
  _mmdFind.open();
}

function _mmdCloseFind(): void {
  _mmdFind.close();
}

function _mmdFindRefresh(resetToFirst?: boolean): void {
  _mmdFind.refresh(resetToFirst);
}

export {
  buildFindRegExp,
  _mmdFind,
  _mmdInitFind,
  _mmdOpenFind,
  _mmdCloseFind,
  _mmdFindRefresh,
  isFindInputFocused,
};
