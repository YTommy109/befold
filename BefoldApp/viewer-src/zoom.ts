// 全体ズームとダイアグラム個別ズーム。倍率の保持・クランプ計算と、それを DOM へ
// 適用する処理を 1 モジュールに置く(適用側は倍率の持ち主を知らないと書けないため)。

import { _MSG_ZOOM_CHANGED, _mmdPostMessage } from './bridge.js';
import { _mmdDocID } from './doc-id.js';

// 全体ズームの範囲と刻みは Swift の ZoomLimits が唯一の情報源で、読み込み前に
// window._mmdZoomLimits として注入される(ZoomLimits.script)。ここに数値を持たない。
var ZOOM_MIN = window._mmdZoomLimits!.min;
var ZOOM_MAX = window._mmdZoomLimits!.max;
var ZOOM_STEP = window._mmdZoomLimits!.step;
var ZOOM_DEFAULT = window._mmdZoomLimits!.default;
var BASE_SCALE = 0.75;
// ダイアグラム個別ズームの上限。全体ズーム(ZOOM_MAX)より広く取り、細部の確認に使う。
var DIAGRAM_ZOOM_MAX = 3.0;

// CSS zoom は非標準プロパティで、型定義上は文字列しか受け取らない。CSSOM は
// 代入値を必ず文字列化するため、String() を挟んでも実行時の値は同じ。
function setZoomStyle(el: HTMLElement, value: number): void {
  el.style.zoom = String(value);
}

function clampZoom(z: number, max?: number): number {
  if (max === undefined) {
    max = ZOOM_MAX;
  }
  return Math.max(ZOOM_MIN, Math.min(max, z));
}

function stepZoom(current: number, delta: number, max?: number): number {
  return clampZoom(Math.round((current + delta) * 100) / 100, max);
}

function wheelZoom(current: number, deltaY: number, max?: number): number {
  return clampZoom(Math.round((current - deltaY * 0.01) * 1000) / 1000, max);
}

function zoomLabel(zoom: number): string {
  return Math.round(zoom * 100) + '%';
}

function parseStoredZoom(raw: string | number | null | undefined): number {
  // Number() に替えると '' が 0 になり、未保存相当の値を倍率 0 として
  // clampZoom へ渡してしまう。NaN 判定で既定値へ落とす現在の縮退を保つ。
  // oxlint-disable-next-line unicorn/prefer-number-coercion
  var z = parseFloat(String(raw));
  return isNaN(z) ? ZOOM_DEFAULT : z;
}

// .diagram-zoom-scroll(枠)の高さ。ズーム後の実寸とビューポート上限の小さい方。
// naturalHeight は 100% 時のレイアウト px。上限は .viewer の上下 padding(32px×2)を
// 差し引いたビューポート高で、レイアウト px は祖先の CSS zoom の影響を受けないため
// 実ピクセルの viewportHeight を全体ズームぶん割り戻して比較する。
function diagramScrollHeight(
  naturalHeight: number,
  diagramZoom: number,
  viewportHeight: number,
  globalZoom: number,
): number {
  var viewportCap = (viewportHeight - 64) / globalZoom;
  return Math.min(naturalHeight * diagramZoom * BASE_SCALE, viewportCap);
}

// ラスター画像の初期フィットサイズ。アスペクト比を保ったまま利用可能領域に
// 収まるよう縮小する(ナチュラルサイズより拡大はしない)。戻り値は px の
// 実数値(% ではない)。% で表現すると祖先の #diagram-wrap に適用される
// CSS zoom(全体ズーム)が相殺されてしまい、Cmd+/Cmd-/Cmd0 が効かなくなる
// (diagramScrollHeight と同様、レイアウト px は祖先の CSS zoom の影響を
// 受けないため、px 実数値であれば zoom がそのまま乗算されて効く)。
function imageFitSize(
  naturalWidth: number,
  naturalHeight: number,
  availWidth: number,
  availHeight: number,
): { width: number; height: number } {
  if (naturalWidth <= 0 || naturalHeight <= 0 || availWidth <= 0 || availHeight <= 0) {
    return { width: naturalWidth, height: naturalHeight };
  }
  var scale = Math.min(1, availWidth / naturalWidth, availHeight / naturalHeight);
  return { width: naturalWidth * scale, height: naturalHeight * scale };
}

