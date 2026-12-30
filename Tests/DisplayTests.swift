import AppKit

@main
enum DisplayTests {
    static func main() {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
        precondition(ScrollPlan(textWidth: 110, available: 110) == nil)
        let plan = ScrollPlan(textWidth: 303, available: 160)!
        precondition(plan.overflow >= 143 && plan.duration > 1.5)
        let strip = CaptionStrip(frame: NSRect(x: 0, y: 0, width: 160, height: 22))
        strip.show("These words should scroll until the full last word is visible.", plan: plan)
        precondition(strip.hitTest(.zero) == nil)
        precondition(strip.subviews[0].frame.width > 160)
        precondition(strip.subviews[0].layer?.animation(forKey: "subtitle") != nil)
        var recent = RecentCaptions()
        for i in 1...15 { recent.record("第\(i)句") }
        recent.record("")
        recent.record("第15句")
        precondition(recent.entries.count == 12 && recent.entries.first?.original == "第4句")
        recent.translate("late", for: "第14句")
        precondition(recent.entries.last?.translated == nil)
        recent.translate("OK", for: "第15句")
        precondition(recent.entries.last?.combined == "第15句\nOK")
        precondition(Bilingual.isChinese("今天有 15 个例子"))
        precondition(!Bilingual.isChinese("Hi there!"))

        var readings = RecentCaptions()
        let spaced = "felt a bit inspired to think about your own trip"
        readings.record("felt abitinspired to think about your own trip")
        readings.record(spaced)
        let joined = "feltabitinspired to think about your own trip"
        precondition(readings.preferred(joined) == spaced)
        readings.record(joined)
        precondition(readings.entries.map(\.original) == [spaced])
        readings.record("wehopeyouenjoyed listening")
        readings.record("we hope you enjoyed listening")
        readings.record("we hope you enjoyed reading")
        precondition(readings.entries.count == 3)
        precondition(readings.entries[1].original == "we hope you enjoyed listening")

        let bundle = Bundle.main
        let chinese = CommandLine.arguments[1] == "zh-Hans"
        precondition(localized("mirror.name") == (chinese ? "iPhone 镜像" : "iPhone Mirroring"))
        precondition(localized("menu.copyTranslation") == (chinese ? "复制译文" : "Copy Translation"))
        let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as! String
        let bar = Bar { _ in }
        let menu = NSMenu()
        let text = "The right person will love you for who you are, even on the hardest days."
        func show(_ line: String) {
            bar.update(CaptionState(status: "Test", line: line))
        }
        show(text)
        if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion && !settings.bool(forKey: "paged") {
            precondition(bar.button!.subviews.contains { $0 is CaptionStrip })
        }
        show("下一句")
        precondition(!bar.button!.subviews.contains { $0 is CaptionStrip })
        bar.setTranslation("stale", for: text)
        precondition(bar.button?.title == "下一句")
        bar.setTranslation("Next", for: "下一句")
        bar.menuNeedsUpdate(menu)
        precondition(menu.items.first?.title == "SubGlimpse v\(version)   ·   " + localized("mirror.name"))
        print("Menu:", menu.items[0].title)
        precondition(menu.items.contains { $0.title == localized("menu.copyTranslation") })
        let history = menu.items.first { $0.title.hasPrefix(localized("history.title")) }?.submenu
        precondition(history?.items.contains { $0.toolTip == "下一句\nNext" } == true)
        bar.resetSession()
        show("")
        bar.menuNeedsUpdate(menu)
        precondition(!menu.items.contains { $0.title.hasPrefix(localized("history.title")) })
        let options = menu.items.first { $0.title == localized("menu.display") }!.submenu!
        let mini = options.items.first { $0.title == localized("menu.mini") }!
        let saved = settings.object(forKey: "captionWidth")
        defer { settings.set(saved, forKey: "captionWidth") }
        options.performActionForItem(at: options.index(of: mini))
        precondition(settings.integer(forKey: "captionWidth") == 64)
        precondition(bar.button?.title == (chinese ? "字幕" : "CC"))
        precondition(bar.button?.toolTip == "Test")
        show("Hello")
        precondition(bar.button?.title == "Hello")
        show(text)
        precondition(bar.button?.toolTip == text)
        print("Mini width, marquee, menu, recent captions, translation display & session clearing: OK")
    }
}
