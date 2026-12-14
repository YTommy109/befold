#!/usr/bin/env bash
set -euo pipefail

# 設定の読み書きが型付きのキー定義(`SettingKeys`)を通っていることを確認する(TASK-945.1)。
#
# なぜ機械で止めるか:
# ストアが `defaults.bool(forKey: "X")` のように直に読むと、「未設定」と「false」の区別・
# 既定値・知らない値の扱いが呼び手ごとにばらける(実測で 6 通り以上あった)。キー名も
# 文字列リテラルとして散り、重複や廃止キーの再利用が grep でしか見つからない。
# 次の 5 点を固定する。
#   (a) 本番コードで UserDefaults 流の読み書き(`bool(forKey:` / `object(forKey:` /
#       `.set(…, forKey:` など)を使うのは、許可したファイルだけ
#   (b) `UserDefaults.standard` / `UserDefaults(suiteName:)` を名指しするのは許可したファイルだけ
#   (c) 宣言ファイル 2 つのキー名に重複が無く、`SettingsMigration` の廃止キー一覧(`retired…Keys`)とも衝突しない
#   (d) テスト用の `InMemoryKeyValueStorage` を本番コードが使わない(使うと設定が保存されない)
#   (e) 窓の設定の保存値(`WindowDefault` と、それを組み合わせる `SidebarDisplayDefaults` /
#       `WindowFrameStore`)を作るのは許可したファイルだけ(TASK-945.2)。保存値は生成時に 1 回
#       読んで覚えるので、同じキーで 2 つ目を作ると窓に届く値が黙ってずれる
#   (f) `BookmarkStore(storage:` を作るファイルは、同じファイルで `SettingsMigration.run(on:` も呼ぶ
#       (TASK-945.4)。移行はストアの init の外にあるので、前置きを忘れると旧形式の利用者の
#       ブックマークが空で読まれる
#
# `forKey:` 全般は禁じない。Codable の `decode(_:forKey:)`、辞書の `removeValue(forKey:)`、
# KVC は本番で正当に使われている。
#
# grep / perl で検索する(rg は GitHub Actions の ubuntu ランナーに入っていない)。

ROOT="$(git rev-parse --show-toplevel)"
APP="BefoldApp"
SOURCES=(befold BefoldCore BefoldKit BefoldRenderKit BefoldCLI BefoldQuickLook befold-cli BefoldPDFProbe)

# (a) の許可。キー値プロトコルとその実装、廃止キーの削除(`SettingsMigration` がキー名で消すため)、
# AppKit の autosave キー(AppKit が書く値の有無を見るだけで、befold の設定ではない)。
ACCESS_ALLOWED='/(KeyValueStorage|InMemoryKeyValueStorage|SettingKey|SettingKeys|SettingKeys\+App|SettingsMigration|ViewerSplitViewController)\.swift:'
# (b) の許可。AppDelegate が唯一の置き場を作って AppStores へ渡す。アップデート確認は AppStores より前に
# 起動する。CLI は GUI と同じ領域を suiteName で指す。AppKit の autosave は上と同じ理由。
INSTANCE_ALLOWED='/(AppDelegate|AppUpdaterController|BefoldCLICommand|ViewerSplitViewController)\.swift:'

ACCESS_PATTERN='(\.|^|[^A-Za-z_])((bool|string|stringArray|double|float|integer|dictionary|data|array|url|object|removeObject)\(forKey:|set\([^)]*,[[:space:]]*forKey:)'
INSTANCE_PATTERN='UserDefaults(\.standard|\(suiteName:)'
# (e) の許可。AppStores が 1 つずつ作り、組み合わせる 2 型は自分の中でだけ WindowDefault を作る。
WINDOW_DEFAULT_ALLOWED='/(AppStores|SidebarDisplayDefaults|WindowFrameStore)\.swift:'
WINDOW_DEFAULT_PATTERN='(WindowDefault|SidebarDisplayDefaults|WindowFrameStore)\(storage:'

