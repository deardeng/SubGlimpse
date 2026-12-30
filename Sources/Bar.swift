import AppKit

struct CaptionState {
    let status: String
    let line: String
}

let settings = UserDefaults.standard
let font = NSFont.menuBarFont(ofSize: 13)

func pages(_ line: String, width: CGFloat) -> [String] {
    var result: [String] = []
    var part = ""
    for c in line {
        let next = part + String(c)
        if !part.isEmpty && (next as NSString).size(withAttributes: [.font: font]).width > width {
            // Break at a space when it keeps most of the row full.
            if let space = part.lastIndex(where: { $0.isWhitespace }),
               part.distance(from: part.startIndex, to: space) >= max(1, part.count / 2) {
                result.append(String(part[..<space]))
                part = String(part[part.index(after: space)...])
            } else {
                result.append(part)
                part = ""
            }
        }
        part.append(c)
    }
    if !part.isEmpty { result.append(part) }
    return result
}

final class Bar: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var caption: CaptionState?
    var ocrImage: CGImage?
    private var page = 0
    private var chunks: [String] = []
    private var timer: Timer?
    private let onAction: (String) -> Void
    private let heading: String

    init(onAction: @escaping (String) -> Void) {
        // Read once at launch: the app on disk may be upgraded while we run.
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        heading = "SubGlimpse" + (version.map { " v\($0)" } ?? "") + "   ·   " + localized("mirror.name")
        self.onAction = onAction
        super.init()
        item.autosaveName = "SubGlimpseCaptions"
        item.button?.font = font
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
    }

    var translationEnabled = false
    var translationNote: String?
    var button: NSStatusBarButton? { item.button }
    private var recent = RecentCaptions()
    private var translated: String?
    func preferredOCRLine(_ line: String) -> String { recent.preferred(line) }
    private var strip: CaptionStrip?
    private let widths = [(64, "menu.mini"), (138, "menu.compact"),
                          (222, "menu.standard"), (320, "menu.wide")]

    private var width: CGFloat {
        let n = settings.integer(forKey: "captionWidth")
        return widths.contains { $0.0 == n } ? CGFloat(n) : 222
    }

    // An oversized status item can be hidden by macOS. Reopening the app
    // exposes its controls without relying on the item or stopping OCR.
    func showControls() {
        guard let menu = item.menu else { return }
        NSApp.activate(ignoringOtherApps: true)
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    func resetSession() {
        recent = RecentCaptions()
        translated = nil
        ocrImage = nil
        item.menu?.removeAllItems()
    }

    func setTranslation(_ text: String?, for original: String) {
        guard let state = caption, state.line == original else { return }
        translated = text
        if let text { recent.translate(text, for: original) }
        render(state)
    }

    func update(_ state: CaptionState) {
        if caption?.line != state.line { translated = nil }
        caption = state
        recent.record(state.line)
        render(state)
    }

    private func render(_ state: CaptionState) {
        timer?.invalidate()
        strip?.removeFromSuperview()
        strip = nil
        page = 0
        item.length = width
        guard let button = item.button else { return }
        let line = translated.map { $0 + "    ·    " + state.line } ?? state.line
        let full = [state.line, translated].compactMap { $0 }.joined(separator: "\n")
        button.toolTip = line.isEmpty ? state.status : full
        button.setAccessibilityLabel(line.isEmpty ? state.status : full)
        let padding: CGFloat = width == 64 ? 5 : 10
        let available = width - 2 * padding
        let length = ceil((line as NSString).size(withAttributes: [.font: font]).width) + 4
        if !line.isEmpty, !settings.bool(forKey: "paged"),
           !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
           let plan = ScrollPlan(textWidth: length, available: available) {
            button.title = ""
            let view = CaptionStrip(frame: CGRect(x: padding, y: 0, width: available, height: button.bounds.height))
            view.autoresizingMask = [.height]
            button.addSubview(view)
            view.show(line, plan: plan)
            strip = view
            return
        }
        chunks = pages(line, width: available)
        drawPage()
        if chunks.count > 1 {
            timer = Timer.scheduledTimer(withTimeInterval: 1.6, repeats: true) { [weak self] _ in
                guard let self else { return }
                self.page = (self.page + 1) % self.chunks.count
                self.drawPage()
            }
        }
    }
    private func drawPage() {
        guard let state = caption else { return }
        let status = width == 64 ? localized("status.mini") : state.status
        item.button?.title = chunks.isEmpty ? status : chunks[page % chunks.count]
    }

    @discardableResult
    private func row(_ menu: NSMenu, _ title: String, _ command: String? = nil) -> NSMenuItem {
        let action: Selector? = command == nil ? nil : #selector(handle(_:))
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.representedObject = command
        menu.addItem(item)
        return item
    }

    private func copyRow(_ menu: NSMenu, _ title: String, _ value: String) {
        let entry = row(menu, title, "copy")
        entry.representedObject = ["copy": value]
        entry.toolTip = value
    }

    private func addHistory(to menu: NSMenu) {
        guard !recent.entries.isEmpty else { return }
        let list = NSMenu()
        row(menu, localized("history.title") + "  ·  \(recent.entries.count)").submenu = list
        row(list, localized("history.hint"))
        for entry in recent.entries.reversed() {
            let title = entry.original.count > 52 ? String(entry.original.prefix(51)) + "…" : entry.original
            copyRow(list, title, entry.combined)
        }
        list.addItem(.separator())
        copyRow(list, localized("history.copy"), recent.entries.map(\.combined).joined(separator: "\n"))
        row(list, localized("history.clear"), "clear")
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard let state = caption else { return }
        menu.removeAllItems()
        row(menu, heading)
        if state.line.isEmpty { row(menu, state.status) }
        if let image = ocrImage {
            let scale = min(360 / CGFloat(image.width), 95 / CGFloat(image.height), 1)
            let size = NSSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
            let view = NSImageView(frame: NSRect(x: 0, y: 0, width: size.width + 24, height: size.height + 8))
            view.image = NSImage(cgImage: image, size: size)
            row(menu, "").view = view
        }
        if state.line.isEmpty {
            row(menu, localized("menu.privacy"))
        } else {
            for part in pages(state.line, width: 360) { row(menu, part) }
            if let translated {
                for part in pages(translated, width: 360) { row(menu, part) }
                copyRow(menu, localized("menu.copyTranslation"), translated)
            }
            copyRow(menu, localized("menu.copy"), state.line)
        }
        addHistory(to: menu)
        menu.addItem(.separator())
        row(menu, localized("menu.translate"), "translate").state = translationEnabled ? .on : .off
        if let translationNote { row(menu, translationNote) }
        row(menu, localized("menu.select"), "select")
        row(menu, localized("menu.stop"), "stop")
        let options = NSMenu()
        row(menu, localized("menu.display")).submenu = options
        for (size, title) in widths {
            row(options, localized(title), "width\(size)").state = Int(width) == size ? .on : .off
        }
        options.addItem(.separator())
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let scroll = row(options, reduced ? localized("menu.reduced") : localized("menu.scroll"), reduced ? nil : "scroll")
        scroll.state = !reduced && !settings.bool(forKey: "paged") ? .on : .off
        menu.addItem(.separator())
        row(menu, localized("menu.quit"), "quit")
    }

    @objc private func handle(_ row: NSMenuItem) {
        if let text = (row.representedObject as? [String:String])?["copy"] {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            return
        }
        guard let action = row.representedObject as? String else { return }
        if let (size, _) = widths.first(where: { action == "width\($0.0)" }) {
            settings.set(size, forKey: "captionWidth")
            if let state = caption { render(state) }
            return
        }
        switch action {
        case "scroll":
            settings.set(!settings.bool(forKey: "paged"), forKey: "paged")
            if let state = caption { render(state) }
        case "clear": recent = RecentCaptions()
        case "quit": NSApp.terminate(nil)
        default: onAction(action)
        }
    }
}