// 全体ズーム(⌘+/-/0・Ctrl+ホイール)・直近通知値・ダイアグラム個別ズームの 3 つを
// このストアのクロージャに閉じる。倍率のクランプは書き込みメソッド側で必ず行うため、
// 読み手(適用関数)は value() / diagramValue() の値をそのまま使える。
function _createZoomStore() {
  var zoom = ZOOM_DEFAULT;
  // 直近で postMessage した倍率。adoptStored() が注入値で初期化し、実際に変化した
  // 時だけ通知する（ページ初期化や render() のたびに UserDefaults へ書き込まれるのを防ぐ）。
  var lastPosted = ZOOM_DEFAULT;
  // ブロック順インデックス → ズーム倍率。セッション内のみ保持し、再レンダリング
  // をまたいで維持する（永続化はしない。ウィンドウを閉じるとリセット）。
  // markdown 編集でブロックの順番が変わるとズームが別のダイアグラムに付くが、
  // 影響がセッション内に限られるため許容する（設計書参照）。
  var diagramZooms = new Map<number, number>();

  function diagramValue(index: number): number {
    // has() の直後なので get() は必ず値を返す（! は実行時の振る舞いを変えない）。
    return diagramZooms.has(index) ? diagramZooms.get(index)! : ZOOM_DEFAULT;
  }

  return {
    value: function (): number {
      return zoom;
    },
    // Swift が注入した保存値を採用する。範囲外の保存値はクランプした値を採用しつつ、
    // 直近通知値には注入値そのままを記録する: 次の takePostable() が補正後の値を
    // 通知対象として返し、Swift 側の保存値が正される。
    adoptStored: function (raw: string | number | null | undefined): void {
      var parsed = parseStoredZoom(raw);
      zoom = clampZoom(parsed);
      lastPosted = parsed;
    },
    step: function (delta: number): void {
      zoom = stepZoom(zoom, delta);
    },
    wheel: function (deltaY: number): void {
      zoom = wheelZoom(zoom, deltaY);
    },
    reset: function (): void {
      zoom = ZOOM_DEFAULT;
    },
    // 直近通知値と変わっていれば通知すべき倍率を返し、同時に直近通知値を更新する。
    // 変わっていなければ null を返す（通知は不要）。
    takePostable: function (): number | null {
      if (zoom === lastPosted) {
        return null;
      }
      lastPosted = zoom;
      return zoom;
    },
    diagramValue: diagramValue,
    diagramStep: function (index: number, delta: number): void {
      diagramZooms.set(index, stepZoom(diagramValue(index), delta, DIAGRAM_ZOOM_MAX));
    },
    diagramWheel: function (index: number, deltaY: number): void {
      diagramZooms.set(index, wheelZoom(diagramValue(index), deltaY, DIAGRAM_ZOOM_MAX));
    },
    diagramReset: function (index: number): void {
      diagramZooms.set(index, ZOOM_DEFAULT);
    },
  };
}

var _mmdZoom = _createZoomStore();

function _mmdInitZoom(): void {
  _mmdZoom.adoptStored(window._mmdInitialZoom);
  _mmdApplyZoom();
}

function _mmdApplyZoom(): void {
  var zoom = _mmdZoom.value();
  var wrap = document.getElementById('diagram-wrap')!;
  setZoomStyle(wrap, zoom);
  // 枠高さの上限は全体ズームに依存する（レイアウト px への割り戻し）ため再計算する。
  _mmdUpdateAllDiagramScrollHeights();
  var postable = _mmdZoom.takePostable();
  if (postable !== null) {
    // document はこの倍率が属する文書(いま DOM に出ている文書)の ID。倍率と同じターンで
    // 読んで載せるため、切替直後に配達された通知でも出所を取り違えない
    // (Swift 側の現在 URL を参照していた頃の誤保存 = TASK-391)。
    // 文書が定まらない間は null で、Swift 側はその通知を捨てる。
    _mmdPostMessage(_MSG_ZOOM_CHANGED, { zoom: postable, document: _mmdDocID.current() });
  }
}

function _mmdZoomIn(): void {
  _mmdZoom.step(ZOOM_STEP);
  _mmdApplyZoom();
}

function _mmdZoomOut(): void {
  _mmdZoom.step(-ZOOM_STEP);
  _mmdApplyZoom();
}

function _mmdZoomReset(): void {
  _mmdZoom.reset();
  _mmdApplyZoom();
}

