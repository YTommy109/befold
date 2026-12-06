-- scripts/capture-screenshots.applescript
--
-- befold の sample/ 配下のファイルを開き、配布サイト掲載用の
-- スクリーンショットを site/public/images/ に自動生成する。
--
-- 事前準備:
--   1. 外観(ライト/ダーク)は撮影対象ごとにこのスクリプトが切り替え、終了時に元へ戻す。
--   2. 撮影する窓(1280x800、記事用は 1512x949)が画面に収まる解像度のディスプレイを
--      使用すること。記事用の 1512x949 は論理解像度 1512x982 の画面いっぱいになる。
--   3. 初回実行時、システム設定 > プライバシーとセキュリティ > アクセシビリティ で
--      実行元(ターミナル / スクリプトエディタ)にUI操作の許可を与えること。
--   4. 撮影に使う befold.app が手元にあること。既定は /Applications/befold.app。
--      開発ビルドで撮るときは BEFOLD_APP に .app のパスを渡す
--      (例: BEFOLD_APP=BefoldApp/.build/xcode/Build/Products/Debug/befold.app)。
--      バンドル内の befold-cli を直接呼ぶので、PATH へのインストールは要らない。
--   5. 撮影対象領域に他アプリのウィンドウが重ならないようにしておくこと。
--   6. このスクリプトは befold を終了し、表示設定とセッション(開いていたタブ)を書き換えて
--      戻さない。手元の状態を残したいなら、先に
--      `defaults export com.degino.befold ~/befold-defaults.plist` で退避し、撮影後に
--      `defaults import com.degino.befold ~/befold-defaults.plist` で戻す。
--
-- 実行方法:
--   osascript scripts/capture-screenshots.applescript          -- 全部撮り直す
--   osascript scripts/capture-screenshots.applescript 7 8      -- 番号を指定した分だけ撮る
--   osascript scripts/capture-screenshots.applescript usecase-review-diff  -- 名前で指定する
--
-- 出力は Retina のため 2 倍のピクセルで撮れる。掲載サイズ(窓の幅)へは sips で縮める。
--
-- 番号を指定すると、その screenshot-<番号>.png だけを撮る(拡張子を除いた名前でも指定できる)。既存の画像は撮り直すたびに
-- ピクセルが変わる(アニメーションの位相・アンチエイリアス)ため、1 枚だけ足したいときに
-- 無関係な差分を出さないための指定。
--
-- git のスクリーンショット(差分表示・サイドバーのステータスバッジ)は sample/ では
-- 作れない状態(ブランチでの変更 / staged / unstaged / untracked)を必要とするため、
-- scripts/make-git-demo-repo.sh が組み立てる使い捨てリポジトリを撮る。Markdown・CSV の
-- レンダリング差分と幅の広い CSV も同じリポジトリの docs/ にある(sample/ に足すと
-- サイドバーを写す 1 番などの並びが変わるため)。
--
-- 記事用(usecase-*)の被写体:
--   - usecase-review-*: scripts/make-review-demo-repo.sh が記事執筆当時のブランチ状態を組み立てる
--   - usecase-medical-*: scripts/make-medical-sample.py の出力。Pillow と pypdf が要るため
--     このスクリプトは作らない。BEFOLD_MEDICAL_DIR に出力先(「医療費」フォルダ)を渡す
--     (既定は ${TMPDIR}/befold-medical/医療費)。
--
-- 注意: befold には前回セッション(開いていたタブ)を復元する SessionRestorer が
-- あり、`open -a` で新しいファイルを指定して起動しても前回セッションのタブと
-- 競合してどちらがフォーカスされるか不定になる。このスクリプトは各起動の直前に
-- befold のセッション関連 UserDefaults を削除し、復元対象がない状態で起動する
-- ことでこの競合を回避している。

on run argv

set befoldBundleID to "com.degino.befold"
set scriptPosixPath to POSIX path of (path to me)
set scriptsDir to do shell script "dirname " & quoted form of scriptPosixPath
set repoRoot to do shell script "dirname " & quoted form of scriptsDir
set sampleDir to repoRoot & "/sample"
set imagesDir to repoRoot & "/site/public/images"


-- 撮影対象のリポジトリ。差分とバッジの状態を毎回同じにするため撮影のたびに作り直す。
set demoRepo to do shell script quoted form of (scriptsDir & "/make-git-demo-repo.sh")

