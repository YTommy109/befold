// Swift から届く表示オプションの受け口。render() / appendChunk() の末尾の引数で渡された値を、
// 描く前に各状態の持ち主へ書き込む(TASK-946.3)。以前は setViewMode / setLineNumbers /
// setDiff などを render の直前に個別に送っていた。

import { _mmdDocPath } from './doc-path.js';
import { _mmdScroll } from './scroll.js';
import { _mmdApplyTruncation } from './truncation.js';
import { _mmdViewOptions } from './view-options.js';

// options が無い呼び出しは内部再描画(_mmdRerenderCurrent)で、いまの状態のまま描く。
// 書き込む順序は個別のセッターで送っていた頃の送信順
// (行番号 → モード → 差分 → 読み込み状態 → 文書パス → 復元位置)のまま。
// 戻り値は lang を描画側が扱う undefined へ寄せたもの(Swift は lang が無い種別で null を送る)。
// render() に置くと複雑度と行数の上限を超えるため、引数の受け取りとしてここでまとめて行う。
function adoptRenderOptions(
  options: ViewerRenderOptions | undefined,
  lang: string | null | undefined,
): string | undefined {
  if (options) {
    _mmdViewOptions.setLineNumbers(options.lineNumbers);
    _mmdViewOptions.setMode(options.mode);
    _mmdViewOptions.setDiff(options.diff ?? null);
    _mmdViewOptions.setDiffLayout(options.diffLayout);
    _mmdApplyTruncation(options.truncation, true);
    // 省かれた docPath は「文書パス無し」(null)。予告なし(undefined)は内部再描画だけの扱い。
    _mmdDocPath.setPending(options.docPath ?? null);
    if (typeof options.restoreScroll === 'number') {
      _mmdScroll.setRestore(options.restoreScroll);
    }
  }
  return lang ?? undefined;
}

// 追記の読み込み状態は追記の前に毎回反映する(空チャンク = 読込エラーのときも反映だけは行う)。
function adoptChunkTruncation(
  truncation: ViewerTruncation | undefined,
  lang: string | null | undefined,
): string | undefined {
  if (truncation) {
    _mmdApplyTruncation(truncation, false);
  }
  return lang ?? undefined;
}

export { adoptRenderOptions, adoptChunkTruncation };
