import { READING_SECTION } from './feature-section-reading'
import { FEATURES, MORE_FEATURES, type Feature } from './feature-summaries'
import type { Localized } from './i18n'

/**
 * トップと共有する説明を英語の見出しで引く。**見つからなければ読み込み時に throw する。**
 * トップ側（TASK-939）で項目を消す・改題したときに、/features から黙って消えるのを防ぐ。
 */
function pick(features: Feature[], title: string): Feature {
  const found = features.find((feature) => feature.en[0] === title)
  if (found === undefined)
    throw new Error(`FEATURE_SECTIONS: 共有の機能説明「${title}」が見つからない`)
  return found
}

/** 詳細ページの機能説明の 1 節。見出しと、その下に並べる項目。 */
export type FeatureSection = {
  heading: Localized
  /** images は説明の下に並べるスクリーンショット（撮影は scripts/capture-screenshots.applescript）。 */
  items: (Feature & { images?: { src: string; alt: Localized }[] })[]
}

/**
 * 詳細ページだけが描画する機能の説明。トップ（FEATURES / MORE_FEATURES）より具体的に、
 * 操作と挙動まで書く（TASK-938。トップは TASK-939 で簡潔にし、網羅はこちらが受け持つ）。
 *
 * 本文のショートカットは test/shortcuts.test.ts が、拡張子らしき `.xxx` は
 * test/file-types.test.ts が実装と突き合わせる。`0.2 秒` や `⌘クリック` のように
 * 書くと誤検知で落ちるので、`約 200 ミリ秒`・`Command キーを押しながらクリック` と書く。
 */
