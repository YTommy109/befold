#!/usr/bin/env bash
# .app 内のすべての Mach-O が x86_64 と arm64 の両方を含むことを検査する。
# XcodeGen 2.47.0 でスキームの既定が matchRunDestination に変わり、release.yml の
# ビルドが arm64 だけになった事故（v1.27.0〜1.27.1）の再発防止。署名も起動も
# Apple Silicon では通るため、Intel Mac で起動しない限り気づけない。
# 使い方: scripts/check-app-universal.sh path/to/befold.app
set -euo pipefail
app="${1:?usage: $0 path/to/app}"
bad=0
count=0
while IFS= read -r bin; do
  file -b "$bin" | grep -q "Mach-O" || continue
  count=$((count + 1))
  archs=" $(lipo -archs "$bin") "
  for arch in x86_64 arm64; do
    [[ "$archs" == *" $arch "* ]] && continue
    echo "NG: $bin に ${arch} が無い（含まれるのは:${archs}）" >&2
    bad=1
  done
done < <(find "$app/Contents" -type f -perm +111)
if [ "$count" -eq 0 ]; then
  echo "NG: $app に Mach-O が見つからない" >&2
  exit 1
fi
[ "$bad" -eq 0 ] && echo "OK: $count 個の Mach-O がすべて x86_64 + arm64"
exit $bad
