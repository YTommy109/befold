// 全体ズームとダイアグラム個別ズームを DOM へ適用する。倍率の保持・クランプ計算は
// zoom-store.ts の _mmdZoom が持ち、ここはその値を読んで適用するだけにする。

import { _MSG_ZOOM_CHANGED, _mmdPostMessage } from './bridge.js';
import { _mmdDocID } from './doc-id.js';
import { DIAGRAM_ZOOM_MAX, ZOOM_MIN, ZOOM_STEP, _mmdZoom } from './zoom-store.js';

var BASE_SCALE = 0.75;

// CSS zoom は非標準プロパティで、型定義上は文字列しか受け取らない。CSSOM は
// 代入値を必ず文字列化するため、String() を挟んでも実行時の値は同じ。
function setZoomStyle(el: HTMLElement, value: number): void {
  el.style.zoom = String(value);
}

function zoomLabel(zoom: number): string {
  return Math.round(zoom * 100) + '%';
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
  BASE_SCALE,
  zoomLabel,
  diagramScrollHeight,
  imageFitSize,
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
