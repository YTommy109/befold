# /run — アプリをビルドして起動する

以下の手順を実行してください。

## 1. ビルド

`swift build` は .app バンドルを生成しないため、必ず xcodebuild を使う。
`-derivedDataPath` を固定し、worktree ごとに成果物の場所がずれないようにする。

```bash
(cd BefoldApp && xcodegen generate && \
  xcodebuild build -scheme befold -configuration Debug -derivedDataPath .build/xcode -quiet)
```

ビルドに失敗した場合はエラーを報告して終了する。

## 2. 起動

```bash
open BefoldApp/.build/xcode/Build/Products/Debug/befold.app
```

引数でファイルパスが指定された場合はそのファイルを開く:

```bash
open -a BefoldApp/.build/xcode/Build/Products/Debug/befold.app <ファイルパス>
```

## 3. 完了メッセージ

アプリを起動したことを報告する。

## 補足: ログを観察したい検証時

NSLog を捕捉したい場合は `open` ではなく実行ファイルを直接起動する。
シェル終了時の SIGHUP でアプリが死ぬため **nohup + disown が必須**。

起動の前に、動作中の befold を調べる。

```bash
ps -axo pid=,comm= | grep 'befold.app/Contents/MacOS/befold$'
```

自分が起動したものが残っていれば、その PID を `kill <PID>` で止める。それ以外の befold は
自分では終了させず、ユーザーへ終了を頼む。**`pkill` や `killall` は使わない。** 名前で止めると、
ユーザーが使っているインストール版まで終了する。

```bash
nohup BefoldApp/.build/xcode/Build/Products/Debug/befold.app/Contents/MacOS/befold \
  > /tmp/befold.log 2>&1 &
echo "PID: $!"   # 止めるときに使うので控える
disown
# ファイルを開く(起動済みインスタンスに open イベントが届く)
open -a BefoldApp/.build/xcode/Build/Products/Debug/befold.app <ファイルパス>
# ログ確認
grep <パターン> /tmp/befold.log
```
