## Issue Tracking の使い分け

- **ユーザー向けのバグ・要望**: GitHub Issues で管理する（ユーザーが体験する不具合や機能要望、外部からの報告）
- **実装都合・CI・リファクタ等の内部タスク**: backlog.md で管理する（設計判断やハンドオフが必要な内部作業。詳細は下記 Backlog.md の節を参照）

判断に迷う場合は「ユーザーの視点で報告される事柄か」を基準にする。ユーザーが直接遭遇する問題や要望は GitHub Issues、開発側の都合で発生する作業は backlog.md とする。

ただし現時点では、次に当てはまるものは GitHub Issues ではなく backlog.md でよい。

- 利用者が実質的に作者のみである現状で、外部に見せるより手元で回すほうが早いもの

公開済み機能で、かつ外部の利用者が遭遇しうるものは従来どおり GitHub Issues とする。

## 自律的なタスク進行のための運用ルール

- **着手不可なタスク**: 外部要因（レビュー待ち、他タスクの完了待ち、仕様未確定など）で着手できない場合は、`backlog task edit --append-notes` で「何が解消すれば着手できるか」を明記する。理由が書かれていれば、次回セッションでその要因が解消したかどうかを自分で判断して再開できる。
- **次に着手すべきタスクが自明でない場合**: 優先順位は次の基準で判断する。
  1. ユーザー向けの不具合（GitHub Issues）が未対応なら最優先
  2. 着手可能な backlog タスクのうち、他の作業をブロックしているもの
  3. 着手可能な backlog タスクのうち、着手順（登録順・依存関係）が早いもの
  この基準で決められない場合のみユーザーに確認する。
- **Notes に否定的な結論が記録されたタスク**: 「実施非推奨」「前提が誤り」等が実測付きで記録されているタスクの着手を指示された場合、記載どおりに実装せず、着手前に方針（縮小版で実施 / 記載どおり実施 / 見送り）をユーザーに確認する。Notes の記録は前回の調査結果であり、起票時の Description より新しい判断であることが多い。方針が決まったら、実態に合わなくなった Acceptance Criteria も `backlog task edit --acceptance-criteria` で書き換える。
- **新しい案を出す前・起票する前に、過去の判断を探す**: `backlog/` 配下（`archive/`・`completed/` を含む）を主要な語で `rg` する。取りやめた案が見つかったら、当時の理由と、今は何が変わったかを添えて提案する（実例: `--changed-only` の案は TASK-540 で一度取りやめており、気づかずに提案した）。
- **作業を始める前に、完了したタスクを片付ける**: 作業ブランチを切ったら、着手の前に `/backlog-cleanup` を既定の `1 day` で実行し、完了から 1 日たったタスクを `completed/` へ移す。移動の結果はそのブランチのコミットに含める（このときコミットの可否は尋ねない）。ブランチを切った本人が行い、`/crew` では実装係が担当する。Rex の外で動かないときは、飛ばして報告に書く。
- **着手順は ordinal で表現しない**: 重要度は priority、順序の制約は依存で表す。ordinal は起票時に CLI が自動で振る値のままにし、`--ordinal` で調整しない。
  - **一覧は `backlog task list --sort priority` で見る。** backlog 2.x の既定は ordinal → priority → ID の順で、ordinal は起票順に振られるため、重要なタスクが下に埋もれる（実測: 2.0.4、2026-12-22）。1.x は既定が priority の降順だった。
  - **依存が残っていない To Do だけを見るなら `--ready` を足す。** 着手できない理由を Notes に書いたタスクは除かれないので、Notes も読む。
  - **着手順の制約は依存で表す。** 「A を先に片付けないと B が二度手間になる」形の順序は `backlog task edit B --dep A` で構造にする。依存なら表示順に左右されず、次のセッションが順序を復元できる（実績: TASK-485.4 --dep TASK-485.7。kind 別 capability の穴を残したまま 3 つ目のジャンプ対象を足すと、新しい kind が同じ穴を継承するため）。
- **タスク ID の採番**: `backlog/config.yml` で `check_active_branches: true` / `remote_operations: true` が有効なため、`backlog task create` は他ブランチ上のタスクも含めて次の ID を採番する。ローカルのファイル一覧より大きい ID が振られるのは正常な動作であり、衝突回避のための ID 手動指定やファイルリネームは不要。
- **タスクファイルは git 管理対象**: `backlog/` 配下（`tasks/*.md`・`milestones/`・`archive/` など）はリポジトリに含まれる。`backlog` CLI はファイルを書くだけで git 操作はしないため、未コミットのまま取り残されやすい。取り残した変更は後で「残骸だけの PR」を作り直す原因になる。
  - **backlog の変更は、そのとき行っている作業のコミットに混ぜてよい（むしろ混ぜる）。** 起票・ステータス変更・Notes 追記・完了処理・マイルストーンのアーカイブのいずれも、実装や文書変更と同じコミットに含める。PR は squash マージで運用しており、main には 1 コミットとして入る。コミットを分けても履歴上の意味はなく、分けたことで取り残しが生まれるだけである
  - **別コミットに分けるのは任意。** レビューで読みやすくなるときだけ分ける。分けないことを理由にコミットを止めたり、分け直したりしない
  - **取り残さない。** コミット前と `/pr` の直前に `git status` を見て、`backlog/` 配下の未コミットがあれば、いま作業中のブランチのコミットに含める。関係のない作業の残骸でも、専用のコミット・PR を新たに立てず、いまのブランチへ載せる
  - **backlog だけの PR を立てるのは、載せる先の実装ブランチが無いまま起票だけをするとき**に限る（実績: PR #448「chore: TASK-376 を起票する」）。実装ブランチを立てるまで手元に溜め込まない

<!-- BACKLOG.MD GUIDELINES START -->
<!-- backlog.md-instructions-version: 2.0.0 -->
## Backlog.md

This project uses Backlog.md for tasks (plans, acceptance criteria, Q&A), drafts, milestones, docs and project decisions.

- `backlog agent-instructions` — Start here for Backlog work.
- `backlog <command> --help` — Commands and options (record changes via CLI only).
<!-- BACKLOG.MD GUIDELINES END -->
