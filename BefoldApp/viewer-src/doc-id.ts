// 「いま DOM に出ている文書」の ID を追跡する。Swift へ送る文書ごとの通知(倍率)は、
// ここから読んだ ID を payload に載せる。値を読むのが通知の発火時点なので、
// evaluateJavaScript のキューや postMessage 配達の遅延と無関係に実 DOM と一致する
// (Swift 側が現在 URL や描画済みミラーから配達時に推定するのをやめた理由 = TASK-400 / TASK-393)。
//
// ID は Swift が窓の中で文書ごとに振る番号で、リネームでは変わらない。パスで持っていた頃は
// リネームのたびに付け替えが要った(TASK-401)。ID なら知らせ直すものが無い(TASK-947.3)。

function _createDocIDTracker() {
  var docID: number | null = null;
  // undefined = 予告なし(Swift を経由しない内部再描画)。null は「文書なし」の予告。
  // 区別しないと、カラースキーム変更などの内部 render() が採用済みの ID を破棄してしまう。
  var pendingDocID: number | null | undefined;
  // 最後に着地した render が表示した文書の ID。
  var landedDocID: number | null = null;

  return {
    // 次の render() が表示する文書 ID の予告。採用は adoptPending()(= render 開始時)。
    // ここで即時に切り替えると、render script の実行前に通知が発火したとき
    // 旧文書の値が新しい文書の ID で保存される。
    setPending: function (id: number | null): void {
      pendingDocID = id;
    },
    current: function (): number | null {
      return docID;
    },
    // render() の着地で呼ぶ。いまの文書で着地したことを記録し、前に着地した文書と
    // 違えば（別の文書へ切り替えた描画なら）true を返す。予告を採用した時点の前後で
    // 比べないのは、切り替えの描画が着地前に同じ文書の次の描画に追い越されても、
    // 着地した側が切り替えとして扱えるようにするため。リネームは同じ ID なので切替にならない。
    land: function (): boolean {
      var switched = docID !== landedDocID;
      landedDocID = docID;
      return switched;
    },
    adoptPending: function (): void {
      if (pendingDocID === undefined) {
        return;
      }
      docID = pendingDocID;
      pendingDocID = undefined;
    },
  };
}

var _mmdDocID = _createDocIDTracker();

export { _mmdDocID };
