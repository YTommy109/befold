import Foundation

/// 親ディレクトリのイベントを、監視対象に関わる変化として通知するかを決める。
///
/// すべてのイベントで通知すると、別のファイルの変化が続く間はデバウンスが置き直され続け、
/// 監視対象の更新がそれが止むまで届かない。
struct FolderEventFilter {
    /// 監視対象のパス。シンボリックリンクを解決する前の形で持つ。解決後のパスで指紋を取ると、
    /// リンク先の張り替えに気づけない。
    private var path: String
    /// 絞り込まずに毎回通知するか。
    private let notifiesOnEveryEvent: Bool
    /// 直前のイベントで見た指紋。nil は「まだ見ていない」で、次のイベントは必ず通知する。
    ///
    /// 監視の開始時に指紋を取って初期値にしてはならない。監視が有効になるまでの変化を
    /// 「既に見た」ことにしてしまい、最初のイベントで救えなくなる。
    private var lastFingerprint: FileFingerprint?

    init(target: URL, notifiesOnEveryEvent: Bool) {
        path = target.path
        self.notifiesOnEveryEvent = notifiesOnEveryEvent
    }

    /// rename 追従で監視対象が変わったことを反映する。
    mutating func retarget(to target: URL) {
        path = target.path
        lastFingerprint = nil
    }

    /// イベントを通知するか。イベントごとに 1 回、ファイルの監視を始め直した後に呼ぶ
    /// (先に呼ぶと、始め直すまでの変化を次のイベントまで見落とす)。
    ///
    /// 監視対象が存在しない間は毎回通知し、受け手に不在の猶予を数え直させる。ファイルを消して
    /// 作り直すビルドの途中で、削除と確定しにくくするため。確定しないことは保証しない。
    /// - 最初の不在の通知の後、デバウンスより短い間隔で変化が続くと、次の通知が届かず猶予が切れる
    /// - 親ディレクトリごと消されると、同じパスに作り直されるまで、イベントが届かない
    /// - Parameter resumedFileMonitor: 途切れていたか、別の実体に付いたままだったファイルの監視を
    ///   始め直せたか。権限が戻った場合などは指紋が変わらないので、これも変化として扱う。
    mutating func shouldNotify(resumedFileMonitor: Bool) -> Bool {
        let fingerprint = FileFingerprint(path: path)
        defer { lastFingerprint = fingerprint }
        return notifiesOnEveryEvent || !fingerprint.exists || fingerprint != lastFingerprint || resumedFileMonitor
    }
}
