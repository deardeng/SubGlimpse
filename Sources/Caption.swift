import CoreImage

// NSView, the preview and Core Image all use lower-left coordinates.
struct CaptionArea {
    let fraction: CGRect

    init?(_ selection: CGRect, in bounds: CGRect) {
        let r = selection.standardized.intersection(bounds)
        guard !r.isNull, r.width >= 32, r.height >= 9 else { return nil }
        fraction = CGRect(x: (r.minX - bounds.minX) / bounds.width,
                          y: (r.minY - bounds.minY) / bounds.height,
                          width: r.width / bounds.width, height: r.height / bounds.height)
    }

    func rect(in bounds: CGRect) -> CGRect {
        CGRect(x: bounds.minX + fraction.minX * bounds.width,
               y: bounds.minY + fraction.minY * bounds.height,
               width: fraction.width * bounds.width, height: fraction.height * bounds.height)
    }

    func crop(_ frame: CIImage) -> CIImage {
        frame.cropped(to: rect(in: frame.extent).integral.intersection(frame.extent))
    }
}

// Persist only normalized geometry; never a preview frame, app title or subtitle.
struct AreaMemory {
    let defaults: UserDefaults

    private func key(_ size: CGSize) -> String {
        size.width > size.height ? "selection.landscape" : "selection.portrait"
    }

    func save(_ area: CaptionArea, size: CGSize, automatic: Bool) {
        let f = area.fraction
        defaults.set([size.width / size.height, f.minX, f.minY, f.width, f.height].map { Double($0) },
                     forKey: key(size))
        defaults.set(automatic, forKey: key(size) + ".automatic")
    }

    func load(_ size: CGSize) -> (area: CaptionArea, automatic: Bool)? {
        guard let values = defaults.array(forKey: key(size)) as? [Double], values.count == 5,
              values.allSatisfy({ $0.isFinite }), size.width > 0, size.height > 0,
              abs(values[0] * size.height / size.width - 1) < 0.04 else { return nil }
        let rect = CGRect(x: values[1] * size.width, y: values[2] * size.height,
                          width: values[3] * size.width, height: values[4] * size.height)
        let bounds = CGRect(origin: .zero, size: size)
        guard bounds.insetBy(dx: -0.01, dy: -0.01).contains(rect),
              let area = CaptionArea(rect, in: bounds) else { return nil }
        return (area, defaults.bool(forKey: key(size) + ".automatic"))
    }
}

// Only use this object on the serial OCR queue. The two models stay in
// memory; frame data stays local and is cleared after every recognition.
final class CaptionReader {
    private let engine: OpaquePointer
    private var previous: [UInt64] = []
    private var previousWidth = 0
    private var previousLine = ""
    private(set) var recognitionCount = 0
    private var lastRead = Date.distantPast

    func clearCache() {
        previous = []
        previousLine = ""
    }

    // Compare a 1-bit foreground mask to the last OCR input, not the last
    // frame. Ignore minor compression noise but periodically verify small changes.
    private func sameFrame(_ pixels: UnsafePointer<UInt8>, width: Int, height: Int) -> Bool {
        let count = width * height
        var mask = [UInt64](repeating: 0, count: (count + 63) / 64)
        for i in 0..<count where pixels[i] < 128 {
            mask[i >> 6] |= 1 << (i & 63)
        }
        if previousWidth == width, previous.count == mask.count {
            var changed = 0
            for i in mask.indices {
                changed += (mask[i] ^ previous[i]).nonzeroBitCount
                if changed > count / 1200 { break }
            }
            if changed == 0 || (changed <= count / 1200 && Date().timeIntervalSince(lastRead) < 1.5) {
                return true
            }
        }
        previousWidth = width
        previous = mask
        lastRead = Date()
        return false
    }
    enum Failure: Error { case model, image }

    init(dataPath: String) throws {
        guard let api = TessBaseAPICreate() else { throw Failure.model }
        guard TessBaseAPIInit3(api, dataPath, "chi_sim+eng") == 0 else {
            TessBaseAPIDelete(api)
            throw Failure.model
        }
        engine = api
        TessBaseAPISetPageSegMode(engine, PSM_SINGLE_BLOCK)
    }

    deinit { TessBaseAPIDelete(engine) }

    func read(_ image: CGImage) throws -> String {
        let scale = image.height <= 64 && image.width <= 1150 ? 2 : 1
        let w = image.width * scale, h = image.height * scale
        guard let gray = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                   space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue),
              let data = gray.data else { throw Failure.image }
        gray.interpolationQuality = .high
        gray.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let pixels = data.assumingMemoryBound(to: UInt8.self)
        // Invert white-on-dark subtitles. Suppress the darker video background.
        var sum = 0
        for i in stride(from: 0, to: w*h, by: 7) { sum += Int(pixels[i]) }
        if sum * 7 < 150 * w * h {
            for i in 0..<(w*h) { pixels[i] = UInt8(clamping: (243 - Int(pixels[i])) * 3) }
        }
        if sameFrame(pixels, width: w, height: h) { return previousLine }
        recognitionCount += 1
        previousLine = ""
        TessBaseAPISetImage(engine, pixels, Int32(w), Int32(h), 1, Int32(w))
        defer { TessBaseAPIClear(engine) }
        TessBaseAPISetSourceResolution(engine, 160)
        previousLine = recognizedText()
        return previousLine
    }

    // Score lines independently. A strong subtitle must not lend its confidence
    // to a much weaker "line" formed by moving objects underneath it.
    private func recognizedText() -> String {
        guard TessBaseAPIRecognize(engine, nil) == 0, let it = TessBaseAPIGetIterator(engine) else { return "" }
        defer { TessResultIteratorDelete(it) }
        guard let page = TessResultIteratorGetPageIterator(it) else { return "" }
        func text(_ level: TessPageIteratorLevel) -> String {
            guard let value = TessResultIteratorGetUTF8Text(it, level) else { return "" }
            defer { TessDeleteText(value) }
            return String(cString: value).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        }

        var lines: [CaptionLine] = []
        repeat {
            if TessPageIteratorIsAtBeginningOf(page, RIL_TEXTLINE) != 0 {
                lines.append(CaptionLine(text: text(RIL_TEXTLINE),
                                         confidence: TessResultIteratorConfidence(it, RIL_TEXTLINE)))
            }
            var left: Int32 = 0, top: Int32 = 0, right: Int32 = 0, bottom: Int32 = 0
            if !lines.isEmpty, TessPageIteratorBoundingBox(page, RIL_WORD, &left, &top, &right, &bottom) != 0 {
                let word = CaptionLine.Word(text: text(RIL_WORD), confidence: TessResultIteratorConfidence(it, RIL_WORD),
                                            left: Int(left), right: Int(right), height: Int(bottom - top))
                lines[lines.count - 1].words.append(word)
            }
        } while TessResultIteratorNext(it, RIL_WORD) != 0
        return CaptionLine.join(lines)
    }
}