-- 右クリック(AX では出せないコンテキストメニュー)と、メニュー項目のクリックに使う。
set clickTool to scriptsDir & "/click-at.swift"

set ogpDocs to do shell script quoted form of (scriptsDir & "/make-ogp-demo-docs.sh")
set reviewRepo to do shell script quoted form of (scriptsDir & "/make-review-demo-repo.sh")
set medicalDir to do shell script "echo \"${BEFOLD_MEDICAL_DIR:-${TMPDIR:-/tmp}/befold-medical/医療費}\""

-- 終了時に戻すため、撮影前の外観を覚えておく。
tell application "System Events" to tell appearance preferences to set originalDarkMode to dark mode

-- Quick Open はリポジトリ全体を候補にするため、befold 自身のリポジトリ内の sample/ を
-- 開くと内部のパス(テストや backlog のファイル名)が候補に並んで写る。リポジトリの外へ
-- コピーした sample/ を開いて、候補を sample/ 配下だけにする。
set quickOpenSampleDir to do shell script "d=\"${TMPDIR:-/tmp}/befold-shots\"; rm -rf \"$d\"; mkdir -p \"$d\"; cp -R " & quoted form of sampleDir & " \"$d/sample\"; echo \"$d/sample\""

-- PDF 内検索のサンプル。sample/sample.pdf は cupsfilter で作ったテキスト PDF。
set pdfPath to sampleDir & "/sample.pdf"


-- 以下のアプリ全体の設定は、起動中の befold が終了時に書き戻さないよう、終えてから書く。
do shell script "pkill -x befold; sleep 1; true"

-- CSV の負の数の表記はアプリ全体の設定(CsvNegativeStyle)。既定の plain(-1,234)だと
-- 「負の数の見せ方を選べる」ことが画像から読み取れないため、撮影時だけ ▲+赤字へ固定する。
-- 桁区切り(CsvNumberGrouping)は既定で有効だが、撮影が既定値に依存しないよう明示する。
do shell script "defaults write " & befoldBundleID & " CsvNegativeStyle -string triangleRed"
do shell script "defaults write " & befoldBundleID & " CsvNumberGrouping -bool true"

-- 行番号とサイドバーの見せ方もアプリ全体の設定。撮る人の手元の設定で絵が変わらないよう固定する。
do shell script "defaults write " & befoldBundleID & " ShowLineNumbers -bool true"
do shell script "defaults write " & befoldBundleID & " SidebarLayoutMode -string tree"
do shell script "defaults write " & befoldBundleID & " SidebarSortOrder -string folders-first"
do shell script "defaults write " & befoldBundleID & " ShowHiddenFiles -bool false"

