import AppKit
import ScreenCaptureKit
import CoreImage

final class MirrorApp: NSObject, NSApplicationDelegate, SCContentSharingPickerObserver, SCStreamDelegate, SCStreamOutput {
    private lazy var bar: Bar = Bar { [weak self] action in
        if action == "translate", let self { self.bilingual.toggle(self.bar) }
        if action == "select" { self?.choose(forceSelection: true) }
        if action == "stop" { self?.stop(localized("status.stopped")) }
    }
    private let bilingual = Bilingual()
    private let memory = AreaMemory(defaults: .standard)
    private var forceSelection = false
    private let picker = SCContentSharingPicker.shared
    private let context = CIContext(options: [.cacheIntermediates: false])
    private let queue = DispatchQueue(label: "local.subglimpse.ocr", qos: .userInitiated)
    private var active: SCStream?
    private var panel: SelectionPanel?
    private var area: CaptionArea?
    private var captions = Captions()
    private var busy = false
    private var previewFrame: CGImage?
    private var reader: CaptionReader? // accessed only on queue
    private var lastFrame = Date.distantPast
    private var watchdog: Timer?
    private var stalled = false
    private var choosing = false
    private var timeout: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        var config = SCContentSharingPickerConfiguration()
        config.allowedPickerModes = [.singleWindow]
        config.allowsChangingSelectedContent = false
        picker.defaultConfiguration = config
        picker.add(self)
        choose()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let panel {
            panel.bringForward()
        } else if !choosing {
            bar.showControls()
        }
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        stop(localized("status.quit"))
        picker.remove(self)
    }

    private func display(_ status: String, line: String = "") {
        bilingual.update(line, bar: bar)
        bar.update(CaptionState(status: status, line: line))
    }

    private func stop(_ status: String) {
        timeout?.invalidate()
        timeout = nil
        watchdog?.invalidate()
        watchdog = nil
        previewFrame = nil
        bar.resetSession()
        queue.async { self.reader?.clearCache() }
        stalled = false
        choosing = false
        let old = active
        active = nil
        old?.stopCapture(completionHandler: nil)
        picker.isActive = false
        panel?.dismiss()
        panel = nil
        area = nil
        captions = Captions()
        busy = false
        display(status)
    }

    private func choose(forceSelection: Bool = false) {
        guard !choosing else { return }
        stop(localized("status.choose"))
        self.forceSelection = forceSelection
        choosing = true
        picker.isActive = true
        picker.present(using: .window)
    }

    func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {
        DispatchQueue.main.async { if self.choosing { self.stop(localized("status.cancelled")) } }
    }

    func contentSharingPickerStartDidFailWithError(_ error: Error) {
        DispatchQueue.main.async { if self.choosing { self.stop(localized("status.picker")) } }
    }

    func contentSharingPicker(_ picker: SCContentSharingPicker, didUpdateWith filter: SCContentFilter,
                              for stream: SCStream?) {
        DispatchQueue.main.async {
            guard self.choosing, stream == nil else { return }
            self.choosing = false
            guard filter.style == .window, filter.includedWindows.count == 1,
                  filter.includedWindows.first?.owningApplication?.bundleIdentifier == "com.apple.ScreenContinuity"
            else { self.stop(localized("status.wrongWindow")); return }
            self.start(filter)
        }
    }

    private func start(_ filter: SCContentFilter) {
        let size = filter.contentRect.size
        guard size.width > 0, size.height > 0 else { stop(localized("status.invalidSize")); return }
        let scale = min(2, 2200 / max(size.width, size.height))
        let config = SCStreamConfiguration()
        config.width = Int(size.width * scale)
        config.height = Int(size.height * scale)
        config.minimumFrameInterval = CMTime(value: 1, timescale: 3)
        config.queueDepth = 3
        config.showsCursor = false
        config.capturesAudio = false
        config.ignoreShadowsSingleWindow = true
        config.pixelFormat = kCVPixelFormatType_32BGRA
        let stream = SCStream(filter: filter, configuration: config, delegate: self)
        do { try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: .main) }
        catch { stop(localized("status.unavailable")); return }
        active = stream
        display(localized("status.waiting"))
        timeout = Timer.scheduledTimer(withTimeInterval: 12, repeats: false) { [weak self] _ in
            self?.stop(localized("status.noFrame"))
        }
        stream.startCapture { error in
            if error != nil {
                DispatchQueue.main.async {
                    if stream === self.active { self.stop(localized("status.captureFailed")) }
                }
            }
        }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        DispatchQueue.main.async {
            if stream === self.active { self.stop(localized("status.disconnected")) }
        }
    }

    // Delivered on main. Only the cropped CGImage goes to the serial OCR queue.
    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        guard stream === active, type == .screen, sample.isValid,
              let meta = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false)
                as? [[SCStreamFrameInfo: Any]],
              let raw = meta.first?[.status] as? Int, let status = SCFrameStatus(rawValue: raw) else { return }
        if status == .blank || status == .suspended || status == .stopped {
            stop(localized("status.blank"))
            return
        }
        guard status == .complete || status == .started, let buffer = sample.imageBuffer else { return }
        let frame = CIImage(cvPixelBuffer: buffer)
        guard let area else {
            if let image = context.createCGImage(frame, from: frame.extent) { preview(image) }
            return
        }
        process(frame, area: area, stream: stream)
    }

    private func process(_ frame: CIImage, area: CaptionArea, stream: SCStream) {
        lastFrame = Date()
        guard !busy else { return }
        let crop = area.crop(frame)
        guard let image = context.createCGImage(crop, from: crop.extent) else {
            stop(localized("status.invalidArea"))
            return
        }
        bar.ocrImage = image
        busy = true
        queue.async {
            let result = Result { () throws -> String in
                if self.reader == nil {
                    guard let path = Bundle.main.resourceURL?.appendingPathComponent("tessdata").path
                        else { throw CaptionReader.Failure.model }
                    self.reader = try CaptionReader(dataPath: path)
                }
                guard let reader = self.reader else { throw CaptionReader.Failure.model }
                return try reader.read(image)
            }
            DispatchQueue.main.async {
                guard stream === self.active else { return }
                self.busy = false
                switch result {
                case .success(let line):
                    if self.stalled {
                        self.stalled = false
                        self.captions = Captions()
                    }
                    if let text = self.captions.change(self.bar.preferredOCRLine(line)) {
                        self.display(text.isEmpty ? localized("status.noText") : localized("status.active"), line: text)
                    }
                case .failure(CaptionReader.Failure.model):
                    self.stop(localized("status.noModels"))
                case .failure:
                    self.stop(localized("status.imageFailed"))
                }
            }
        }
    }

    private func begin(_ area: CaptionArea) {
        guard let stream = active, let first = previewFrame else { stop(localized("status.retry")); return }
        self.area = area
        panel?.dismiss()
        panel = nil
        previewFrame = nil
        display(localized("status.reading"))
        // The player may be paused during selection. A static window produces no new frames.
        process(CIImage(cgImage: first), area: area, stream: stream)
        watchdog = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            guard let self, !self.stalled, !self.captions.hasText,
                  Date().timeIntervalSince(self.lastFrame) > 4 else { return }
            self.stalled = true
            self.display(localized("status.stalled"))
        }
    }

    private func preview(_ image: CGImage) {
        if panel == nil {
            timeout?.invalidate()
            let size = NSSize(width: image.width, height: image.height)
            let saved = memory.load(size)
            if let saved, saved.automatic, !forceSelection {
                previewFrame = image
                begin(saved.area)
                return
            }
            display(localized("status.confirm"))
            let window = SelectionPanel(size: size, saved: saved)
            panel = window
            window.complete = { [weak self] area in
                guard let self else { return }
                guard let area else { self.stop(localized("status.cancelled")); return }
                self.memory.save(area, size: size, automatic: self.panel?.automatic == true)
                self.begin(area)
            }
        }
        previewFrame = image
        panel?.update(image)
    }
}

let app = NSApplication.shared
let delegate = MirrorApp()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
