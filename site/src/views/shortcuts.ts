/**
 * キーボードショートカット。macOS 標準の編集系（⌘C・⌘Q など）は載せず、
 * befold の操作に関わるものを載せる。
 *
 * 実装（MainMenuBuilder*.swift）とのずれは test/shortcuts.test.ts が検知する。
 */
export const SHORTCUTS: { keys: string; ja: string; en: string }[] = [
  { keys: '⌘N', ja: '新しいウィンドウを開く', en: 'Open a new window' },
  { keys: '⌘T', ja: '空のタブを開く', en: 'Open a blank tab' },
  { keys: '⌘O', ja: 'ファイル / フォルダを開く', en: 'Open a file or folder' },
  {
    keys: '⌘P',
    ja: 'Quick Open（ファイル名のあいまい検索）',
    en: 'Quick Open (fuzzy filename search)',
  },
  { keys: '⌘S', ja: 'サイドバーの表示 / 非表示', en: 'Show or hide the sidebar' },
  {
    keys: '⌘[ / ⌘]',
    ja: '前 / 次に読んだファイルへ',
    en: 'Go to the previously / next viewed file',
  },
  {
    keys: '⌘U',
    ja: 'レンダリング表示とソース表示の切替',
    en: 'Toggle between rendered and source view',
  },
  {
    keys: '⌘1 / ⌘2 / ⌘3',
    ja: 'レンダリング / ソースの切替と、差分表示のオン・オフ',
    en: 'Switch between rendered and source view, and turn the diff on or off',
  },
  {
    keys: '⌘\\',
    ja: '差分レイアウトの上下・左右切替',
    en: 'Toggle the diff layout between stacked and side by side',
  },
  { keys: '⌘L', ja: 'ソース表示の行番号', en: 'Toggle line numbers in source view' },
  { keys: '⌘D', ja: 'ブックマークの追加 / 解除', en: 'Add or remove a bookmark' },
  { keys: '⇧⌘D', ja: 'ブックマークの編集', en: 'Edit bookmarks' },
  {
    keys: '⌘F / ⌘G / ⇧⌘G',
    ja: 'ページ内検索 / 次を検索 / 前を検索',
    en: 'Find in page / find next / find previous',
  },
  {
    keys: '⇧⌘F',
    ja: '文書内ジャンプ（見出し・定義・変更箇所を前後に移動）',
    en: 'Jump within the document (step through headings, definitions or changes)',
  },
  { keys: '⌘0 / ⌘+ / ⌘-', ja: '実寸 / 拡大 / 縮小', en: 'Actual size / zoom in / zoom out' },
  { keys: '⌃⌘H', ja: '隠しファイルの表示', en: 'Show hidden files' },
  { keys: '⌃⌘G', ja: '変更されたファイルのみ表示', en: 'Show changed files only' },
  { keys: '⌃⌘T', ja: 'サイドバーのツリー表示切替', en: 'Toggle the sidebar tree view' },
  { keys: '⌃⌘F', ja: 'フルスクリーン', en: 'Enter full screen' },
  {
    keys: '⌘W',
    ja: 'タブ（最後の 1 つならウィンドウ）を閉じる',
    en: 'Close the tab (or the window, if it is the last tab)',
  },
  { keys: '⇧⌘P', ja: '印刷 / PDF として保存', en: 'Print or save as PDF' },
  {
    keys: '⌘← / ⌘→',
    ja: 'サイドバーと本文のフォーカスを行き来',
    en: 'Move focus to the sidebar / the content',
  },
]
