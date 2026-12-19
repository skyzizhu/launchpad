import XCTest
@testable import OrbitPad

final class LauncherSearchTests: XCTestCase {
    private func app(_ name: String, aliases: [String] = [], id: String? = nil) -> AppItem {
        AppItem(bundleIdentifier: id ?? "com.example.\(name)", displayName: name, aliases: aliases,
                bundleURL: URL(filePath: "/Apps/\(name).app"), isSystemApp: false)
    }

    func testSimplifiedTraditionalPinyinInitialsAndMixedInput() {
        let notes = app("備忘錄", aliases: ["Notes"], id: "com.apple.Notes")
        let index = LauncherSearchIndex(pages: [Page(items: [.app(notes)])])
        for query in ["备忘", "備忘錄", "bei wang lu", "bèiwànglù", "ＢＷＬ", "beiwl", "备忘lu", "note 备忘"] {
            XCTAssertEqual(index.results(for: query), [.app(notes)], query)
        }
    }

    func testEnglishAliasesAcronymsAndWordOrder() {
        let editor = app("Visual Studio Code")
        let wechat = app("微信", aliases: ["WeChat"])
        let index = LauncherSearchIndex(pages: [Page(items: [.app(editor), .app(wechat)])])
        for query in ["vsc", "VSCode", "studio-code", "code vis", "ＶＩＳＵＡＬ"] {
            XCTAssertEqual(index.results(for: query), [.app(editor)], query)
        }
        for query in ["wechat", "wX", "wei x", "w信", "weixin", "微"] {
            XCTAssertEqual(index.results(for: query), [.app(wechat)], query)
        }
    }

    func testCommonPolyphonicNames() {
        let music = app("网易云音乐")
        let bank = app("招商銀行")
        let index = LauncherSearchIndex(pages: [Page(items: [.app(music), .app(bank)])])
        for query in ["yinyue", "wyyyy", "网易云yy", "wangyiyunyinyue"] {
            XCTAssertEqual(index.results(for: query), [.app(music)], query)
        }
        XCTAssertEqual(index.results(for: "zsyh"), [.app(bank)])
        XCTAssertEqual(index.results(for: "yinhang"), [.app(bank)])
    }

    func testExactBeforePrefixBeforeSubstringAndStableTies() {
        let other = app("My Notes")
        let a = app("Notes Pro"), b = app("Notes Plus"), exact = app("Notes")
        let index = LauncherSearchIndex(pages: [Page(items: [.app(other), .app(a)]),
                                                Page(items: [.app(b), .app(exact)])])
        XCTAssertEqual(index.results(for: "notes"), [.app(exact), .app(a), .app(b), .app(other)])
        XCTAssertTrue(index.results(for: "com").isEmpty)
        XCTAssertTrue(index.results(for: "  -  ").isEmpty)
        XCTAssertEqual(index.results(for: "com.example.My Notes"), [.app(other)])
    }

    func testFolderAndChildrenAreIndependentAndHiddenItemsStayHidden() {
        let child = app("工具箱")
        var hidden = app("工具助手")
        hidden.isHidden = true
        let folder = FolderItem(name: "工具", children: [child, hidden])
        let index = LauncherSearchIndex(pages: [Page(items: [.folder(folder), .app(child)])])
        XCTAssertEqual(index.results(for: "工具"), [.folder(folder), .app(child)])
        XCTAssertEqual(index.results(for: "gjx"), [.app(child)])
        let renamed = FolderItem(id: folder.id, name: "常用", children: [child])
        let updated = LauncherSearchIndex(pages: [Page(items: [.folder(renamed)])], reusing: index)
        XCTAssertEqual(updated.results(for: "工具"), [.app(child)])
        XCTAssertEqual(updated.results(for: "changyong"), [.folder(renamed)])
    }

    func testReusedIndexFollowsNewOrderAliasesAndRemovals() {
        let a = app("Editor A"), b = app("Editor B"), c = app("Editor C")
        let first = LauncherSearchIndex(pages: [Page(items: [.app(a), .app(b), .app(c)])])
        var changed = a
        changed.aliases = ["备忘录"]
        let next = LauncherSearchIndex(pages: [Page(items: [.app(b), .app(changed)])], reusing: first)
        XCTAssertEqual(next.results(for: "editor"), [.app(b), .app(changed)])
        XCTAssertEqual(next.results(for: "bwl"), [.app(changed)])
        XCTAssertTrue(next.results(for: "Editor C").isEmpty)
    }

    func testAliasRefreshAndFilenameFallback() {
        let url = URL(filePath: "/Applications/Activity Monitor.app")
        let names = AppCatalogService.searchAliases(for: nil, url: url, displayName: "活动监视器")
        XCTAssertEqual(names, ["Activity Monitor"])
        let original = app("活动监视器")
        var updated = original
        updated.aliases = names
        func snapshot(_ item: AppItem) -> AppCatalogSnapshot {
            AppCatalogSnapshot(apps: [item.id: item], ordered: [item], orderedFolders: [])
        }
        XCTAssertFalse(snapshot(original).matches(snapshot(updated)))
        let index = LauncherSearchIndex(pages: [Page(items: [.app(updated)])])
        XCTAssertEqual(index.results(for: "activity"), [.app(updated)])
    }
}
