import Foundation

/// 窓の設定の保存値へ書き戻す口。**読み取りは持たせない。**
///
/// 窓の内側へ渡すのはこの口だけなので、生きている窓が保存値を読み直す経路を
/// コンパイル時に作れない(ADR 0002「窓の状態の規則」2)。`ViewerRenderer` が見出しジャンプの
/// 記録口を weak で持つため、クラス制約にしてある。
@MainActor
public protocol WindowDefaultRecording<Value>: AnyObject {
    associatedtype Value
    /// 最新の値を次に開く窓の出発点として記録する。後勝ちでよい。
    func record(_ value: Value)
}

/// 窓の生成時に渡す一式: 出発点と記録口。
///
/// 出発点は生成時に 1 回読んだ値で、後の記録では変わらない。記録口は読み取りを持たないので、
/// 束ねても窓が保存値を読み直す経路はできない。**窓を作るたびに `WindowDefault.binding()` で作る。**
/// アプリ全体の束に入れておくと、2 枚目以降の窓が束を作った時点の値から始まる。
@MainActor
public struct WindowDefaultBinding<Value> {
    public let initialValue: Value
    public let recording: any WindowDefaultRecording<Value>

    public init(initialValue: Value, recording: any WindowDefaultRecording<Value>) {
        self.initialValue = initialValue
        self.recording = recording
    }
}

/// 窓ごとのライブ値に対する保存値 1 つ(ADR 0002「窓の状態」。TASK-945.2)。
///
/// 保存値は「次に開く窓の出発点」であって、開いている窓の現在値ではない。ライブ値は
/// 各窓の側(サイドバーのモデル・WebView・split view など)にあり、この型は扱わない。
///
/// 受け取るキーは `WindowDefault` 範囲のものだけ(`SettingKey` の型引数で検査される)。
/// 保存値は生成時に 1 回読んで覚え、以後の読み取りは覚えた値を返す。書き手は `record` だけで、
/// アプリの書き込みはすべてここを通るので、覚えた値と保存値は一致する。
@MainActor
public final class WindowDefault<Value: Equatable & Sendable>: WindowDefaultRecording {
    private let storage: any KeyValueStorage
    private let key: WindowDefaultSetting<Value>

    /// 次に開く窓の出発点。**読むのは窓の外だけ**(窓の生成時と、窓が無いときの既定値)。
    public private(set) var savedValue: Value

    public init(storage: any KeyValueStorage, key: WindowDefaultSetting<Value>) {
        self.storage = storage
        self.key = key
        savedValue = storage.value(key)
    }

    /// 窓に渡す出発点と記録口。窓を作るたびに呼ぶ。
    public func binding() -> WindowDefaultBinding<Value> {
        WindowDefaultBinding(initialValue: savedValue, recording: self)
    }

    /// 同じ値なら書かない(サイドバーの一覧は読み込むたびに記録口を呼ぶ)。
    public func record(_ value: Value) {
        guard value != savedValue else { return }
        savedValue = value
        storage.set(value, for: key)
    }
}
