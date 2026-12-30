import AppKit
import CoreImage

@main
enum CaptionTests {
    static func main() {
        do { try run() }
        catch { print("OCR error:", error); exit(1) }
    }
    static func run() throws {
        _ = NSApplication.shared
        let bounds = CGRect(x: 0, y: 0, width: 480, height: 270)
        precondition(CaptionArea(CGRect(x: 0, y: 0, width: 5, height: 2), in: bounds) == nil)
        let area = CaptionArea(CGRect(x: 475, y: 80, width: -470, height: -65), in: bounds)!
        let suite = "local.subglimpse.test." + UUID().uuidString
        let memory = AreaMemory(defaults: UserDefaults(suiteName: suite)!)
        defer { memory.defaults.removePersistentDomain(forName: suite) }
        precondition(memory.load(bounds.size) == nil)
        memory.save(area, size: bounds.size, automatic: true)
        let saved = memory.load(CGSize(width: 960, height: 540))!
        precondition(saved.automatic && saved.area.fraction == area.fraction)
        precondition(memory.load(CGSize(width: 270, height: 480)) == nil)
        precondition(memory.load(CGSize(width: 500, height: 455)) == nil)
        memory.save(area, size: CGSize(width: 270, height: 480), automatic: false)
        precondition(memory.load(CGSize(width: 270, height: 480))?.automatic == false)
        precondition(memory.load(bounds.size)?.automatic == true)
        print("Selection restore, orientation & aspect checks: OK")
        let context = CIContext()
        let reader = try CaptionReader(dataPath: CommandLine.arguments.dropFirst().first ?? "Resources/tessdata")
        // Location is intentionally near the bottom and selected right-to-left.
        // A flipped or unscaled crop will read the wrong text.
        for text in ["今天我们来聊聊人工智能", "这是第二段播客字幕", "Hello from SubGlimpse"] {
            let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 960, pixelsHigh: 540,
                                          bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                          isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
            NSColor.black.setFill()
            NSRect(x: 0, y: 0, width: 960, height: 540).fill()
            let style: [NSAttributedString.Key: Any] = [.font: NSFont.boldSystemFont(ofSize: text.hasPrefix("这是") ? 24 : 44),
                                                       .foregroundColor: NSColor.white]
            ("Outside selection" as NSString).draw(at: NSPoint(x: 140, y: 430), withAttributes: style)
            (text as NSString).draw(at: NSPoint(x: 140, y: 65), withAttributes: style)
            NSGraphicsContext.restoreGraphicsState()
            let crop = area.crop(CIImage(cgImage: bitmap.cgImage!))
            precondition(crop.extent == CGRect(x: 10, y: 30, width: 940, height: 130))
            let result = try reader.read(context.createCGImage(crop, from: crop.extent)!)
            print("Tesseract:", result)
            guard result.replacingOccurrences(of: " ", with: "") == text.replacingOccurrences(of: " ", with: "") else {
                print("Expected:", text)
                exit(1)
            }
        }
        // Regression: a narrow 878 × 56 strip alternating between text and blank frames.
        let sample = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 878, pixelsHigh: 56,
                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                         isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: sample)
        NSGradient(starting: .black, ending: .darkGray)!.draw(in: NSRect(x: 0, y: 0, width: 878, height: 56), angle: 20)
        let blank = context.createCGImage(CIImage(color: .black), from: CGRect(x: 0, y: 0, width: 878, height: 56))!
        let sentence = "我们正在收听这一期播客的内容"
        (sentence as NSString).draw(at: NSPoint(x: 180, y: 12), withAttributes: [
            .font: NSFont.boldSystemFont(ofSize: 28), .foregroundColor: NSColor.white])
        NSGraphicsContext.restoreGraphicsState()
        let image = sample.cgImage!
        let start = Date()
        for i in 0..<24 {
            let result = try reader.read(i % 3 == 0 ? blank : image)
            if result.replacingOccurrences(of: " ", with: "") != (i % 3 == 0 ? "" : sentence) {
                print("878x56 regression at frame", i, ":", result)
                exit(1)
            }
        }
        print("878x56 alternating frames: OK, 24 frames in", Date().timeIntervalSince(start), "s")
        reader.clearCache()
        let before = reader.recognitionCount
        for _ in 0..<60 {
            let line = try reader.read(image)
            precondition(line.replacingOccurrences(of: " ", with: "") == sentence)
        }
        precondition(reader.recognitionCount == before + 1)
        let empty = try reader.read(blank)
        precondition(empty.isEmpty && reader.recognitionCount == before + 2)
        print("60 equal frames: 1 OCR call; first changed frame recognized immediately")
        var lines = Captions()
        precondition(lines.change("") == "" && !lines.hasText)
        precondition(lines.change("你好") == "你好")
        precondition(lines.change("你好") == nil)
        precondition(lines.change("") == nil)
        precondition(lines.change("") == "")
        precondition(lines.change("下一句") == "下一句")
        let cue = "it wasn't an international trip like yours"
        let main = CaptionLine(text: cue, confidence: 95)
        let artifact = CaptionLine(text: "p OU a", confidence: 35)
        let second = CaptionLine(text: "和你的旅行不同", confidence: 87)
        precondition(CaptionLine.join([main, artifact]) == cue)
        precondition(CaptionLine.join([artifact, main, second]) == cue + " 和你的旅行不同")
        precondition(CaptionLine.join([artifact]) == "")
        typealias Word = CaptionLine.Word
        let tokens = [
            Word(text: "like", confidence: 96, left: 10, right: 44, height: 20),
            Word(text: "yours", confidence: 92, left: 50, right: 101, height: 21),
            Word(text: "p", confidence: 21, left: 184, right: 196, height: 22),
            Word(text: "OU", confidence: 36, left: 202, right: 221, height: 19),
            Word(text: "a", confidence: 25, left: 225, right: 235, height: 17)
        ]
        let loose = CaptionLine(text: "like yours p OU a", confidence: 54, words: tokens)
        precondition(CaptionLine.join([loose]) == "like yours")
        let number = Word(text: "42", confidence: 96, left: 181, right: 204, height: 20)
        let numbered = CaptionLine(text: "like yours 42", confidence: 94, words: Array(tokens.prefix(2)) + [number])
        precondition(CaptionLine.join([numbered]) == "like yours 42")
        func clean(_ input: String) -> String {
            CaptionLine.join([CaptionLine(text: input, confidence: 90)])
        }
        precondition(clean("felt a bit inspired to think about your own trip \\") == "felt a bit inspired to think about your own trip")
        precondition(clean("二 一 and maybe") == "and maybe")
        precondition(clean("， / <一 . Y / 一一 二 wehopeyouenjoyed listening -一") == "wehopeyouenjoyed listening")
        precondition(clean("/ <一 we hope you enjoyed listening -一") == "we hope you enjoyed listening")
        precondition(clean("it's a 50/50 split —") == "it's a 50/50 split —")
        precondition(clean("第一 二 三") == "第一 二 三")
        precondition(clean("Should I go?") == "Should I go?")
        let base = "I didn't want beaches or big cities —"
        precondition(lines.change(base) == base)
        for noise in [" 4 el", " 4 Oe", " an el", "", " a —_— So", " 6 rr —", " ’ To"] {
            precondition(lines.change(base + noise) == nil)
        }
        precondition(lines.change(base + " really") == nil)
        precondition(lines.change(base + " really") == base + " really")
        precondition(lines.change("I wanted nature so you chose Colorado") != nil)
        print("Crop / Tesseract / line filtering / tail stability: OK")
    }
}