-- {ファイルのパス, 出力ファイル名, サイドバーを表示するか, Quick Open に打ち込む文字列, CLI の追加オプション, 追加操作, 外観, 窓の大きさ}
-- 追加操作: "" なし / "find:<語>" ⌘F で検索 / "comparison" サイドバーの比較基準メニューを開く /
--           "slide" サイドバーの行を右クリックして「スライドモードで開く」(スライド窓を撮る) /
--           "changedOnly" ⌃⌘G でサイドバーを変更のあるファイルだけに絞る /
--           "cmd:<キー>" ⌘<キー> を押す。差分を開いたあと表示の側を選ぶのに使う(--diff はソース側で
--           開き、CLI の --source / --preview と --diff は併用できないため。⌘1 レンダリング / ⌘2 ソース)
-- パスは "/" 始まりなら絶対パス、そうでなければ sample/ 配下として解決する。
-- 出力ファイル名に "/" を含むものはリポジトリルートからのパス(OGP の素材は site/tools/ に置く。
-- 撮った後に site/tools/README.md の手順で ogp.png を作り直す)。番号・名前での指定はファイル名部分で行う。
-- 4 番目が "" の場合は Quick Open を開かない。
-- 5 番目は befold-cli にパスと一緒に渡すオプション(--source / --diff など)。表示モードは
-- 永続化されない(TASK-565)ので、レンダリング表示以外で撮るものは毎回ここで指定する。
-- 7 番目は "dark" / "light"。8 番目は {幅, 高さ}(ポイント)。9 番目はソース差分のレイアウト
-- (SourceDiffLayout。アプリ全体の設定なので起動前に書く)。カルーセルは左右分割、記事は
-- 1 行が長く左右分割だと折り返しが増えるのでインラインで撮る。
set shotSize to {1280, 800}
set articleSize to {1512, 949}
set targets to {¬
    {"flowchart.mmd", "screenshot-1.png", true, "", "", "", "dark", shotSize, "side-by-side"}, ¬
    {"diagram.svg", "screenshot-2.png", false, "", "", "", "dark", shotSize, "side-by-side"}, ¬
    {"sample.md", "screenshot-3.png", false, "", "", "", "dark", shotSize, "side-by-side"}, ¬
    {"numeric-columns.csv", "screenshot-4.png", false, "", "", "", "dark", shotSize, "side-by-side"}, ¬
    {"example.swift", "screenshot-5.png", false, "", "", "", "dark", shotSize, "side-by-side"}, ¬
    {quickOpenSampleDir & "/sample.md", "screenshot-6.png", false, "samp", "", "", "dark", shotSize, "side-by-side"}, ¬
    {demoRepo & "/Sources/LRUCache.swift", "screenshot-7.png", false, "", "--diff", "", "dark", shotSize, "side-by-side"}, ¬
    {demoRepo & "/Sources/Metrics.swift", "screenshot-8.png", true, "", "--source", "", "dark", shotSize, "side-by-side"}, ¬
    {"presentation/09-diff.html", "screenshot-9.png", true, "", "", "slide", "dark", shotSize, "side-by-side"}, ¬
    {demoRepo & "/Sources/Metrics.swift", "screenshot-10.png", true, "", "--source", "comparison", "dark", shotSize, "side-by-side"}, ¬
    {pdfPath, "screenshot-11.png", false, "", "", "find:befold", "dark", shotSize, "side-by-side"}, ¬
    {demoRepo & "/docs/design.md", "screenshot-12.png", false, "", "--diff", "cmd:1", "dark", shotSize, "side-by-side"}, ¬
    {demoRepo & "/docs/benchmarks.csv", "screenshot-13.png", false, "", "--diff", "", "dark", shotSize, "side-by-side"}, ¬
    {quickOpenSampleDir, "screenshot-14.png", false, "", "", "", "dark", shotSize, "side-by-side"}, ¬
    {demoRepo & "/docs/benchmark-runs.csv", "screenshot-15.png", false, "", "", "", "dark", shotSize, "side-by-side"}, ¬
    {ogpDocs & "/architecture.md", "site/tools/ogp-screenshot.png", true, "", "", "", "dark", shotSize, "side-by-side"}, ¬
    {reviewRepo & "/site/src/views/shell.tsx", "usecase-review-all-files.png", true, "", "--diff", "", "light", articleSize, "inline"}, ¬
    {reviewRepo & "/site/src/views/shell.tsx", "usecase-review-changed-only.png", true, "", "--diff", "changedOnly", "light", articleSize, "inline"}, ¬
    {reviewRepo & "/site/public/templates/medical-expenses/README.md", "usecase-review-diff.png", true, "", "--diff", "cmd:2", "light", articleSize, "inline"}, ¬
    {medicalDir & "/data/medical-2026-北原芽衣.tsv", "usecase-medical-tsv.png", true, "", "", "", "dark", articleSize, "inline"}, ¬
    {medicalDir & "/receipts/2026/北原芽衣/2026-01-10_みなみ野内科クリニック_芽衣_1080.pdf", "usecase-medical-receipt.png", true, "", "", "", "dark", articleSize, "inline"}, ¬
    {medicalDir & "/README.md", "usecase-medical-readme.png", true, "", "", "", "dark", articleSize, "inline"}}

-- サイドバーの表示状態を確定させるため CLI 経由で起動する。
set appPath to do shell script "echo ${BEFOLD_APP:-/Applications/befold.app}"
set appPath to do shell script "cd " & quoted form of repoRoot & " && cd \"$(dirname " & quoted form of appPath & ")\" && echo \"$PWD/$(basename " & quoted form of appPath & ")\""
set cliPath to appPath & "/Contents/MacOS/befold-cli"
try
    do shell script "test -x " & quoted form of cliPath
