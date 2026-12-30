import AppKit

final class SelectionView: NSView {
    var image: NSImage? { didSet { needsDisplay = true } }
    var changed: ((CaptionArea?) -> Void)?
    private var anchor = CGPoint.zero
    private var selection = CGRect.zero

    func restore(_ area: CaptionArea) {
        selection = area.rect(in: bounds)
        changed?(area)
        needsDisplay = true
    }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }
    override func mouseDown(with event: NSEvent) {
        anchor = convert(event.locationInWindow, from: nil)
        selection = .zero
        changed?(nil)
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        let end = convert(event.locationInWindow, from: nil)
        selection = CGRect(x: anchor.x, y: anchor.y, width: end.x - anchor.x,
                           height: end.y - anchor.y).standardized.intersection(bounds)
        changed?(CaptionArea(selection, in: bounds))
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        image?.draw(in: bounds)
        guard !selection.isEmpty else { return }
        let mask = NSBezierPath(rect: bounds)
        mask.appendRect(selection)
        mask.windingRule = .evenOdd
        NSColor.black.withAlphaComponent(0.52).setFill()
        mask.fill()
        NSColor.systemMint.setStroke()
        let edge = NSBezierPath(rect: selection)
        edge.lineWidth = 2
        edge.stroke()
    }
}

final class SelectionPanel: NSObject, NSWindowDelegate {
    private let view = SelectionView()
    private let window: NSWindow
    private var area: CaptionArea?
    var complete: ((CaptionArea?) -> Void)?
    private let remember = NSButton(checkboxWithTitle: localized("selection.reuse"), target: nil, action: nil)
    var automatic: Bool { remember.state == .on }

    init(size: NSSize, saved: (area: CaptionArea, automatic: Bool)?) {
        let screen = NSScreen.main?.visibleFrame.size ?? NSSize(width: 1024, height: 768)
        let scale = min((screen.height - 165) / size.height, min(screen.width - 100, 850) / size.width, 1.5)
        let w = floor(size.width * scale), h = floor(size.height * scale)
        let width = max(w + 32, 460)
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: width, height: h + 104),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
        super.init()
        window.title = localized("selection.title")
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.level = .floating
        let container = window.contentView!
        let label = NSTextField(labelWithString: localized("selection.hint"))
        label.frame = NSRect(x: 16, y: h + 70, width: width - 32, height: 20)
        container.addSubview(label)
        view.frame = NSRect(x: (width - w) / 2, y: 56, width: w, height: h)
        container.addSubview(view)
        remember.frame = NSRect(x: 16, y: 17, width: 224, height: 20)
        remember.state = saved?.automatic == true ? .on : .off
        container.addSubview(remember)
        let cancel = NSButton(title: localized("selection.cancel"), target: self, action: #selector(cancelled))
        cancel.frame = NSRect(x: width - 204, y: 11, width: 82, height: 32)
        cancel.keyEquivalent = "\u{1b}"
        container.addSubview(cancel)
        let accept = NSButton(title: localized("selection.start"), target: self, action: #selector(acceptSelection))
        accept.frame = NSRect(x: width - 120, y: 11, width: 108, height: 32)
        accept.keyEquivalent = "\r"
        accept.isEnabled = false
        container.addSubview(accept)
        view.changed = { [weak self] area in
            self?.area = area
            accept.isEnabled = area != nil
        }
        if let saved {
            view.restore(saved.area)
            label.stringValue = localized("selection.restored")
        }
        window.center()
        bringForward()
    }

    func bringForward() {
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func update(_ image: CGImage) { view.image = NSImage(cgImage: image, size: view.bounds.size) }
    func dismiss() {
        window.delegate = nil
        window.orderOut(nil)
        view.image = nil
    }
    func windowWillClose(_ notification: Notification) { complete?(nil) }
    @objc private func cancelled() { complete?(nil) }
    @objc private func acceptSelection() { if let area { complete?(area) } }
}