struct CaptionLine {
    struct Word {
        let text: String
        let confidence: Float
        let left, right, height: Int
    }
    let text: String
    let confidence: Float
    var words: [Word] = []

    // Only remove isolated, weak edge tokens. Keep the original line's
    // punctuation and CJK spacing instead of reassembling words with spaces.
    private var cleaned: String {
        guard words.count >= 3 else { return text }
        let medianHeight = words.map(\.height).sorted()[words.count / 2]
        let gap = max(8, medianHeight * 3 / 2)
        var result = text[...]
        for i in 1..<words.count where words[i].left - words[i - 1].right > gap {
            let left = words.prefix(i), right = words.dropFirst(i)
            // Require a much stronger main group, not merely a short word.
            func noise(_ group: ArraySlice<Word>, beside main: ArraySlice<Word>) -> Bool {
                group.count <= 3 && main.count >= 2 &&
                group.allSatisfy { $0.text.count <= 3 && $0.confidence < 76 } &&
                main.contains { $0.confidence >= 80 }
            }
            if noise(left, beside: right) {
                let prefix = left.map(\.text).joined(separator: " ")
                if result.hasPrefix(prefix) { result = result.dropFirst(prefix.count) }
            } else if noise(right, beside: left) {
                let suffix = right.map(\.text).joined(separator: " ")
                if result.hasSuffix(suffix) { result = result.dropLast(suffix.count) }
            }
        }
        return result.trimmingCharacters(in: .whitespaces)
    }

    // Table edges often appear as detached slashes/dashes (including 一).
    // Work on whole edge tokens only; do not strip punctuation inside speech.
    private static func cleanEdges(_ line: String) -> String {
        var tokens = line.split(separator: " ")[...]
        guard tokens.filter({ $0.contains { $0.isASCII && $0.isLetter } }).count >= 2 else { return line }
        let marks = #"/\|<>_—–-一二.,，"#
        func debris(_ token: Substring) -> Bool { token.allSatisfy { marks.contains($0) } }
        func noisy(_ run: ArraySlice<Substring>) -> Bool {
            let chars = run.joined()
            return chars.contains(where: { #"/\|<>_"#.contains($0) })
                || (chars.count > 1 && chars.contains(where: { "一二—–-".contains($0) }))
        }
        let start = tokens.prefix(while: debris)
        if noisy(start) {
            tokens = tokens.dropFirst(start.count)
            // A lone spurious glyph can split a long run of detected marks.
            if start.count >= 2, let first = tokens.first, first.count == 1,
               first.first?.isUppercase == true, first != "I", first != "A" {
                let more = tokens.dropFirst().prefix(while: debris)
                if more.count >= 2 && noisy(more) { tokens = tokens.dropFirst(1 + more.count) }
            }
        }
        let end = tokens.lastIndex(where: { !debris($0) }).map { $0 + 1 } ?? tokens.endIndex
        if noisy(tokens[end...]) { tokens = tokens[..<end] }
        return tokens.joined(separator: " ")
    }

    static func join(_ lines: [CaptionLine]) -> String {
        let best = lines.map(\.confidence).max() ?? 0
        let accepted = lines.filter { $0.confidence >= max(40, best * 0.68) }
        return String(accepted.map { cleanEdges($0.cleaned) }.filter { !$0.isEmpty }.joined(separator: " ").prefix(250))
    }
}

// Tolerate a single missed frame, but don't keep an old sentence indefinitely.
struct Captions {
    private var misses = 0
    private var last: String?
    private var pending: String?
    var hasText: Bool { !(last ?? "").isEmpty }

    mutating func change(_ line: String) -> String? {
        misses = line.isEmpty ? misses + 1 : 0
        // A changing background can add a different little tail every frame.
        // Confirm only those near-duplicates; real cue switches stay immediate.
        if let last, line != last, last.count >= 15, line.count >= 15, pending != line {
            let prefix = last.commonPrefix(with: line)
            let longest = max(last.count, line.count)
            if prefix.count >= 15, longest - prefix.count <= 10, prefix.count * 4 >= longest * 3 {
                pending = line
                return nil
            }
        }
        pending = nil
        guard line != last, last == nil || !line.isEmpty || misses >= 2 else { return nil }
        last = line
        return line
    }
}
