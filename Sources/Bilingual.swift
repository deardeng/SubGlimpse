import AppKit
import SwiftUI
import Translation

// On macOS 15 TranslationSession is scoped to a SwiftUI translationTask.
// Attach its lifetime to the status button, and discard it on every new cue.
private struct LocalTranslation: View {
    let text: String
    let source: Locale.Language
    let target: Locale.Language
    let finish: (String?) -> Void

    var body: some View {
        Color.clear.frame(width: 1, height: 1)
            .allowsHitTesting(false)
            .translationTask(source: source, target: target) { session in
                let result = try? await session.translate(text)
                if !Task.isCancelled { await MainActor.run { finish(result?.targetText) } }
            }
    }
}

final class Bilingual {
    private static let en = Locale.Language(identifier: "en")
    private static let zh = Locale.Language(identifier: "zh-Hans")
    private var host: NSView?
    private var pending: Task<Void, Never>?
    private var current = ""
    private var generation = 0

    static func isChinese(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x3400...0x9fff).contains(Int($0.value)) }
    }

    func reset() {
        generation += 1
        pending?.cancel()
        pending = nil
        host?.removeFromSuperview()
        host = nil
        current = ""
    }

    func toggle(_ bar: Bar) {
        let original = current
        reset()
        bar.translationNote = nil
        if bar.translationEnabled {
            bar.translationEnabled = false
            current = original
            bar.setTranslation(nil, for: original)
            return
        }
        bar.translationEnabled = true
        update(original, bar: bar, checkWhenIdle: true)
    }

    func update(_ line: String, bar: Bar, checkWhenIdle: Bool = false) {
        reset()
        current = line
        guard bar.translationEnabled, !line.isEmpty || checkWhenIdle else { return }
        let token = generation
        let fromChinese = Self.isChinese(line)
        let source = fromChinese ? Self.zh : Self.en
        let target = fromChinese ? Self.en : Self.zh
        pending = Task { @MainActor [weak self, weak bar] in
            let status = await LanguageAvailability().status(from: source, to: target)
            guard let self, let bar, self.generation == token, !Task.isCancelled else { return }
            guard status == .installed else {
                bar.translationEnabled = false
                bar.translationNote = localized("translation.missing")
                let alert = NSAlert()
                alert.messageText = localized("translation.title")
                alert.informativeText = localized("translation.detail")
                alert.addButton(withTitle: localized("translation.ok"))
                NSApp.activate(ignoringOtherApps: true)
                alert.runModal()
                return
            }
            guard !line.isEmpty, let button = bar.button else { return }
            let view = NSHostingView(rootView: LocalTranslation(text: line, source: source, target: target) { [weak self, weak bar] result in
                guard let self, self.generation == token, let bar else { return }
                guard let result, !result.isEmpty else {
                    bar.translationNote = localized("translation.failed")
                    return
                }
                bar.translationNote = nil
                bar.setTranslation(result, for: line)
            })
            view.frame = NSRect(x: 0, y: 0, width: 1, height: 1)
            self.host = view
            button.addSubview(view)
        }
    }
}
