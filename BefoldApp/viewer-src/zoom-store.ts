// 全体ズームとダイアグラム個別ズームの倍率の持ち主。範囲・刻みの定数、クランプ計算、
// 倍率を保持するストア(_mmdZoom)を置く。DOM への適用は zoom.ts が担う。

// 全体ズームの範囲と刻みは Swift の ZoomLimits が唯一の情報源で、読み込み前に
// window._mmdZoomLimits として注入される(ZoomLimits.script)。ここに数値を持たない。
var ZOOM_MIN = window._mmdZoomLimits!.min;
var ZOOM_MAX = window._mmdZoomLimits!.max;
var ZOOM_STEP = window._mmdZoomLimits!.step;
var ZOOM_DEFAULT = window._mmdZoomLimits!.default;
// ダイアグラム個別ズームの上限。全体ズーム(ZOOM_MAX)より広く取り、細部の確認に使う。
var DIAGRAM_ZOOM_MAX = 3.0;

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

function parseStoredZoom(raw: string | number | null | undefined): number {
  // Number() に替えると '' が 0 になり、未保存相当の値を倍率 0 として
  // clampZoom へ渡してしまう。NaN 判定で既定値へ落とす現在の縮退を保つ。
  // oxlint-disable-next-line unicorn/prefer-number-coercion
  var z = parseFloat(String(raw));
  return isNaN(z) ? ZOOM_DEFAULT : z;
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

export {
  ZOOM_MIN,
  ZOOM_MAX,
  ZOOM_STEP,
  ZOOM_DEFAULT,
  DIAGRAM_ZOOM_MAX,
  clampZoom,
  stepZoom,
  wheelZoom,
  parseStoredZoom,
  _mmdZoom,
};