on error
    error "befold-cli が " & cliPath & " に見つからない。BEFOLD_APP に .app のパスを渡す。"
end try

do shell script "mkdir -p " & quoted form of imagesDir

try
repeat with targetItem in targets
    set fileName to item 1 of targetItem
    set outputName to item 2 of targetItem
    set showSidebar to item 3 of targetItem
    set quickOpenQuery to item 4 of targetItem
    set cliOptions to item 5 of targetItem
    set extraStep to item 6 of targetItem
    set wantsDarkMode to (item 7 of targetItem) is "dark"
    set {windowWidth, windowHeight} to item 8 of targetItem
    set diffLayout to item 9 of targetItem
    -- 1280x800 は (100,100) に置く。それより大きい記事用は画面の左上に寄せる
    -- (y はメニューバーの下へ AppKit が押し下げる)。
    if windowWidth > 1280 then
        set {windowX, windowY} to {0, 0}
    else
        set {windowX, windowY} to {100, 100}
    end if

    if fileName starts with "/" then
        set filePath to fileName
    else
        set filePath to sampleDir & "/" & fileName
    end if
    if outputName contains "/" then
        set outputPath to repoRoot & "/" & outputName
        set outputName to do shell script "basename " & quoted form of outputName
    else
        set outputPath to imagesDir & "/" & outputName
    end if

    -- 引数で番号が指定されていれば、その番号の 1 枚だけを撮る。
    set shouldCapture to (count of argv) is 0
    repeat with wantedNumber in argv
        if outputName is "screenshot-" & (wantedNumber as string) & ".png" then set shouldCapture to true
        if outputName is (wantedNumber as string) & ".png" then set shouldCapture to true
    end repeat

    if shouldCapture then
    do shell script "test -e " & quoted form of filePath & " || { echo '撮影対象が無い: '" & quoted form of filePath & " >&2; exit 1; }"
    tell application "System Events" to tell appearance preferences to set dark mode to wantsDarkMode

    -- 前回起動していれば終了してクリーンな状態にする
    -- 開発ビルドと /Applications 版が並ぶと `tell application "befold"` はどちらを指すか不定なので、
    -- プロセス名で終了する。
    do shell script "pkill -x befold; sleep 1; true"

    -- SessionRestorer による前回セッション復元と競合しないよう、
    -- 起動直前にセッション関連の UserDefaults を消しておく
    do shell script "defaults delete " & befoldBundleID & " SessionOpenFilePaths > /dev/null 2>&1; " & ¬
        "defaults delete " & befoldBundleID & " SessionLayout > /dev/null 2>&1; " & ¬
        "defaults delete " & befoldBundleID & " SessionActiveFilePath > /dev/null 2>&1; true"
    -- 終了時の保存で上書きされないよう、befold を終えてから書く
    do shell script "defaults write " & befoldBundleID & " SourceDiffLayout -string " & diffLayout
    -- 「変更のあるファイルのみ」は changedOnly の操作がトグルで、終了時に保存されて次の撮影へ
    -- 持ち越すので、撮影ごとにオフから始める。
    do shell script "defaults write " & befoldBundleID & " ShowChangedFilesOnly -bool false"

    -- サイドバーの表示状態はファイルごとに永続化されるため、キーストロークの
    -- トグルでは確定しない。CLI の --sidebar / --no-sidebar を override として渡す。
    if showSidebar then
        set sidebarFlag to "--sidebar"
    else
        set sidebarFlag to "--no-sidebar"
    end if
    do shell script quoted form of cliPath & " " & sidebarFlag & " " & cliOptions & " " & quoted form of filePath
    delay 3

    tell application "System Events"
        tell process "befold"
            set position of window 1 to {windowX, windowY}
            set size of window 1 to {windowWidth, windowHeight}
        end tell
    end tell

    -- ウィンドウはファイル毎に保存されたフレームで開くため、ここでのリサイズ後に
    -- WKWebView の再レイアウトが走る。これが終わる前に screencapture すると
    -- 旧レイアウトと新レイアウトが混ざったフレームが撮れるので、長めに待つ。
    delay 3

    -- 窓の実際の矩形を撮る。画面に収まらない寸法は AppKit が切り詰めるので、
    -- 指定どおりの大きさになったかを確かめる(縮んだまま撮ると掲載側の寸法とずれる)。
    -- Quick Open のパネルも window 1 になるため、パネルを開く前のここで測る。
    tell application "System Events" to tell process "befold"
        set {wx, wy} to position of window 1
        set {ww, wh} to size of window 1
    end tell
    if ww is not windowWidth or wh is not windowHeight then
        error outputName & ": 窓が " & ww & "x" & wh & " になった(期待 " & windowWidth & "x" & windowHeight & ")。画面に収まる位置・解像度で撮る。"
    end if
    set shotRect to (wx as string) & "," & (wy as string) & "," & (ww as string) & "," & (wh as string)

    tell application "System Events" to set frontmost of process "befold" to true
    delay 2

    if cliOptions contains "--diff" then
        -- 差分は git を読んでから描画するので、描き終わるまで待つ。
        delay 3
    end if

    if quickOpenQuery is not "" then
        -- File > Quick Open。パネルは浮動なので描画が落ち着くまで待つ
        tell application "System Events" to keystroke "p" using {command down}
        delay 1
        tell application "System Events" to keystroke quickOpenQuery
        delay 2
    end if

    if extraStep starts with "find:" then
        -- ⌘F で検索を開き、語を入れて Return で最初の一致へ送る
        tell application "System Events" to keystroke "f" using {command down}
        delay 1
        tell application "System Events" to keystroke (text 6 thru -1 of extraStep)
        tell application "System Events" to key code 36
        delay 2
    else if extraStep starts with "cmd:" then
        tell application "System Events" to keystroke (text 5 thru -1 of extraStep) using {command down}
        delay 3
    else if extraStep is "changedOnly" then
        -- 表示 > 変更のあるファイルのみ(⌃⌘G)
        tell application "System Events" to keystroke "g" using {control down, command down}
        delay 2
    else if extraStep is "comparison" then
        -- サイドバーヘッダーの ▾(比較基準)。Picker の .inline メニューが窓の内側に開く。
        do shell script "/usr/bin/swift " & quoted form of clickTool & " 466 181"
        delay 2
    else if extraStep is "slide" then
        -- 09-diff.html の行を右クリック →「Open in Slide Mode」(行の右下 +75,+83 の位置)。
        -- 行の位置は AX から取る。メニュー項目の位置は表示言語に依らない並びで決まる。
        tell application "System Events" to tell process "befold"
            set theRows to rows of outline 1 of scroll area 1 of group 1 of splitter group 1 of window 1
            repeat with r in theRows
                if (name of static text 1 of UI element 1 of r) is (name of window 1) then
                    set {rx, ry} to position of r
                    set {rw, rh} to size of r
                    exit repeat
                end if
            end repeat
        end tell
        set cx to rx + 90
        set cy to ry + (rh div 2)
        do shell script "/usr/bin/swift " & quoted form of clickTool & " " & cx & " " & cy & " right"
        delay 1
        do shell script "/usr/bin/swift " & quoted form of clickTool & " " & (cx + 75) & " " & (cy + 83)
        delay 3
        -- スライド窓は 16:9 の別窓(サイドバー・ツールバー無し)。カルーセルの縦横比
        -- (1280/800)に揃えるため、窓を他の画像と同じ寸法へ広げる。
        tell application "System Events" to tell process "befold"
            set position of window 1 to {windowX, windowY}
            set size of window 1 to {windowWidth, windowHeight}
            delay 2
            set {wx, wy} to position of window 1
            set {ww, wh} to size of window 1
        end tell
        set shotRect to (wx as string) & "," & (wy as string) & "," & (ww as string) & "," & (wh as string)
    end if


    -- ポインタが窓の上に残るとツールチップが写り込むので、窓の外へ退ける
    do shell script "/usr/bin/swift " & quoted form of clickTool & " 1450 900 move"
    delay 1

    do shell script "screencapture -x -R" & shotRect & " " & quoted form of outputPath & ¬
        " && sips --resampleWidth " & windowWidth & " " & quoted form of outputPath & " >/dev/null"
    end if
end repeat

on error errorMessage number errorNumber
    tell application "System Events" to tell appearance preferences to set dark mode to originalDarkMode
    error errorMessage number errorNumber
end try

do shell script "pkill -x befold; true"
tell application "System Events" to tell appearance preferences to set dark mode to originalDarkMode

end run