function _mmdWheelZoom(deltaY: number): void {
  _mmdZoom.wheel(deltaY);
  _mmdApplyZoom();
}

// Ctrl+ホイール（トラックパッドのピンチ含む）はポインタ位置で振り分ける:
// ダイアグラム上ならそのダイアグラムの個別ズーム、それ以外は全体ズーム。
function _mmdInitWheelZoom(): void {
  document.addEventListener(
    'wheel',
    function (e: WheelEvent) {
      if (!e.ctrlKey) {
        return;
      }
      e.preventDefault();
      var wrap =
        e.target instanceof Element ? e.target.closest<HTMLElement>('.diagram-zoom-wrap') : null;
      if (wrap) {
        _mmdDiagramWheelZoom(wrap, e.deltaY);
      } else {
        _mmdWheelZoom(e.deltaY);
      }
    },
    { passive: false },
  );
}

// ウィンドウリサイズで枠高さの上限(ビューポート高)や画像のフィットサイズが
// 変わるため追従させる。
function _mmdInitResize(): void {
  window.addEventListener('resize', function () {
    _mmdUpdateAllDiagramScrollHeights();
    var wrap = document.getElementById('diagram-wrap')!;
    var img = wrap.classList.contains('image-body') ? wrap.querySelector('img') : null;
    if (img && img.complete && img.naturalWidth) {
      _mmdFitImage(img, wrap);
    }
  });
}

// 画像のフィットサイズ(px 実数値)を再計算して適用する。
// wrap 自身に全体ズーム(CSS zoom)がかかっているため、wrap.clientWidth/Height は
// ローカル座標系で実ビューポート/zoom を返す(diagramScrollHeight と同じ理由)。
// フィット計算は実ビューポート基準で行う必要があるため zoom を掛けて実寸に戻す。
function _mmdFitImage(img: HTMLImageElement, wrap: HTMLElement): void {
  var zoom = _mmdZoom.value();
  var fit = imageFitSize(
    img.naturalWidth,
    img.naturalHeight,
    wrap.clientWidth * zoom,
    wrap.clientHeight * zoom,
  );
  img.style.width = fit.width + 'px';
  img.style.height = fit.height + 'px';
}

// --- ダイアグラム個別ズーム ---
// 倍率そのものは _mmdZoom ストアが持つ（インデックス → 倍率）。ここにあるのは
// その値を DOM へ適用する側だけ。

function _mmdDiagramZoomValue(index: number): number {
  return _mmdZoom.diagramValue(index);
}

function _mmdUpdateAllDiagramScrollHeights(): void {
  document.querySelectorAll<HTMLElement>('.diagram-zoom-wrap').forEach(function (wrap) {
    _mmdUpdateDiagramScrollHeight(wrap);
  });
}

// 枠(.diagram-zoom-scroll)の高さをズーム倍率とウィンドウ高に追従させる。
// 拡大時は枠がウィンドウ高まで伸び、収まらない分は枠内の縦スクロールで見る。
function _mmdUpdateDiagramScrollHeight(wrap: HTMLElement): void {
  var zoom = _mmdDiagramZoomValue(Number(wrap.dataset.diagramIndex));
  var naturalHeight = Number(wrap.dataset.naturalHeight);
  wrap.querySelector<HTMLElement>('.diagram-zoom-scroll')!.style.height =
    diagramScrollHeight(naturalHeight, zoom, window.innerHeight, _mmdZoom.value()) + 'px';
}

function _mmdApplyDiagramZoom(wrap: HTMLElement): void {
  var index = Number(wrap.dataset.diagramIndex);
  var zoom = _mmdDiagramZoomValue(index);
  setZoomStyle(wrap.querySelector<HTMLElement>('.diagram-zoom-inner')!, zoom * BASE_SCALE);
  _mmdUpdateDiagramScrollHeight(wrap);
  wrap.querySelector('.diagram-zoom-label')!.textContent = zoomLabel(zoom);
  wrap.querySelector<HTMLButtonElement>('.diagram-zoom-in')!.disabled = zoom >= DIAGRAM_ZOOM_MAX;
  wrap.querySelector<HTMLButtonElement>('.diagram-zoom-out')!.disabled = zoom <= ZOOM_MIN;
}

function _mmdDiagramZoomStep(wrap: HTMLElement, delta: number): void {
  _mmdZoom.diagramStep(Number(wrap.dataset.diagramIndex), delta);
  _mmdApplyDiagramZoom(wrap);
}

