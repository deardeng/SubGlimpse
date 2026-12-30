import AppKit
import QuartzCore

struct RecentCaptions {
    struct Entry {
        let original: String
        var translated: String?
        var combined: String { [original, translated].compactMap { $0 }.joined(separator: "\n") }
    }
    private(set) var entries: [Entry] = []

    // Only reconcile adjacent OCR readings with exactly the same non-space
    // characters. Never split a word unless another frame actually did so.
    private func spacingVariant(_ line: String) -> String? {
        guard let old = entries.last?.original, old != line, line.count >= 12,
              line.contains(where: { $0.isASCII && $0.isLetter }),
              old.filter({ !$0.isWhitespace }) == line.filter({ !$0.isWhitespace }) else { return nil }
        return old
    }

    func preferred(_ line: String) -> String {
        guard let old = spacingVariant(line) else { return line }
        func score(_ text: String) -> Int {
            text.split(separator: " ").reduce(0) { sum, word in
                if word.count == 1 && word.first?.isLetter == true && !["a", "A", "I", "i"].contains(word) { return sum - 1 }
                return sum + 1
            }
        }
        return score(line) > score(old) ? line : old
    }

    mutating func record(_ line: String) {
        guard !line.isEmpty, entries.last?.original != line else { return }
        if spacingVariant(line) != nil {
            guard preferred(line) == line else { return }
            entries.removeLast()
        }
        entries.append(Entry(original: line))
        if entries.count > 12 { entries.removeFirst() }
    }

    mutating func translate(_ text: String, for original: String) {
        guard entries.last?.original == original else { return }
        entries[entries.count - 1].translated = text
    }
}

struct ScrollPlan {
    let overflow: CGFloat
    let duration: Double
    init?(textWidth: CGFloat, available: CGFloat) {
        guard textWidth > available, available > 0 else { return nil }
        overflow = ceil(textWidth - available) + 2
        // Briefly hold both ends; short overflows shouldn't jump past the last word.
        duration = 1.15 + max(0.65, Double(overflow) / 81)
    }
}

// AppKit still owns the button and its menu. The clipped label accepts no clicks.
// Core Animation moves only the long line; short lines require no timer or redraw.
final class CaptionStrip: NSView {
    private let label = NSTextField(labelWithString: "")

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
        label.font = font
        label.lineBreakMode = .byClipping
        label.maximumNumberOfLines = 1
        label.wantsLayer = true
        label.setAccessibilityElement(false)
        addSubview(label)
    }
    required init?(coder: NSCoder) { nil }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func show(_ text: String, plan: ScrollPlan) {
        label.stringValue = text
        label.sizeToFit()
        label.frame.origin = CGPoint(x: 0, y: round((bounds.height - label.frame.height) / 2))
        let animation = CAKeyframeAnimation(keyPath: "transform.translation.x")
        animation.values = [0.0, 0.0, -Double(plan.overflow), -Double(plan.overflow)]
        animation.keyTimes = [0, NSNumber(value: 0.45 / plan.duration),
                              NSNumber(value: 1 - 0.70 / plan.duration), 1]
        animation.duration = plan.duration
        animation.repeatCount = .infinity
        label.layer?.add(animation, forKey: "subtitle")
    }
}
