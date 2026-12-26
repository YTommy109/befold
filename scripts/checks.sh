#!/usr/bin/env bash
set -euo pipefail

# ソースを読むだけで済む検査の一式（TASK-948.4）。pre-commit（scripts/pre-commit.sh）と
# CI（.github/workflows/checks.yml）の両方がここを呼ぶので、検査を足すときはここに 1 行足す。
# 以前は pre-commit と CI がそれぞれ別の一覧を持っており、CI に無い検査は手元のフックを
# 通らないコミットで素通りしていた。
#
# ツールチェーンの要る検査（SwiftFormat・Oxlint/Oxfmt・型グループの行数の閾値）はここに入れない。
# それぞれ CI のビルドのジョブと pre-commit が同じコマンドを呼ぶ。
#
# 各検査は判定そのものが壊れていないことを先に self-test で確かめてから本番を回す。
# 判定が壊れて何も見つけなくなった状態を、合格と取り違えないため。

ROOT="$(git rev-parse --show-toplevel)"
cd "$ROOT"
# フックから呼ばれると git が GIT_DIR / GIT_INDEX_FILE などを渡してくる。self-test が作る
# 一時リポジトリの git 操作がそれを引き継ぐと、本物のリポジトリや index に触れるので外す。
unset GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE GIT_PREFIX GIT_COMMON_DIR

# self-test のあと本番を回す検査。
checks=(
  check-no-detached-blocking.sh      # Task.detached で協調スレッドプールを塞がない（TASK-516）
  check-no-home-test-dirs.sh         # テストが実ホーム直下に一時ディレクトリを作らない（TASK-705）
  check-befoldkit-platform-free.sh   # BefoldKit の import を許可一覧で固定する（TASK-594）
  check-app-no-cli-dependency.sh     # 本体と BefoldRenderKit が BefoldCLI に依存しない（TASK-698）
  check-setting-keys.sh              # 設定の読み書きが SettingKeys を通る（TASK-945.1）
  check-optional-existential.sh      # optional の存在型を (any P)? と書く（CI の Xcode が拒否する）
  check-doc-symbols.sh               # 規約文書が名指しするシンボルが実在する
  check-doc-citations.sh             # docs/adr・docs/dev が行番号で引用しない（TASK-550）
  check-task-id-uniqueness.sh        # backlog の ID が重複しない
)

# 本番の判定を持たず、self-test だけを回すもの（道具の判定が壊れていないこと）。
self_tests=(
  analytics-query.sh                 # 解析用 D1 の読み取り専用ガード
  check-type-group-size.sh           # 型グループの行数の判定（本番の --check は checks.yml。pre-commit は警告だけ）
  check-backlog-hygiene.sh           # /pr が使う backlog 運用の判定
  worktree-reset.sh                  # 切り直しの完了判定（TASK-670）
  worktree-clean.sh                  # 削除対象の判定（TASK-905）
  crew.sh                            # 係の二重起動と、終了してよいかの判定（TASK-966）
  befold-defaults.sh                 # befold の設定の退避と復元の判定
)

# ここで回さない check-*.sh と、その置き場。新しく check-*.sh を足したら、上の 2 つか
# ここのどれかに載せる。どこにも無いと下で落とす（足したのに誰も回さない形を防ぐ）。
elsewhere=(
  check-app-rpath-frameworks.sh      # ビルド済みの .app を見る（release.yml）
  check-app-universal.sh             # 同上
  check-destructive-migrations.sh    # 配布サイトの D1 のマイグレーション（site*.yml）
  check-pending-migrations.sh        # 同上
  check-yomiyasu.sh                  # .md の編集時フック（.claude/settings.json）
)

unlisted=()
for path in scripts/check-*.sh; do
  name=$(basename "$path")
  case " ${checks[*]} ${self_tests[*]} ${elsewhere[*]} " in
    *" $name "*) ;;
    *) unlisted+=("$name") ;;
  esac
done
if [ "${#unlisted[@]}" -gt 0 ]; then
  echo "エラー: scripts/checks.sh のどの一覧にも無い検査があります: ${unlisted[*]}" >&2
  exit 1
fi

run() {
  echo "== $*"
  "$@"
}

for script in "${checks[@]}"; do
  run "scripts/$script" --self-test
  run "scripts/$script"
done
for script in "${self_tests[@]}"; do
  run "scripts/$script" --self-test
done
echo "checks.sh: すべての検査を通過しました"
