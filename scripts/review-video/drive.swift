// 起動中の befold をアクセシビリティ API で直接操作する（紹介動画の撮影用。record.sh がコンパイルして使う）。
// System Events もキー入力の送信も使わないので、許可は「befold の操作」だけで足りる。
//
//   drive quit                      終了して、終わるまで待つ
//   drive windows                   窓の題名・位置・大きさ
//   drive frame <x> <y> <w> <h>     手前の窓を動かして前面に出す
//   drive menus [メニュー]          メニュー項目の一覧（表示言語で名前が変わるので、確かめるときに使う）
//   drive press <メニュー> <項目>   メニュー項目を押す
//   drive rows / row <名前>         サイドバーの行を並べる / 選ぶ
//   drive hidecursor                ポインタを画面の右下へ逃がす
import AppKit
import ApplicationServices
let a = Array(CommandLine.arguments.dropFirst())
let argCount = ["frame": 5, "press": 3, "row": 2]
func die(_ s: String) -> Never { FileHandle.standardError.write((s + "\n").data(using: .utf8)!); exit(1) }
func get(_ e: AXUIElement, _ k: String) -> AnyObject? { var v: AnyObject?; AXUIElementCopyAttributeValue(e, k as CFString, &v); return v }
func kids(_ e: AXUIElement) -> [AXUIElement] { get(e, kAXChildrenAttribute) as? [AXUIElement] ?? [] }
func title(_ e: AXUIElement) -> String { get(e, kAXTitleAttribute) as? String ?? "" }
if a.count < argCount[a.first ?? "", default: 1] { die("引数が足りません。使い方はこのファイルの先頭を参照") }
guard let p = NSRunningApplication.runningApplications(withBundleIdentifier: "com.degino.befold").first else { die("befold が起動していません") }
let app = AXUIElementCreateApplication(p.processIdentifier)
switch a.first {
case "quit":
  p.terminate(); for _ in 0..<50 where !p.isTerminated { RunLoop.current.run(until: Date() + 0.1) }
  if !p.isTerminated { die("終了しません") }
case "windows":
  for w in get(app, kAXWindowsAttribute) as? [AXUIElement] ?? [] {
    var pt = CGPoint.zero, s = CGSize.zero
    AXValueGetValue(get(w, kAXPositionAttribute) as! AXValue, .cgPoint, &pt); AXValueGetValue(get(w, kAXSizeAttribute) as! AXValue, .cgSize, &s)
    print(title(w), pt, s)
  }
case "frame":
  guard let w = (get(app, kAXWindowsAttribute) as? [AXUIElement])?.first else { die("窓がありません") }
  var pt = CGPoint(x: Double(a[1])!, y: Double(a[2])!), s = CGSize(width: Double(a[3])!, height: Double(a[4])!)
  AXUIElementSetAttributeValue(w, kAXPositionAttribute as CFString, AXValueCreate(.cgPoint, &pt)!)
  AXUIElementSetAttributeValue(w, kAXSizeAttribute as CFString, AXValueCreate(.cgSize, &s)!)
  AXUIElementSetAttributeValue(app, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
  AXUIElementPerformAction(w, kAXRaiseAction as CFString)
case "menus":
  for m in kids(get(app, kAXMenuBarAttribute) as! AXUIElement) where a.count < 2 || title(m) == a[1] {
    for i in kids(kids(m)[0]) { print(title(m), ">", title(i), get(i, "AXMenuItemCmdChar") as? String ?? "", get(i, kAXEnabledAttribute) as? Bool ?? false, kids(i).first.map { kids($0).map(title) } ?? []) }
  }
case "hidecursor":
  let screen = CGDisplayBounds(CGMainDisplayID())
  CGWarpMouseCursorPosition(CGPoint(x: screen.maxX - 1, y: screen.maxY - 1))
case "rows", "row":  // rows: サイドバーの行を並べる / row <名前>: その行を選ぶ
  var rows: [AXUIElement] = []
  func walk(_ e: AXUIElement, _ d: Int) { if d > 12 { return }; if get(e, kAXRoleAttribute) as? String == "AXRow" { rows.append(e); return }; for k in kids(e) { walk(k, d + 1) } }
  walk((get(app, kAXWindowsAttribute) as! [AXUIElement])[0], 0)
  func name(_ r: AXUIElement) -> String { kids(r).flatMap(kids).compactMap { get($0, kAXValueAttribute) as? String }.first ?? "" }
  if a[0] == "rows" { rows.forEach { print(name($0)) }; break }
  guard let r = rows.first(where: { name($0) == a[1] }) else { die("行がありません: \(a[1])") }
  AXUIElementSetAttributeValue(r, kAXSelectedAttribute as CFString, kCFBooleanTrue)  // 選べても unsupported(-25205) を返すので戻り値は見ない
case "press":
  guard let bar = get(app, kAXMenuBarAttribute) else { die("メニューがありません") }
  guard let m = kids(bar as! AXUIElement).first(where: { title($0) == a[1] }), let menu = kids(m).first,
        let i = kids(menu).first(where: { title($0) == a[2] }) else { die("項目がありません: \(a[1]) > \(a[2])") }
  let r = AXUIElementPerformAction(i, kAXPressAction as CFString); if r != .success { die("押せません: \(r.rawValue)") }
default: die("不明な操作")
}
