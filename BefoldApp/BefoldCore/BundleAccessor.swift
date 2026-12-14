import Foundation

#if SWIFT_PACKAGE
    extension Bundle {
        /// BefoldCore のリソースバンドル（japanese-law.xsl だけを持つ）。SPM は _BefoldCore_Resources を自動生成する。
        static let befoldCoreResources: Bundle = .module
    }
#else
    /// Bundle(for:) でフレームワークバンドルを特定するためのアンカークラス。
    private final class BundleFinder {}

    extension Bundle {
        /// BefoldCore のリソースバンドル。Xcode ビルド(framework ターゲット)では
        /// リソースはフレームワークバンドル直下に配置されるため、自身のバンドルを返す。
        static let befoldCoreResources = Bundle(for: BundleFinder.self)
    }
#endif
