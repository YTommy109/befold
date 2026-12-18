import BefoldCore
import Testing

@Suite
struct HTMLScriptDetectorTests {
    @Test("ブラウザなら実行される script 要素を見つける", arguments: [
        "<script>draw()</script>",
        "<script src=\"models.js\"></script>",
        "<SCRIPT>draw()</SCRIPT>",
        "<script\n  defer src='a.js'></script>",
        "<script type=\"\">a()</script>",
        "<script type=module>a()</script>",
        "<script type=' Text/JavaScript '>a()</script>",
        "<script data-type=\"application/json\">a()</script>",
        "<script title=\"a > b type=text/plain\">a()</script>",
        "<!-- 説明 --><script>a()</script>",
        "<!--><script>a()</script>",
        "<p title=\"<!--\">x</p><script>a()</script>",
        "<title>about <!-- </title><script>a()</script>",
        "<textarea><!--</textarea><script>a()</script>",
        "<script data-x=it's>a()</script>",
        "<p>1 < x=\"</p><script>a()</script>",
        "<script type=\"application/ld+json\">{}</script><script>a()</script>",
    ])
    func findsExecutableScript(html: String) {
        #expect(HTMLScriptDetector.hasExecutableScript(html))
    }

    @Test("実行される script 要素が無ければ見つけない", arguments: [
        "",
        "<p>hello</p>",
        "<p onclick=\"a()\">属性だけ</p>",
        "<script type=\"application/ld+json\">{\"a\": 1}</script>",
        "<script type=\"application/json\">{\"html\": \"<script>a()\"}</script>",
        "<script type='importmap'>{}</script>",
        "<script data-title=\"a > b\" type=\"text/template\"><p></p></script>",
        "<!-- <script>a()</script> -->",
        "<!-- 閉じていない <script>a()</script>",
        "<div data-html=\"<script>a()</script>\"></div>",
        "<div data-html = '<script>a()</script>'></div>",
        "<style>/* <script>a()</script> */</style>",
        "<textarea><script>a()</script></textarea>",
        "<scripted-x></scripted-x>",
        "&lt;script&gt;",
        "<script",
    ])
    func ignoresPagesWithoutExecutableScript(html: String) {
        #expect(!HTMLScriptDetector.hasExecutableScript(html))
    }
}