function _mmdDiagramZoomReset(wrap: HTMLElement): void {
  _mmdZoom.diagramReset(Number(wrap.dataset.diagramIndex));
  _mmdApplyDiagramZoom(wrap);
}

function _mmdDiagramWheelZoom(wrap: HTMLElement, deltaY: number): void {
  _mmdZoom.diagramWheel(Number(wrap.dataset.diagramIndex), deltaY);
  _mmdApplyDiagramZoom(wrap);
}

// CSP により動的生成要素へ onclick 属性は使わず addEventListener で配線する。
function _mmdBuildDiagramControls(wrap: HTMLElement): HTMLElement {
  var strings: ViewerUIStrings = window._mmdUIStrings || {};
  var controls = document.createElement('div');
  controls.className = 'diagram-zoom-controls';
  var zoomOut = document.createElement('button');
  zoomOut.className = 'diagram-zoom-out';
  zoomOut.title = strings.zoomOut || 'Zoom Out';
  zoomOut.textContent = '−';
  zoomOut.addEventListener('click', function () {
    _mmdDiagramZoomStep(wrap, -ZOOM_STEP);
  });
  var label = document.createElement('span');
  label.className = 'diagram-zoom-label';
  label.title = strings.zoomReset || 'Click to Reset';
  label.addEventListener('click', function () {
    _mmdDiagramZoomReset(wrap);
  });
  var zoomIn = document.createElement('button');
  zoomIn.className = 'diagram-zoom-in';
  zoomIn.title = strings.zoomIn || 'Zoom In';
  zoomIn.textContent = '+';
  zoomIn.addEventListener('click', function () {
    _mmdDiagramZoomStep(wrap, ZOOM_STEP);
  });
  controls.append(zoomOut);
  controls.append(label);
  controls.append(zoomIn);
  return controls;
}

// rendered の .mermaid 要素をズーム用ラッパーで包む。SVG サイズ確定後
// （mermaid.run() 完了後）に呼ぶこと。後続の追記が足した描画前の図を rendered に
// 含めてはならない。描画前の高さが naturalHeight に残り、枠が小さいままになる。
function _mmdWrapDiagrams(diagramWrap: HTMLElement, rendered: Iterable<HTMLElement>): void {
  var targets = new Set(rendered);
  diagramWrap.querySelectorAll<HTMLElement>('.mermaid').forEach(function (el, i) {
    // 追記で既存の図を包み直すとズームが多重にかかる。全図の順番は倍率のキーに保つ。
    if (!targets.has(el) || el.closest('.diagram-zoom-wrap')) {
      return;
    }
    var wrap = document.createElement('div');
    wrap.className = 'diagram-zoom-wrap';
    wrap.dataset.diagramIndex = String(i);
    var scroll = document.createElement('div');
    scroll.className = 'diagram-zoom-scroll';
    var inner = document.createElement('div');
    inner.className = 'diagram-zoom-inner';
    el.parentNode!.insertBefore(wrap, el);
    inner.append(el);
    scroll.append(inner);
    wrap.append(scroll);
    wrap.append(_mmdBuildDiagramControls(wrap));
    // 100% 時の自然高を記録し、枠高さの計算(_mmdUpdateDiagramScrollHeight)に使う。
    // この時点では inner にまだ zoom が適用されていないため素の実測値になる。
    wrap.dataset.naturalHeight = String(inner.offsetHeight);
    _mmdApplyDiagramZoom(wrap);
  });
}

export {
  ZOOM_MIN,
  ZOOM_MAX,
  ZOOM_STEP,
  ZOOM_DEFAULT,
  BASE_SCALE,
  DIAGRAM_ZOOM_MAX,
  clampZoom,
  stepZoom,
  wheelZoom,
  zoomLabel,
  parseStoredZoom,
  diagramScrollHeight,
  imageFitSize,
  _mmdZoom,
  _mmdInitZoom,
  _mmdApplyZoom,
  _mmdZoomIn,
  _mmdZoomOut,
  _mmdZoomReset,
  _mmdWheelZoom,
  _mmdInitWheelZoom,
  _mmdInitResize,
  _mmdFitImage,
  _mmdDiagramZoomValue,
  _mmdApplyDiagramZoom,
  _mmdDiagramZoomStep,
  _mmdDiagramZoomReset,
  _mmdBuildDiagramControls,
  _mmdWrapDiagrams,
};
