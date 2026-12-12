// 表示モード・行番号・差分の設定を保持する。値は render() が第 4 引数の表示オプション
// (ViewerRenderOptions)から描く直前に書き込む。ここは状態を持つだけで再描画はしない。

// モード切替の持ち越し。setMode() が mark() で立て、同じ render の描画後処理
// (_mmdFindRefreshAfterRender)が consume() で 1 度だけ取り出して検索位置の
// 先頭リセットに使う。書き手と読み手をこの 2 メソッドに限定する。
var _mmdModeSwitch = (function () {
  var pending = false;
  return {
    mark: function (): void {
      pending = true;
    },
    consume: function (): boolean {
      var value = pending;
      pending = false;
      return value;
    },
  };
})();

// モード切替の持ち越しを立てるのも setMode() の責務に含め、「変わったときだけ
// mark する」判定を旧モードを知っているこの owner に閉じる。
function _createViewOptions() {
  var mode: 'rendered' | 'source' = 'rendered';
  var lineNumbers = false;
  // ソース表示中に差し込む unified diff。null なら差分表示をしない。
  var diff: string | null = null;
  // 差分のレイアウト。'inline'(1 列) と 'side-by-side'(左右分割)。
  var diffLayout: 'inline' | 'side-by-side' = 'inline';

  return {
    mode: function (): 'rendered' | 'source' {
      return mode;
    },
    setMode: function (newMode: string): void {
      if (newMode !== 'rendered' && newMode !== 'source') {
        return;
      }
      if (newMode !== mode) {
        _mmdModeSwitch.mark();
      }
      mode = newMode;
    },
    lineNumbers: function (): boolean {
      return lineNumbers;
    },
    setLineNumbers: function (show: boolean): void {
      lineNumbers = show;
    },
    diff: function (): string | null {
      return diff;
    },
    setDiff: function (text: unknown): void {
      diff = typeof text === 'string' && text !== '' ? text : null;
    },
    diffLayout: function (): 'inline' | 'side-by-side' {
      return diffLayout;
    },
    setDiffLayout: function (layout: string): void {
      if (layout !== 'inline' && layout !== 'side-by-side') {
        return;
      }
      diffLayout = layout;
    },
  };
}

var _mmdViewOptions = _createViewOptions();

export { _mmdModeSwitch, _mmdViewOptions };