export const FEATURE_SECTIONS: FeatureSection[] = [
  READING_SECTION,
  {
    heading: { ja: 'git の差分', en: 'Git Diffs' },
    items: [
      {
        ja: [
          '差分のオン・オフ',
          'git 管理下のファイルで ⌘3 を押すと差分を重ねる。差分はレンダリング / ソースの切替とは独立していて、⌘1 / ⌘2 で表示を切り替えても、その種別が対応していれば差分は残る。ツールバーでは差分ボタンで同じ切り替えができる。変更の無いファイルでは差分を選べない',
        ],
        en: [
          'Diff On / Off',
          'In a git repository, ⌘3 lays the diff over the file. The diff is independent of rendered / source: switch with ⌘1 / ⌘2 and it stays on as long as that view supports it. The diff button in the toolbar does the same. Files with no changes have no diff to show',
        ],
      },
      {
        ja: [
          'ソースの差分',
          '削除行と追加行を並べ、変更された行の中は単語単位でハイライトする。⌘\\ またはツールバーのレイアウトボタンで、上下に並べる表示と左右に並べる表示を切り替える',
        ],
        en: [
          'Source Diff',
          'Removed and added lines are shown together, with word-level highlights inside changed lines. ⌘\\ or the layout button in the toolbar switches between stacked and side-by-side',
        ],
      },
      {
        ja: [
          'レンダリングしたままの差分',
          'Markdown はレンダリング表示のまま、見出し・段落・表などトップレベルのブロック単位で、CSV/TSV はテーブル表示のまま、レコード（行）単位で、削除と追加を色分けして並べる。図や表を描いたまま、何が変わったかを読める',
        ],
        en: [
          'Diffs in the Rendered View',
          'Markdown keeps its rendered look and marks removed and added top-level blocks — headings, paragraphs, tables; CSV/TSV keeps its table and marks removed and added records. You read what changed with the diagrams and tables still drawn',
        ],
        images: [
          {
            src: '/images/screenshot-12.png',
            alt: {
              ja: 'Markdown のレンダリング差分。削除した段落と表が赤、追加した段落・Mermaid の図・表が緑のブロックで並ぶ',
              en: 'A rendered Markdown diff, with the removed paragraph and table in red blocks and the added paragraph, Mermaid diagram and table in green blocks',
            },
          },
          {
            src: '/images/screenshot-13.png',
            alt: {
              ja: 'CSV のテーブル差分。削除したレコードが赤、追加したレコードが緑の行になっている',
              en: 'A CSV table diff, with removed records as red rows and added records as green rows',
            },
          },
        ],
      },
      {
        ja: [
          '比較基準の切り替え',
          '差分とバッジの比較基準を「このブランチの変更」（コミット済みの分も含む）「作業中の変更」から選べる。親ブランチが別にあるときは「スタック全体の変更」も選べ、gh-stack の stacked PR ではスタックファイルから親ブランチを解決する。サイドバーヘッダーのメニューか表示メニューから切り替え、ウィンドウごとに効く',
        ],
        en: [
          'Switchable Comparison Target',
          'Choose what diffs and badges compare against: “Changes in this branch” (committed work included) or “Working changes”, plus “Changes in the whole stack” when the branch has a separate parent — for gh-stack stacked PRs the parent comes from the stack file. Switch from the sidebar header menu or the View menu; the choice applies per window',
        ],
      },
      {
        ja: [
          '変更ファイルがわかるサイドバー',
          '変更のあったファイルに 1 文字と色のバッジが付き、フォルダーには配下の変更が集約される。ステージ済み・未ステージ・未追跡・ブランチでコミット済みを見分けられる。⌃⌘G で変更ファイルだけに絞り込むと、ツリー表示では変更ファイルの祖先フォルダーが自動で展開され、PR の画面のように全階層の変更を一覧できる',
        ],
        en: [
          'A Sidebar That Knows Your Changes',
          'Changed files carry a one-letter colored badge, and folders roll up the changes beneath them. Staged, unstaged, untracked and committed-on-branch are told apart. ⌃⌘G narrows the list to changed files, and in tree view the folders above them open automatically, so every change is listed at once like a pull request',
        ],
      },
    ],
  },
  {
    heading: { ja: 'ファイルを行き来する', en: 'Moving Between Files' },
    items: [
      pick(FEATURES, 'Quick Open (⌘P)'),
      {
        ja: [
          'サイドバー',
          '⌘S で表示を切り替え、表示状態はウィンドウごとに保たれる。一覧とツリー（⌃⌘T）、フォルダー優先と名前順の並び、名前での絞り込み、⌃⌘H で隠しファイルの表示に対応する。右クリックのメニューから新しいタブ・新しいウィンドウ・スライドモードで開く、パスや GitHub / GitLab / Bitbucket のリンクをコピーする、Finder で表示する、ができる',
        ],
        en: [
          'Sidebar',
          '⌘S shows or hides it, and the choice is kept per window. List or tree view (⌃⌘T), folders-first or alphabetical sorting, filtering by name, and ⌃⌘H for hidden files. The context menu opens a file in a new tab, a new window or Slide Mode, copies its path or a GitHub / GitLab / Bitbucket link, and reveals it in Finder',
        ],
      },
      {
        ja: [
          'フォルダー一覧',
          'フォルダーを開く（befold コマンド・Finder・Dock・最近使った項目から）と、新しいウィンドウにその一覧を表示する。ヘッダーには項目数が、各行には変更日・サイズ・種類が出る。同じフォルダーをもう一度開くと既存のウィンドウを前面に出す。サイドバーの一覧表示でフォルダーに入る・上へ戻ると、中のファイルを勝手に開かず、そのフォルダーの一覧を表示する',
        ],
        en: [
          'Folder Listings',
          'Opening a folder — from the befold command, Finder, the Dock or Recent Items — shows its listing in a new window, with the item count in the header and each row’s modified date, size and kind. Opening the same folder again brings that window forward. Stepping into or out of a folder in the sidebar list shows that folder’s listing instead of opening a file inside it',
        ],
        images: [
          {
            src: '/images/screenshot-14.png',
            alt: {
              ja: 'フォルダーを開いたウィンドウ。ヘッダーに項目数が、各行に変更日・サイズ・種類が並ぶ',
              en: 'A folder opened in its own window, with the item count in the header and each row’s modified date, size and kind',
            },
          },
        ],
      },
      {
        ja: [
          '履歴とリンクをたどる',
          'Command キーを押しながらクリックすると、リンクや本文中のファイル参照を開く。⌘[ / ⌘] とトラックパッドの 2 本指スワイプで、読んだファイルや訪れたフォルダーを行き来できる',
        ],
        en: [
          'Follow Links & History',
          'Command-click a link or a file reference in the text to open it. ⌘[ / ⌘] or a two-finger trackpad swipe moves back and forth through the files and folders you visited',
        ],
      },
      pick(MORE_FEATURES, 'Git-Aware Link Resolution'),
      pick(MORE_FEATURES, 'Recent Repositories'),
      {
        ja: [
          'ブックマーク',
          '⌘D でよく開くファイルを登録・解除し、ブックマークメニューから開き直す。⇧⌘D のブックマーク管理では別名を付け、フォルダー風の階層で整理し、Finder からのドラッグ&ドロップでも追加できる',
        ],
        en: [
          'Bookmarks',
          '⌘D adds or removes a file you open often, and the Bookmarks menu reopens it. In the Bookmark Editor (⇧⌘D) you can rename entries, group them into folders, and add files by dragging them in from Finder',
        ],
      },
    ],
  },
  {
    heading: { ja: 'ウィンドウとタブ', en: 'Windows & Tabs' },
    items: [
      {
        ja: [
          'ブラウザーと同じ感覚のタブ',
          'macOS ネイティブのタブを使う。⌘T で空のタブを開き、⌘W でそのタブだけを閉じる。空のタブからファイルを開くと（ドロップ・Quick Open・最近使った項目・サイドバーのどれでも）、そのタブの位置で置き換わる。空のタブにもウィンドウのサイドバーが表示される。⌘N は独立した新しいウィンドウを開く。そこでブックマークや最近使った項目を選ぶと、別のウィンドウで開いているファイルも新しいウィンドウの中で開く。文書が 1 つだけのウィンドウではタブバーを既定で隠し、表示メニューで切り替えた設定は記憶される',
        ],
        en: [
          'Tabs That Work Like a Browser',
          'Native macOS tabs. ⌘T opens a blank tab and ⌘W closes just that tab. Opening a file from a blank tab — by drop, Quick Open, Recent Items or the sidebar — replaces the blank tab in place, and the window’s sidebar shows in blank tabs too. ⌘N opens a separate new window; pick a bookmark or a recent item there and it opens in that window, even if the file is already open in another one. A window with a single document hides the tab bar by default; toggle it from the View menu and the choice is remembered',
        ],
      },
      {
        ja: [
          '複数ファイルのドロップ',
          'Finder から複数のファイルをドロップすると、対応形式のファイルをそれぞれタブで、ドロップした順に開く。同じウィンドウで開いているファイルのタブは重複して作らない',
        ],
        en: [
          'Drop Several Files',
          'Drop several files from Finder and each supported file opens in its own tab, in the order dropped. Files already open in that window are not opened twice',
        ],
      },
      {
        ja: [
          'セッション復元',
          '前回のウィンドウとタブの構成を次回起動時に自動で復元する。表示モードとスクロール位置もファイルごとに記憶する',
        ],
        en: [
          'Session Restore',
          'Your previous windows and tabs come back on the next launch, and the view mode and scroll position are remembered per file',
        ],
      },
      pick(MORE_FEATURES, 'Slide Windows'),
      {
        ja: [
          '印刷 / PDF として保存',
          '⇧⌘P で文書全体を印刷する。PDF に保存するときの既定のファイル名は文書名になる',
        ],
        en: [
          'Print / Save as PDF',
          '⇧⌘P prints the whole document; when saving as PDF the file name defaults to the document’s name',
        ],
      },
      {
        ja: [
          'アプリ',
          '日本語と英語に対応し、Apple シリコンと Intel の Mac でネイティブに動く。新しいバージョンが出ると通知し、ワンクリックで更新できる。ヘルプメニューから機能ガイド・ショートカット一覧・AI コーディングエージェントと使うためのガイドを開ける',
        ],
        en: [
          'The App',
          'English and Japanese, running natively on Apple silicon and Intel Macs. New versions are announced in the app and install with one click. The Help menu has a feature guide, a shortcut reference and a guide to using befold with AI coding agents',
        ],
      },
    ],
  },
  {
    heading: { ja: 'Finder とターミナルから', en: 'From Finder & the Terminal' },
    items: [
      {
        ja: [
          'QuickLook',
          'QuickLook 拡張を同梱している。Finder でファイルを選んでスペースキーを押すだけで、アプリを開かずに Mermaid・Markdown・CSV/TSV・HTML・SVG・ソースコードをレンダリングした状態で表示できる',
        ],
        en: [
          'QuickLook',
          'befold ships a QuickLook extension: select a file in Finder and press Space to see Mermaid, Markdown, CSV/TSV, HTML, SVG or source code rendered, without opening the app',
        ],
      },
      {
        ja: [
          'ターミナルから',
          'アプリのメニューの「コマンドラインツールをインストール」で befold コマンドが使えるようになる。befold path/... で渡したパスをそれぞれのウィンドウで開き、フォルダーなら一覧を開く。パスと一緒に --sidebar / --no-sidebar、--source / --preview / --diff、--line-numbers / --no-line-numbers、--sort folders-first|alphabetical、--hidden-files / --no-hidden-files、--changed-only / --no-changed-only（Git リポジトリで、サイドバーを変更のあるファイルと、それを含むフォルダーだけに絞る）、--new-window（開いているウィンドウを使い回さない）を指定できる。--line N はソース表示で N 行目を出し、--diff に --compare parent-branch|default-branch|head を添えると比較基準を選べる。ウィンドウを開かない --check（開けるかだけを確かめる）と --bookmark（開かずにブックマークへ追加する）もある。終了コードは成功 0・失敗 1・引数の誤り 64',
        ],
        en: [
          'From the Terminal',
          '“Install Command Line Tool” in the app menu adds the befold command. befold path/... opens each path in its own window, and a folder as a listing. Alongside the paths you can pass --sidebar / --no-sidebar, --source / --preview / --diff, --line-numbers / --no-line-numbers, --sort folders-first|alphabetical, --hidden-files / --no-hidden-files, --changed-only / --no-changed-only (in a Git repository, show only changed files and the folders containing them in the sidebar) and --new-window (don’t reuse an open window). --line N opens the source view at line N, and --compare parent-branch|default-branch|head next to --diff picks the comparison base. --check (only report whether a file can be opened) and --bookmark (add to bookmarks without opening) open no window. Exit codes: 0 on success, 1 on failure, 64 on invalid arguments',
        ],
      },
    ],
  },
  {
    heading: { ja: '安全に読める', en: 'Safe to Open' },
    items: [
      {
        ja: [
          '文書を送信しない',
          '描画はすべて手元で行う。befold が通信するのは、アップデートの確認とダウンロードのときだけ。サーバーは利用状況の集計のためにこれらの通信を記録する（アプリのバージョン、おおよその地域など。IP アドレスそのものは保存しない）が、ファイルの中身も名前もパスも含まない',
        ],
        en: [
          'Documents Are Never Sent',
          'Everything is rendered locally. befold goes online only to check for and download updates; the server logs those requests for usage counts (app version, approximate location, no raw IP address), but they carry no file contents, names or paths',
        ],
      },
      {
        ja: [
          '文書の側からも外へ出させない',
          '描画中のページからの http(s) と ws(s) のリクエストを遮断するため、文書に埋め込まれたリモート画像・トラッキング用の画像・Web フォント・外部スクリプトは読み込まれない。開いた HTML のスクリプトは実行せず、Markdown はサニタイズしてから描く',
        ],
        en: [
          'Documents Cannot Phone Home',
          'Every http(s) and ws(s) request from the rendered page is blocked, so remote images, tracking pixels, web fonts and scripts embedded in a file are never fetched. Scripts in an opened HTML file do not run, and Markdown is sanitized before it is drawn',
        ],
      },
      {
        ja: [
          'ファイルを書き換えない',
          '開いたファイルへの書き込み経路は無い。git 連携はリポジトリを読むだけで、フックもフィルタも実行しない。アプリは Developer ID で署名・公証済みで、アップデートは署名を検証してから適用する',
        ],
        en: [
          'Files Are Never Modified',
          'befold has no write path to the files it opens, and its git integration only reads the repository — it never runs hooks or filters. The app is Developer ID signed and notarized, and updates are signature-checked before they install',
        ],
      },
    ],
  },
]
