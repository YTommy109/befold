// BefoldCore の型(FileType・ViewerLoadPipeline など)を BefoldKit の一部として再公開する。
// 本体・BefoldRenderKit・QuickLook 拡張・テストは従来どおり `import BefoldKit` だけで使える。
// BefoldCore を分けたのは、CLI を viewer のリソースと JS ブリッジから切り離すため(TASK-955)。
@_exported import BefoldCore
