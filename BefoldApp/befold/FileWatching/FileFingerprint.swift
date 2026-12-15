import Foundation

/// ファイルが「別物になったか」を安く見分けるための指紋。inode・サイズ・更新時刻を
/// 見る。内容の同一性ではなく変化の有無だけを判定するもので、内容が同じかどうかは
/// 受け手側の hash 比較（`ViewerContentState.applyDisplayState` の `isUnchanged`）が持つ。
///
/// 対象が存在しない場合も `nil` ではなく「存在しないという指紋」として扱う
/// （`exists` が false）。nil にすると「取得できなかった」と「無かった」が同じになり、
/// 削除を変化として拾えなくなる。
struct FileFingerprint: Equatable {
    let exists: Bool
    let inode: UInt64
    let size: Int64
    let modifiedSeconds: Int64
    let modifiedNanoseconds: Int64

    init(path: String) {
        var info = stat()
        guard stat(path, &info) == 0 else {
            self = FileFingerprint(
                exists: false, inode: 0, size: 0, modifiedSeconds: 0, modifiedNanoseconds: 0
            )
            return
        }
        self = FileFingerprint(
            exists: true,
            inode: UInt64(info.st_ino),
            size: Int64(info.st_size),
            modifiedSeconds: Int64(info.st_mtimespec.tv_sec),
            modifiedNanoseconds: Int64(info.st_mtimespec.tv_nsec)
        )
    }

    private init(
        exists: Bool, inode: UInt64, size: Int64,
        modifiedSeconds: Int64, modifiedNanoseconds: Int64
    ) {
        self.exists = exists
        self.inode = inode
        self.size = size
        self.modifiedSeconds = modifiedSeconds
        self.modifiedNanoseconds = modifiedNanoseconds
    }
}
