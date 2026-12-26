/// 値の stored property のうち、nil のままの Optional の名前。
///
/// 「全フィールドを指定した」つもりのテスト値に、後から足したフィールドが抜けていないかを確かめる。
/// `(child.value as Any?) == nil` は中身が nil でも false になるので、Mirror の表示形式で見分ける。
public func unsetFieldNames(of value: some Any) -> [String] {
    Mirror(reflecting: value).children.compactMap { child in
        let field = Mirror(reflecting: child.value)
        return field.displayStyle == .optional && field.children.isEmpty ? child.label : nil
    }
}