grep_sources() {
  local pattern="$1" base="$2"
  shift 2
  local dirs=()
  for d in "$@"; do [[ -d "$base/$d" ]] && dirs+=("$base/$d"); done
  [[ ${#dirs[@]} -eq 0 ]] && return 0
  grep -rnE --include='*.swift' --exclude-dir='.build' "$pattern" "${dirs[@]}" 2>/dev/null \
    | grep -vE ':[0-9]+:[[:space:]]*//' || true
}

find_access_violations() {
  grep_sources "$ACCESS_PATTERN" "$1" "${SOURCES[@]}" | grep -vE "$ACCESS_ALLOWED" || true
}

find_instance_violations() {
  grep_sources "$INSTANCE_PATTERN" "$1" "${SOURCES[@]}" | grep -vE "$INSTANCE_ALLOWED" || true
}

find_test_storage_violations() {
  grep_sources 'InMemoryKeyValueStorage' "$1" "${SOURCES[@]}" | grep -vE '/InMemoryKeyValueStorage\.swift:' || true
}

find_window_default_violations() {
  grep_sources "$WINDOW_DEFAULT_PATTERN" "$1" "${SOURCES[@]}" | grep -vE "$WINDOW_DEFAULT_ALLOWED" || true
}

find_unmigrated_bookmark_stores() {
  local f
  grep_sources 'BookmarkStore\(storage:' "$1" "${SOURCES[@]}" | cut -d: -f1 | sort -u | while read -r f; do
    grep -q 'SettingsMigration\.run(on:' "$f" || echo "$f"
  done
}

# 宣言の第 1 引数(キー名)を拾う。宣言が改行をまたぐ形(`.rawRepresentable(\n "X", …`)も拾う。
declared_key_names() {
  perl -0ne 'while (/static let \w+\s*=\s*[^(]*\(\s*"([^"]+)"/g) { print "$1\n" }' "$@"
}

retired_key_names() {
  perl -0ne 'while (/retired\w*Keys\s*=\s*\[(.*?)\]/sg) { my $b = $1; while ($b =~ /"([^"]+)"/g) { print "$1\n" } }' "$1"
}

find_key_violations() {
  local kit="$1" app="$2" stores="$3"
  declared_key_names "$kit" "$app" | sort | uniq -d | sed 's/^/重複したキー名: /'
  comm -12 <(declared_key_names "$kit" "$app" | sort -u) <(retired_key_names "$stores" | sort -u) \
    | sed 's/^/廃止キーと同じ名前: /'
}

if [[ "${1:-}" == "--self-test" ]]; then
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT
  fail() { echo "self-test 失敗: $1" >&2; exit 1; }
  mkdir -p "$tmp/befold/App" "$tmp/BefoldCore" "$tmp/BefoldKit"

  # (a) 違反: 型付きの読み・生の読み・書き・削除。許可: コメント、Codable、辞書、許可ファイル。
  for line in 'let x = defaults.bool(forKey: "A")' 'defaults.object(forKey: "A")' \
    'defaults.set(true, forKey: "A")' 'defaults.removeObject(forKey: "A")' 'd.stringArray(forKey: k)'; do
    printf '%s\n' "$line" > "$tmp/befold/App/Store.swift"
    [[ -n "$(find_access_violations "$tmp")" ]] || fail "'$line' を検知できていない"
  done
  cat > "$tmp/befold/App/Store.swift" <<'EOS'
// defaults.bool(forKey: "A") はコメントなので許可
let v = try container.decode(Int.self, forKey: .count)
dict.removeValue(forKey: key)
storage.set(true, for: SettingKeys.flag)
EOS
  printf 'storage.removeObject(forKey: key)\n' > "$tmp/BefoldCore/SettingsMigration.swift"
  [[ -z "$(find_access_violations "$tmp")" ]] || fail "許可ケースで (a) が鳴っている: $(find_access_violations "$tmp")"

  # (b) 違反: standard と suiteName。許可: AppStores。
  printf 'let s = UserDefaults.standard\n' > "$tmp/befold/App/Store.swift"
  [[ -n "$(find_instance_violations "$tmp")" ]] || fail "UserDefaults.standard を検知できていない"
  printf 'let s = UserDefaults(suiteName: "x")\n' > "$tmp/befold/App/Store.swift"
  [[ -n "$(find_instance_violations "$tmp")" ]] || fail "UserDefaults(suiteName:) を検知できていない"
  printf 'extension UserDefaults: KeyValueStorage {}\n' > "$tmp/befold/App/Store.swift"
  printf 'let stores = AppStores(storage: UserDefaults.standard)\n' > "$tmp/befold/App/AppDelegate.swift"
  [[ -z "$(find_instance_violations "$tmp")" ]] || fail "許可ケースで (b) が鳴っている"

  # (d) 本番コードでの InMemoryKeyValueStorage。定義ファイルは許可。
  printf 'let s = InMemoryKeyValueStorage()\n' > "$tmp/befold/App/Store.swift"
  [[ -n "$(find_test_storage_violations "$tmp")" ]] || fail "本番コードの InMemoryKeyValueStorage を検知できていない"
  printf 'struct A {}\n' > "$tmp/befold/App/Store.swift"
  printf 'public final class InMemoryKeyValueStorage {}\n' > "$tmp/BefoldKit/InMemoryKeyValueStorage.swift"
  [[ -z "$(find_test_storage_violations "$tmp")" ]] || fail "定義ファイルで (d) が鳴っている"

  # (e) 許可ファイルの外で保存値を作る。AppStores は許可。
  printf 'let d = WindowDefault(storage: storage, key: SettingKeys.flag)\n' > "$tmp/befold/App/Store.swift"
  [[ -n "$(find_window_default_violations "$tmp")" ]] || fail "許可ファイルの外の WindowDefault を検知できていない"
  printf 'let d = WindowFrameStore(storage: storage)\n' > "$tmp/befold/App/Store.swift"
  [[ -n "$(find_window_default_violations "$tmp")" ]] || fail "許可ファイルの外の WindowFrameStore を検知できていない"
  printf 'struct A {}\n' > "$tmp/befold/App/Store.swift"
  printf 'let d = WindowDefault(storage: storage, key: SettingKeys.flag)\n' > "$tmp/befold/App/AppStores.swift"
  [[ -z "$(find_window_default_violations "$tmp")" ]] || fail "AppStores で (e) が鳴っている"

  # (f) 移行を前置きしない BookmarkStore の生成。前置きしていれば許可。
  printf 'let b = BookmarkStore(storage: storage)\n' > "$tmp/befold/App/Store.swift"
  [[ -n "$(find_unmigrated_bookmark_stores "$tmp")" ]] || fail "移行を前置きしない BookmarkStore を検知できていない"
  printf 'SettingsMigration.run(on: storage)\nlet b = BookmarkStore(storage: storage)\n' > "$tmp/befold/App/Store.swift"
  [[ -z "$(find_unmigrated_bookmark_stores "$tmp")" ]] || fail "移行を前置きした BookmarkStore で (f) が鳴っている"
  printf 'struct A {}\n' > "$tmp/befold/App/Store.swift"

  # (c) 重複(改行をまたぐ宣言を含む)と廃止キーとの衝突。
  cat > "$tmp/kit.swift" <<'EOS'
    public static let a = AppSetting<Bool>.bool("Alpha", default: false)
EOS
  cat > "$tmp/app.swift" <<'EOS'
    static let b = WindowDefaultSetting<Mode>.rawRepresentable(
        "Alpha", default: .first
    )
    static let c = AppSetting<Bool>.bool("Retired", default: false)
EOS
  cat > "$tmp/stores.swift" <<'EOS'
    static let retiredDisplayStateKeys = [
        "Retired",
        "Other",
    ]
    static let retiredLaterKeys = ["Later"]
EOS
  out="$(find_key_violations "$tmp/kit.swift" "$tmp/app.swift" "$tmp/stores.swift")"
  [[ "$out" == *"重複したキー名: Alpha"* ]] || fail "改行をまたぐ宣言の重複を検知できていない: $out"
  [[ "$out" == *"廃止キーと同じ名前: Retired"* ]] || fail "廃止キーとの衝突を検知できていない: $out"
  printf '    static let d = AppSetting<Bool>.bool("Later", default: false)\n' >> "$tmp/kit.swift"
  out="$(find_key_violations "$tmp/kit.swift" "$tmp/app.swift" "$tmp/stores.swift")"
  [[ "$out" == *"廃止キーと同じ名前: Later"* ]] || fail "2 つ目の段の廃止キーとの衝突を検知できていない: $out"
  sed -i.bak '/"Later"/d' "$tmp/kit.swift"
  sed -i.bak 's/"Alpha", default/"Beta", default/; s/"Retired"/"Current"/' "$tmp/app.swift"
  [[ -z "$(find_key_violations "$tmp/kit.swift" "$tmp/app.swift" "$tmp/stores.swift")" ]] \
    || fail "重複の無い宣言で (c) が鳴っている"
  [[ "$(declared_key_names "$tmp/kit.swift" "$tmp/app.swift" | wc -l | tr -d ' ')" == 3 ]] \
    || fail "宣言の数え方がずれている"

  echo "self-test: OK"
  exit 0
fi

status=0
access="$(find_access_violations "$ROOT/$APP")"
if [[ -n "$access" ]]; then
  echo "設定の読み書きは SettingKeys のキーを通す(storage.value(_:) / storage.set(_:for:))。直に読み書きしている箇所:" >&2
  printf '%s\n' "$access" >&2
  status=1
fi
instance="$(find_instance_violations "$ROOT/$APP")"
if [[ -n "$instance" ]]; then
  echo "UserDefaults.standard / UserDefaults(suiteName:) は AppStores で 1 度だけ作り、ストアへは KeyValueStorage として渡す:" >&2
  printf '%s\n' "$instance" >&2
  status=1
fi
test_storage="$(find_test_storage_violations "$ROOT/$APP")"
if [[ -n "$test_storage" ]]; then
  echo "InMemoryKeyValueStorage はテスト用(書いた設定が保存されない)。本番コードは AppStores.storage を受け取る:" >&2
  printf '%s\n' "$test_storage" >&2
  status=1
fi
window_defaults="$(find_window_default_violations "$ROOT/$APP")"
if [[ -n "$window_defaults" ]]; then
  echo "窓の設定の保存値は AppStores で 1 つだけ作り、束から受け取る(同じキーで 2 つ作ると覚えた値がずれる):" >&2
  printf '%s\n' "$window_defaults" >&2
  status=1
fi
unmigrated="$(find_unmigrated_bookmark_stores "$ROOT/$APP")"
if [[ -n "$unmigrated" ]]; then
  echo "BookmarkStore を作る前に SettingsMigration.run(on:) で移行を済ませる(同じファイルで呼ぶ):" >&2
  printf '%s\n' "$unmigrated" >&2
  status=1
fi
keys="$(find_key_violations "$ROOT/$APP/BefoldCore/SettingKeys.swift" "$ROOT/$APP/befold/App/SettingKeys+App.swift" "$ROOT/$APP/BefoldCore/SettingsMigration.swift")"
if [[ -n "$keys" ]]; then
  printf '%s\n' "$keys" >&2
  status=1
fi
count="$(declared_key_names "$ROOT/$APP/BefoldCore/SettingKeys.swift" "$ROOT/$APP/befold/App/SettingKeys+App.swift" | wc -l | tr -d ' ')"
if [[ "$count" -eq 0 ]]; then
  echo "SettingKeys の宣言を 1 件も拾えていない(宣言の書き方が変わった?)" >&2
  status=1
fi
exit "$status"
