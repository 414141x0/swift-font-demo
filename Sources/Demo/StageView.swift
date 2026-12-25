// A window's content: takes events, draws frames, and lets input methods in.

import AppKit
import GPU
import GPUMetal
import Metal
import QuartzCore
import SwiftFont

final class StageView: NSView, @MainActor NSTextInputClient {
    var stage: any Stage { didSet { needsFrame = true; home?.invalidateCursorRects(for: self) } }
    private let painter: Painter
    private let screen = CAMetalLayer()
    private let queue: any MTLCommandQueue
    /// As many frames as the renderers have memory for.
    private let slots = DispatchSemaphore(value: 3)
    private var link: CADisplayLink?, blink: Timer?
    private var needsFrame = true
    private let start = ContinuousClock.now
    private var cpu = 0.0, worst = 0.0, gpu = 0.0, frames = 0, rate = 0, second = ContinuousClock.now
    private var bar: Looks { Looks.shared }
    private let barHeight: Double = 28

    init(_ stage: any Stage) throws {
        self.stage = stage
        painter = try Painter()
        guard let q = painter.gpu.device.makeCommandQueue() else { throw CocoaError(.featureUnsupported) }
        queue = q
        super.init(frame: NSRect(x: 0, y: 0, width: 980, height: 720))
        screen.device = painter.gpu.device
        screen.pixelFormat = .bgra8Unorm
        screen.isOpaque = true
        wantsLayer = true
        layer = screen
        registerForDraggedTypes([.fileURL])
    }
    required init?(coder: NSCoder) { nil }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    /// AppKit keeps this link right itself: it is cleared before the window goes away.
    private var home: NSWindow? { unsafe window }
    var write: WriteStage? { stage as? WriteStage }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        link?.invalidate(); blink?.invalidate()
        guard home != nil else { return }
        let l = displayLink(target: self, selector: #selector(tick))
        l.add(to: .main, forMode: .common)
        link = l
        blink = Timer.scheduledTimer(withTimeInterval: 0.55, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let w = self.write else { return }
                w.showsCaret = !w.showsCaret && self.home?.isKeyWindow == true
                self.needsFrame = true
            }
        }
    }
    override func setFrameSize(_ s: NSSize) { super.setFrameSize(s); fit() }
    override func viewDidChangeBackingProperties() { super.viewDidChangeBackingProperties(); fit() }
    private func fit() {
        let k = home?.backingScaleFactor ?? 2
        screen.contentsScale = k
        screen.drawableSize = CGSize(width: max(1, bounds.width * k), height: max(1, bounds.height * k))
        needsFrame = true
        // While a corner is dragged, there must be a picture for each size.
        if inLiveResize { screen.presentsWithTransaction = true; draw(); screen.presentsWithTransaction = false }
    }

    func invalidate() { needsFrame = true }

    // MARK: - Frames

    @objc private func tick() { if needsFrame || stage.isAnimated { draw() } }

    private func draw() {
        needsFrame = false
        slots.wait()
        guard let drawable = screen.nextDrawable(), let commands = queue.makeCommandBuffer() else { slots.signal(); return }
        let pass = MTLRenderPassDescriptor(), slots = slots
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0.975, green: 0.972, blue: 0.965, alpha: 1)
        var ms = 0.0
        do {
            let draws = try measure { try frame(width: drawable.texture.width, height: drawable.texture.height) }
            ms = draws.ms
            guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { slots.signal(); return }
            defer { encoder.endEncoding() }
            for d in draws.result { try painter.gpu.encode(d, into: encoder) }
        } catch { NSLog("frame: \(error)") }
        commands.addCompletedHandler { [weak self] c in
            slots.signal()
            let t = (c.gpuEndTime - c.gpuStartTime) * 1000
            Task { @MainActor in self?.gpu = t }
        }
        if screen.presentsWithTransaction { commands.commit(); commands.waitUntilScheduled(); drawable.present() }
        else { commands.present(drawable); commands.commit() }

        cpu = ms; worst = max(worst, ms); frames += 1
        if ContinuousClock.now - second > .seconds(1) { rate = frames; frames = 0; worst = ms; second = .now }
    }

    private func frame(width: Int, height: Int) throws -> [GPUDraw] {
        let k = screen.contentsScale, w = Double(width) / k, h = Double(height) / k
        painter.begin(width: width, height: height, scale: Float(k))
        try stage.draw(in: painter, width: w, height: h - barHeight, time: (ContinuousClock.now - start) / .seconds(1))
        painter.layer = .overlay
        painter.fill(LayoutRect(x: 0, y: h - barHeight, width: w, height: barHeight), [0.93, 0.925, 0.915, 1])
        painter.fill(LayoutRect(x: 0, y: h - barHeight, width: w, height: 1), [0, 0, 0, 0.1])
        var style = bar.style(Look(family: "SF Pro", size: 11, color: 6))
        style.features = [FontFeature("tnum")]
        let l = TextLayout(StyledText(status, style), width: .infinity)
        try painter.draw(l, at: LayoutPoint(x: 14, y: h - barHeight + (barHeight - l.height) / 2)) { self.bar.color($0) }
        return try painter.finish()
    }

    var status: String {
        "\(stage.isAnimated ? "\(rate) fps   " : "")frame \(short(cpu)) ms, worst \(short(worst))   GPU \(short(gpu)) ms   \(grouped(painter.glyphs)) glyphs   \(stage.notes)"
    }

    // MARK: - Mouse

    private func point(_ e: NSEvent) -> LayoutPoint { let p = convert(e.locationInWindow, from: nil); return LayoutPoint(x: p.x, y: p.y) }
    override func mouseDown(with e: NSEvent) {
        home?.makeFirstResponder(self)
        guard let w = write else { return }
        if hasMarkedText() { inputContext?.discardMarkedText(); unmarkText() }
        let p = w.inText(point(e))
        w.edit { $0.click(atX: p.x, y: p.y, count: e.clickCount, extending: e.modifierFlags.contains(.shift)) }
        needsFrame = true
    }
    override func mouseDragged(with e: NSEvent) {
        guard let w = write else { return }
        let p = w.inText(point(e))
        w.edit { $0.drag(toX: p.x, y: p.y) }
        needsFrame = true
        autoscroll(with: e)
    }
    override func scrollWheel(with e: NSEvent) {
        let k = e.hasPreciseScrollingDeltas ? 1.0 : 16.0
        stage.scroll(by: LayoutPoint(x: e.scrollingDeltaX * k, y: e.scrollingDeltaY * k))
        needsFrame = true
    }
    override func magnify(with e: NSEvent) { stage.magnify(by: 1 + e.magnification, at: point(e)); needsFrame = true }
    override func resetCursorRects() { if write != nil { addCursorRect(bounds, cursor: .iBeam) } }

    override func draggingEntered(_ sender: any NSDraggingInfo) -> NSDragOperation { .copy }
    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        guard let url = NSURL(from: sender.draggingPasteboard) as URL? else { return false }
        return open(url)
    }
    @discardableResult func open(_ url: URL) -> Bool {
        guard let data = try? Data(contentsOf: url) else { return false }
        stage = WriteStage(string: String(decoding: data, as: UTF8.self))
        home?.title = url.lastPathComponent
        return true
    }

    // MARK: - Keys

    override func keyDown(with e: NSEvent) { if write != nil { interpretKeyEvents([e]) } else { super.keyDown(with: e) } }

    func edit(_ body: (inout TextEditor) -> Void) {
        guard let w = write else { return NSSound.beep() }
        w.edit(body)
        needsFrame = true
        inputContext?.invalidateCharacterCoordinates()
    }

    override func doCommand(by s: Selector) {
        let name = NSStringFromSelector(s)
        // `moveWordLeftAndModifySelection:` and its many relatives.
        let extending = name.hasSuffix("AndModifySelection:")
        let base = extending ? String(name.dropLast("AndModifySelection:".count)) : String(name.dropLast())
        switch base {
        case "moveLeft": edit { $0.move(.left, extending: extending) }
        case "moveRight": edit { $0.move(.right, extending: extending) }
        case "moveUp": edit { $0.move(.up, extending: extending) }
        case "moveDown": edit { $0.move(.down, extending: extending) }
        case "moveForward": edit { $0.move(.character, forward: true, extending: extending) }
        case "moveBackward": edit { $0.move(.character, forward: false, extending: extending) }
        case "moveWordLeft": edit { $0.move(.left, by: .word, extending: extending) }
        case "moveWordRight": edit { $0.move(.right, by: .word, extending: extending) }
        case "moveWordForward": edit { $0.move(.word, forward: true, extending: extending) }
        case "moveWordBackward": edit { $0.move(.word, forward: false, extending: extending) }
        case "moveToLeftEndOfLine": edit { $0.move(.left, by: .line, extending: extending) }
        case "moveToRightEndOfLine": edit { $0.move(.right, by: .line, extending: extending) }
        case "moveToBeginningOfLine": edit { $0.move(.line, forward: false, extending: extending) }
        case "moveToEndOfLine": edit { $0.move(.line, forward: true, extending: extending) }
        case "moveToBeginningOfParagraph", "moveParagraphBackward": edit { $0.move(.paragraph, forward: false, extending: extending) }
        case "moveToEndOfParagraph", "moveParagraphForward": edit { $0.move(.paragraph, forward: true, extending: extending) }
        case "moveToBeginningOfDocument": edit { $0.move(.document, forward: false, extending: extending) }
        case "moveToEndOfDocument": edit { $0.move(.document, forward: true, extending: extending) }
        case "deleteBackward": edit { $0.delete() }
        case "deleteForward": edit { $0.delete(forward: true) }
        case "deleteWordBackward": edit { $0.delete(.word) }
        case "deleteWordForward": edit { $0.delete(.word, forward: true) }
        case "deleteToBeginningOfLine": edit { $0.delete(.line) }
        case "deleteToEndOfLine", "deleteToEndOfParagraph": edit { $0.delete(.line, forward: true) }
        case "insertNewline", "insertLineBreak", "insertNewlineIgnoringFieldEditor": edit { $0.insert("\n") }
        case "insertTab": edit { $0.insert("\t") }
        case "insertBacktab": edit { $0.indent(by: -1) }
        case "scrollPageUp", "pageUp": stage.scroll(by: LayoutPoint(x: 0, y: bounds.height * 0.9)); needsFrame = true
        case "scrollPageDown", "pageDown": stage.scroll(by: LayoutPoint(x: 0, y: bounds.height * -0.9)); needsFrame = true
        case "scrollToBeginningOfDocument": stage.scroll(by: LayoutPoint(x: 0, y: 1e9)); needsFrame = true
        case "scrollToEndOfDocument": stage.scroll(by: LayoutPoint(x: 0, y: -1e9)); needsFrame = true
        default: break
        }
    }

    // MARK: - Input methods

    // They count UTF-16 from the start of what they take for the text. That is the caret's paragraph here: counting from the
    // start of a book for every letter would take longer than all the rest.
    private var context: (start: Int, text: String) {
        guard let e = write else { return (0, "") }
        let at = (e.editor.markedRange ?? e.editor.selection.range).lowerBound, l = e.editor.layout
        let r = l.paragraphs[l.lines[l.line(at: TextPosition(at))].paragraph].range
        return (r.lowerBound, e.editor.text.string(r))
    }
    private func utf16(_ r: Range<Int>, _ c: (start: Int, text: String)) -> NSRange {
        func at(_ i: Int) -> Int { c.text.utf16.distance(from: c.text.startIndex, to: c.text.utf8.index(c.text.startIndex, offsetBy: min(max(0, i - c.start), c.text.utf8.count))) }
        let a = at(r.lowerBound)
        return NSRange(location: a, length: at(r.upperBound) - a)
    }
    private func bytes(_ r: NSRange, _ c: (start: Int, text: String)) -> Range<Int>? {
        guard r.location != NSNotFound, let s = Range(r, in: c.text) else { return nil }
        return c.start + s.lowerBound.utf16Offset8(in: c.text)..<c.start + s.upperBound.utf16Offset8(in: c.text)
    }
    private func plain(_ s: Any) -> String { (s as? NSAttributedString)?.string ?? s as? String ?? "" }

    func insertText(_ string: Any, replacementRange: NSRange) {
        let c = context, range = bytes(replacementRange, c)
        edit { e in
            if let range, e.markedRange == nil { e.selection = TextSelection(range) }
            e.insert(self.plain(string))
        }
    }
    func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        let s = plain(string), c = context, range = bytes(replacementRange, c), part = bytes(selectedRange, (0, s))
        edit { e in
            if let range, e.markedRange == nil { e.selection = TextSelection(range) }
            e.mark(s, selection: part)
        }
    }
    func unmarkText() { edit { $0.unmark() } }
    func selectedRange() -> NSRange { write.map { utf16($0.editor.selection.range, context) } ?? NSRange(location: NSNotFound, length: 0) }
    func markedRange() -> NSRange { write?.editor.markedRange.map { utf16($0, context) } ?? NSRange(location: NSNotFound, length: 0) }
    func hasMarkedText() -> Bool { write?.editor.markedRange != nil }
    func attributedSubstring(forProposedRange range: NSRange, actualRange: NSRangePointer?) -> NSAttributedString? {
        let c = context, all = NSRange(location: 0, length: c.text.utf16.count), r = NSIntersectionRange(range, all)
        guard r.length > 0, let s = Range(r, in: c.text) else { return nil }
        unsafe actualRange?.pointee = r
        return NSAttributedString(string: String(c.text[s]))
    }
    func validAttributesForMarkedText() -> [NSAttributedString.Key] { [] }
    func firstRect(forCharacterRange range: NSRange, actualRange: NSRangePointer?) -> NSRect {
        guard let w = write, let window = home else { return .zero }
        var r = w.caretOnScreen
        if let b = bytes(range, context) {
            let at = w.editor.layout.caret(at: TextPosition(b.lowerBound)).frame, now = w.editor.caret.frame
            r.x += at.x - now.x; r.y += at.y - now.y
        }
        return window.convertToScreen(convert(NSRect(x: CGFloat(r.x), y: CGFloat(r.y), width: CGFloat(max(1, r.width)), height: CGFloat(max(1, r.height))), to: nil))
    }
    func characterIndex(for point: NSPoint) -> Int {
        guard let w = write, let window = home else { return NSNotFound }
        let p = convert(window.convertPoint(fromScreen: point), from: nil), q = w.inText(LayoutPoint(x: p.x, y: p.y)), at = w.editor.layout.position(atX: q.x, y: q.y).offset
        let c = context
        return at < c.start || at > c.start + c.text.utf8.count ? NSNotFound : utf16(at..<at, c).location
    }
}

extension String.Index {
    /// How many bytes come before it.
    func utf16Offset8(in s: String) -> Int { s.utf8.distance(from: s.startIndex, to: self) }
}
