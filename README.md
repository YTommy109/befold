<!-- markdownlint-disable MD033 -->
<!-- MD033/no-inline-html: GitHub の README はヒーロー画像の中央寄せ・スクリーンショットの
     幅指定・機能一覧の折りたたみに inline HTML を要する（Markdown 記法では表現できない）。
     このファイルは GitHub の表示専用なので、ここだけ許可する。 -->

<div align="center">

# befold

**Open a file. See it rendered. Instantly.**

A native macOS viewer for Mermaid, Markdown, SVG, HTML, CSV, images, PDF, and source code —
with live reload, fuzzy file search, and git diffs.

[![Release](https://img.shields.io/github/v/release/YTommy109/befold?label=release&color=0a7)](https://befold.degino.com/download?ref=readme)
[![macOS 14.2+](https://img.shields.io/badge/macOS-14.2%2B-000?logo=apple&logoColor=fff)](#requirements)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

[**Download**](https://befold.degino.com/download?ref=readme) ·
[**Website**](https://befold.degino.com/?ref=readme) ·
[日本語 README](README.ja.md)

<img src="site/public/images/screenshot-1.png" alt="A Mermaid flowchart rendered in befold, with the file sidebar open" width="900">

</div>

---

## Why befold

Preview tools usually make you pick one: an editor plugin that only works inside that editor,
a browser tab you have to refresh by hand, or a web service you paste private files into.

befold is a standalone macOS app that just opens the file. It renders in-process, watches the
file, and repaints the moment you save — no editor, no server, no upload.

## Safe to open — everything stays local

Everything befold shows is rendered locally, and nothing about the document leaves the machine.

- **Documents are never sent anywhere.** befold goes online only to check for and download
  updates. The server logs those requests for usage counts (app version, approximate location,
  no raw IP address), but they carry no file contents, names or paths.
- **Documents cannot phone home either.** A `WKContentRuleList` blocks every `http(s)://` and
  `ws(s)://` request from the rendered page, so remote images, tracking pixels, web fonts and
  scripts embedded in a file are never fetched.
- **Scripts in an opened HTML file do not run.** Direct HTML rendering turns JavaScript off, and
  rendered Markdown goes through DOMPurify under a `script-src 'self'` policy.
- **Files are never modified.** befold has no write path to the files it opens; git integration
  reads the repository and never runs hooks or filters.

`befold.app` is Developer ID signed, notarized and stapled, and updates are verified with an Ed25519
signature. Note that befold itself is not sandboxed — the QuickLook extension is.

## Use cases

**Check what your AI coding agent just produced.**
Agents emit Mermaid diagrams and Markdown specs constantly. `befold docs/design.mmd` opens it
rendered, and every rewrite by the agent repaints the window automatically. No copy-pasting
into mermaid.live.

**Get a preview pane in a terminal-only workflow.**
If you work in Claude Code, Codex, vim, or plain shell, there is no preview pane to open.
befold is that pane: run `befold spec.md` once, park the window next to your terminal, and it
repaints on every save. It only reads the file, so it never fights your tools over it.

**Read through an unfamiliar repository.**
`⌘P` fuzzy-opens any file in the tree, `⌘+click` follows a link or file reference, and
`⌘[` / `⌘]` walk your history back and forth — the navigation you'd expect from an IDE,
in a viewer you don't have to configure.

**Review changes with a real diff.**
Inside a git repository, `⌘3` shows the diff — unified or side-by-side in the source view, and
added / removed blocks in rendered Markdown and CSV. Compare against your branch's own changes,
the whole stack, or uncommitted work, and mark or filter changed files in the sidebar.

**Preview from Finder without opening anything.**
The bundled QuickLook extension means pressing Space on a Mermaid, Markdown, CSV, HTML, SVG or
source file shows the rendered result straight away.

## What it renders

| | |
|---|---|
| <img src="site/public/images/screenshot-3.png" alt="Markdown preview in befold" width="380"><br>**Markdown** — GitHub-flavored, with syntax-highlighted code blocks | <img src="site/public/images/screenshot-1.png" alt="Mermaid flowchart in befold" width="380"><br>**Mermaid** — flowcharts, sequence, class, ER, state diagrams |
| <img src="site/public/images/screenshot-2.png" alt="SVG diagram rendering in befold" width="380"><br>**SVG & images** — plus PNG / JPEG / GIF / WebP / BMP / ICO / PDF | <img src="site/public/images/screenshot-4.png" alt="CSV table view in befold" width="380"><br>**CSV / TSV** — rendered as a table, streamed for large files |
| <img src="site/public/images/screenshot-5.png" alt="Source code view in befold" width="380"><br>**Source code** — 30 languages, 50 extensions, `⌘2` to switch | <img src="site/public/images/screenshot-7.png" alt="Side-by-side git diff in the source view of befold" width="380"><br>**Git diff** — unified or side-by-side, `⌘3` to toggle |
| <img src="site/public/images/screenshot-6.png" alt="Quick Open fuzzy search panel in befold" width="380"><br>**Quick Open** — `⌘P` fuzzy path search, keyboard only | <img src="site/public/images/screenshot-8.png" alt="Sidebar showing git status badges for changed files in befold" width="380"><br>**Git status** — changed files marked in the sidebar |
| <img src="site/public/images/screenshot-12.png" alt="A Markdown diff in befold that stays rendered, with removed blocks in red and added blocks in green" width="380"><br>**Markdown diff** — read changes with headings, tables and diagrams still rendered | <img src="site/public/images/screenshot-13.png" alt="A CSV diff in befold that keeps the table, with removed records in red and added records in green" width="380"><br>**CSV / TSV diff** — removed and added records marked in the table |

## Requirements

macOS 14.2 (Sonoma) or later.

## Install

1. [Download the latest release](https://befold.degino.com/download?ref=readme)
2. Open the DMG, copy `befold.app` into `/Applications`, and launch it

## Command line

Run **"Install Command Line Tool"** from the app menu to get the `befold` command.

```bash
befold path/to/diagram.mmd     # open a file (multiple paths open in separate windows)
befold path/to/dir             # open a folder as a listing in its own window
befold --check path/to/file    # only report whether the file can be opened
befold --bookmark path/to/file # add to bookmarks without opening
befold --help                  # list available options
```

Display options can be passed alongside the paths: `--line-numbers` / `--no-line-numbers`,
`--sidebar` / `--no-sidebar`, `--source` / `--preview` / `--diff`,
`--sort folders-first|alphabetical`, `--hidden-files` / `--no-hidden-files`, `--changed-only` / `--no-changed-only`, and `--new-window` (don't reuse an already open window).
`--changed-only` limits the sidebar to files that differ from the window's comparison base (the parent branch by default) and the
folders containing them; `befold --changed-only .` opens a folder that way. It works only inside a Git repository; elsewhere it prints a warning and lists all files.
`--line N` opens the file in source view scrolled to line N (one path only; lines past the end
land on the last line). `--diff` opens the git diff view, and the diff stays on as you switch files in that window; add `--compare parent-branch|default-branch|head` to pick
what it compares against (`--compare` requires `--diff` unless every path is a folder). They apply to the
files being opened (if a file is already open, its window is updated). For a folder, the document-only
options (`--source` / `--preview` / `--diff`, `--line-numbers`, `--line`) are ignored with a warning.
To open a path starting with a hyphen, put
it after `--` (e.g. `befold -- -notes.md`).

`--check` and `--bookmark` don't open a window, so they can't be combined with each other or
with the display options above. Exit codes: `0` on success, `1` on failure (a path that can't
be opened or bookmarked, or the app failed to launch), `64` on invalid arguments.

`befold` is a symlink into `/Applications/befold.app`. If you move the app elsewhere, run
"Install Command Line Tool" again.

<details>
<summary><b>Full feature list</b></summary>

### Viewing

- **Formats**: Mermaid (`.mmd` / `.mermaid`), Markdown (`.md` / `.markdown`), SVG,
  HTML (`.html` / `.htm`), CSV, TSV rendered; XML rendered through XSLT when a stylesheet is
  found (its `<?xml-stylesheet?>`, a same-named `.xsl`, or the bundled one for Japanese
  statutory XML), otherwise shown as source; PNG / JPEG / GIF / WebP /
  BMP / ICO / PDF displayed; 30 languages (50 extensions) shown with syntax highlighting
- **Display modes**: `⌘1` rendered, `⌘2` source (`⌘U` toggles between them), `⌘3` git diff;
  `⌘L` toggles line numbers
- **Git diff**: unified or side-by-side (`⌘\`), with word-level highlights; Markdown and
  CSV/TSV also show changes in the rendered view. The comparison base (this branch's changes,
  the whole stack, or uncommitted changes) is chosen per window from View > Compare Against
- **Live reload**: saving the file refreshes the preview automatically (0.2s debounce)
- **Progressive rendering**: Markdown, CSV/TSV, XML, and source files are read and drawn from
  the top in chunks, so huge files don't block
- **Tables**: CSV/TSV columns can be resized or auto-fit, and numbers are right-aligned with
  optional digit grouping
- **PDF**: continuous scrolling, find, and a page indicator you can type a page number into
- **Zoom**: `⌘+` / `⌘-` / `⌘0`
- **Find in page**: `⌘F` to search (case-sensitive, whole-word and regex options), `⌘G` /
  `⇧⌘G` to step through matches
- **Jump**: `⇧⌘F` opens a jump bar for Markdown headings, diff hunks, or code definitions;
  `⌘G` / `⇧⌘G` step through them
- **Slide mode**: "Open in Slide Mode" from the sidebar's context menu shows a document
  full-window in a separate 16:9 window; Space / `↓` moves to the next file and `↑` to the previous one
- **Finder QuickLook**: the bundled QuickLook extension previews Mermaid, Markdown, CSV/TSV,
  HTML, SVG and source files with the Space key, without launching the app

### Moving between files

- **Sidebar**: `⌘S` toggles it. Shows the folder as a list or a tree (`⌃⌘T`), with
  folders-first or alphabetical sorting, name filtering, `⌃⌘H` to show hidden files, and
  `⌃⌘G` to show only changed files. Inside a git repository, relative paths are resolved
  against the repository root. The context menu opens files in a new tab or window, copies
  the path or a GitHub / GitLab / Bitbucket link, and reveals the file in Finder
- **Folders**: opening a folder shows its listing (with modified date, size and kind) in its
  own window
- **Quick Open**: `⌘P` fuzzy-searches paths and opens files from the keyboard
- **Follow file references**: `⌘+click` opens a link or referenced file. `⌘[` / `⌘]`
  (or a two-finger swipe) goes back and forward
- **Bookmarks**: `⌘D` marks files you open often; reopen them from the Bookmarks menu, and
  rename or group them in the Bookmark Editor (`⇧⌘D`)
- **Recent items / repositories**: recent files, plus repositories that reopen with their
  previous tab layout

### Windows and app

- **Tabs & session restore**: native macOS tabs (`⌘T` opens an empty tab, `⌘N` a new
  window), with the previous window and tab layout restored automatically
- **Print / Save as PDF**: `⇧⌘P` prints the whole document
- **Preferences** (`⌘,`): code font family and size for the source view, and digit grouping and
  negative-number style for CSV/TSV
- **Languages**: English and Japanese; runs natively on Apple silicon and Intel Macs
- **In-app updates**: new version notifications and one-click updating
- **Help**: feature guide, keyboard shortcut reference, and a guide to using befold with AI
  coding agents, all from the Help menu

</details>

## Acknowledgements

befold's rendering is built on these open source libraries. Thanks to their authors and
contributors.

| Library | Role | License |
| --- | --- | --- |
| [Mermaid](https://github.com/mermaid-js/mermaid) | Mermaid diagram rendering | MIT |
| [markdown-it](https://github.com/markdown-it/markdown-it) | Markdown parsing and rendering | MIT |
| [highlight.js](https://github.com/highlightjs/highlight.js) | Syntax highlighting in the source view | BSD-3-Clause |
| [DOMPurify](https://github.com/cure53/DOMPurify) | HTML sanitizing before rendering | Apache-2.0 / MPL-2.0 |
| [github-markdown-css](https://github.com/sindresorhus/github-markdown-css) | Markdown styling | MIT |
| [Sparkle](https://github.com/sparkle-project/Sparkle) | In-app updates | MIT |
| [swift-argument-parser](https://github.com/apple/swift-argument-parser) | Argument parsing for the `befold` command | Apache-2.0 |
| [libgit2](https://github.com/libgit2/libgit2) | Reading git diffs and status | GPLv2 with linking exception |

Full license texts are collected in
[THIRD_PARTY_LICENSES.md](BefoldApp/BefoldKit/Resources/THIRD_PARTY_LICENSES.md), which is
also bundled inside befold.app.

## License

MIT — see [LICENSE](LICENSE).
