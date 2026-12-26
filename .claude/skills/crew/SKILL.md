---
name: crew
description: /crew — 常駐の担当エージェント（調査・実装・レビュー・動作確認）を Rex の別タブで起動・状態確認・終了し、指揮者として作業を任せる。「係を起動して」「チームで進めて」「係を片付けて」と頼まれたときに使う。
---

# /crew — 常駐の係の起動と終了

引数: $ARGUMENTS（`up <係>...` | `down [係]...` | `wait <係>...` | `status`。省略時は `status`）

このセッションが指揮者になる。係の役割と決まりは `.claude/agents/<係>.md` にある。

| 係 | 役割 | 作業場所 |
|---|---|---|
| `investigator` | 調査 | 指揮者の作業ツリー |
| `implementer` | 実装 | `.cache/worktrees/implementer` |
| `reviewer` | レビュー | `.cache/worktrees/reviewer` |
| `verifier` | 動作確認 | `.cache/worktrees/verifier` |

## 起動と終了

```bash
scripts/crew.sh up reviewer   # 必要な係だけを起動する
scripts/crew.sh status
scripts/crew.sh wait reviewer verifier   # 誰かが作業を終えるまで待つ（最長 9 分）
scripts/crew.sh down          # 待機中の係を終了する。worktree は残る
```

- いま要る係だけを起動する。専用の worktree はビルドすると 1 つ 6〜7GB になる
- 係の起動に `rex` や `claude` を直接使わない。二重起動の判定を通らなくなる
- `down` が「終了しません」と返した係は、そのまま利用者へ報告する。強制終了しない

## 依頼

1. `SendMessage` で `befold-<係>` へ送る。目的、範囲、完了条件、対象のブランチかコミットを書く。
   係は指揮者の会話を読めないので、必要な前提も書く
2. `notify_when_idle: true` を付ける。`status` や `ListAgents` を繰り返して待たない。
   `/goal` の実行中のようにターンを終えられないときだけ、`crew.sh wait` で待つ（timeout は 600000）
3. 結果は `SendMessage` で届く。待機の通知だけが届いて結果が無いときは、
   `rex capture` で係の画面を読む

push、PR、マージ、リリース、起票は係に任せず、指揮者が利用者の指示に従って行う。
