// Three ways to give every frame as much to do as it can take.

import Foundation
import SwiftFont

/// The window full of tiny letters, which all move in every frame.
final class FloodStage: Stage {
    private var size = 9.0, columns: [TextLayout] = [], width: Double = 0, height: Double = 0, shown = 0
    private let text = Samples.long(400_000)
    private static let shapers = ShaperPool()
    private static let ink: [RGBA] = [[0.12, 0.13, 0.17, 1], [0.1, 0.38, 0.8, 1], [0.78, 0.18, 0.16, 1], [0.12, 0.5, 0.27, 1], [0.47, 0.25, 0.73, 1]]

    var isAnimated: Bool { true }
    var notes: String { "\(short(size)) pt   ⌘+ and ⌘− change it" }
    func adjust(_ up: Bool) { size = min(40, max(2, up ? size * 1.2 : size / 1.2)); columns = [] }

    func draw(in p: Painter, width: Double, height: Double, time: Double) throws {
        let gap = 10.0, each = max(60, size * 26)
        if columns.isEmpty || width != self.width || height != self.height {
            self.width = width; self.height = height
            let style = TextStyle(Looks.shared.cascade(Look(family: "SF Pro")), size: Float(size))
            columns = [TextLayout(StyledText(text, style), width: Float(each - gap), shapers: Self.shapers)]
        }
        let l = columns[0], n = Int((width / each).rounded(.up))
        for c in 0..<n {
            // Each column shows another part, and every second one runs the other way.
            let part = l.height / Double(n), run = (time * 40 * (1 + Double(c % 5) / 4)).truncatingRemainder(dividingBy: max(1, part - height))
            let top = Double(c) * part + (c % 2 == 0 ? run : max(0, part - height) - run)
            let lines = l.lines(in: LayoutRect(x: 0, y: top - 10, width: each, height: height + 20)), color = Self.ink[c % Self.ink.count]
            p.draw(l, lines: lines, at: LayoutPoint(x: Double(c) * each + gap / 2, y: -top)) { _ in color }
        }
    }
}

/// Every letter is a font of its own, and another one in the next frame: read, shaped, laid out and drawn anew.
final class WaveStage: Stage {
    private let face: ShapingFace?, axes: [VariationAxis]
    private var steps = 0, size: Float = 58, shaper = TextShaper(), ms = 0.0
    private let words = "Weight and width run through these lines like wind through a field, and no two letters are ever the same font. Nothing here was drawn before."

    init() {
        // The system's own font has axes for weight and width.
        face = SystemFonts.shared.font("SF Pro").map { $0.shaping.face } ?? nil
        axes = face?.font.axes ?? []
    }
    var isAnimated: Bool { true }
    var notes: String { "\(words.count) fonts made in each frame   shaped and laid out in \(short(ms)) ms" }
    func adjust(_ up: Bool) { size = min(200, max(12, up ? size * 1.15 : size / 1.15)) }

    func draw(in p: Painter, width: Double, height: Double, time: Double) throws {
        guard let face else { return }
        let made = measure { () -> TextLayout in
            var text: StyledText?
            for (i, c) in words.enumerated() {
                let a = Float(sin(time * 2.2 - Double(i) * 0.13)), b = Float(sin(time * 1.3 + Double(i) * 0.07))
                let set = axes.compactMap { x -> (Tag, Float)? in
                    x.tag == .wght ? (.wght, x.minimum + (x.maximum - x.minimum) * (a + 1) / 2) : x.tag == .wdth ? (.wdth, x.minimum + (x.maximum - x.minimum) * (b + 1) / 2) : nil
                }
                let style = TextStyle(TextFont(face, axes: set), size: size, tag: i)
                if text == nil { text = StyledText(String(c), style) } else { text!.append(String(c), style) }
            }
            return TextLayout(text ?? StyledText("", TextStyle(FontCascade([]))), width: Float(max(100, width - 120)), shaper: &shaper)
        }
        ms = made.ms
        let l = made.result, n = Float(words.count)
        p.draw(l, at: LayoutPoint(x: 60, y: max(40, (height - l.height) / 2))) { i in
            let h = Float(i) / n * 5 + Float(time) * 0.4
            return [0.45 + 0.4 * Float(sin(Double(h))), 0.3 + 0.2 * Float(sin(Double(h) + 2.1)), 0.55 + 0.4 * Float(sin(Double(h) + 4.2)), 1]
        }
    }
}

/// From a whole book to a single letter and back, from outlines all the way.
final class ZoomStage: Stage {
    private let book = TextLayout(StyledText(Samples.long(600_000), Looks.shared.style(Look(size: 15))), width: 560, shapers: ShaperPool())
    private var zoom = 0.0, middle = LayoutPoint.zero, isFree = false
    private var width: Double = 0, height: Double = 0
    private let columns = 18, each = 610.0
    private var tall: Double { book.height / Double(columns) }

    var isAnimated: Bool { !isFree }
    var notes: String { "\(short(zoom * 100)) %   \(isFree ? "scroll and pinch" : "pinch or scroll to take over")   \(grouped(book.lines.count)) lines" }

    func draw(in p: Painter, width: Double, height: Double, time: Double) throws {
        self.width = width; self.height = height
        let least = min(width / (each * Double(columns)), height / tall) * 0.95
        if !isFree {
            let t = (1 - Foundation.cos(time * 0.35)) / 2
            zoom = exp(log(least) + t * (log(300) - log(least)))
            // Heads for one letter as it comes nearer.
            let line = book.lines[book.line(at: TextPosition(book.lines[book.lines.count / 2 + 9].range.lowerBound))], k = 1 - pow(1 - t, 6)
            let goal = LayoutPoint(x: each * Double(columns / 2) + 7.3, y: line.baseline - tall * Double(columns / 2) - 5), start = LayoutPoint(x: each * Double(columns) / 2, y: tall / 2)
            middle = start + (goal - start) * k
        }
        let corner = LayoutPoint(x: width / 2 - middle.x * zoom, y: height / 2 - middle.y * zoom)
        p.fill(LayoutRect(x: corner.x - 50 * zoom, y: corner.y - 50 * zoom, width: (each * Double(columns) + 50) * zoom, height: (tall + 100) * zoom), [1, 1, 1, 1])
        p.outlinesAbove = 0
        for c in 0..<columns {
            let x = corner.x + Double(c) * each * zoom, top = Double(c) * tall
            if x > width || x + each * zoom < 0 { continue }
            let from = max(top, top - corner.y / zoom - 20), to = min(top + tall, top + (height - corner.y) / zoom + 20)
            if to <= from { continue }
            var lines = book.lines(in: LayoutRect(x: 0, y: from, width: each, height: to - from))
            // A line that is in two columns belongs to the first.
            if let f = lines.first, book.lines[f].top < top { lines = f + 1..<max(lines.upperBound, f + 1) }
            p.draw(book, lines: lines, at: LayoutPoint(x: x, y: corner.y - top * zoom), zoom: zoom) { Looks.shared.color($0) }
        }
    }
    func scroll(by d: LayoutPoint) { isFree = true; middle = middle - d * (1 / zoom) }
    func magnify(by k: Double, at p: LayoutPoint) {
        isFree = true
        let from = LayoutPoint(x: p.x - width / 2, y: p.y - height / 2)
        let to = min(20_000, max(0.01, zoom * k))
        middle = middle + from * (1 / zoom - 1 / to)
        zoom = to
    }
    func adjust(_ up: Bool) { magnify(by: up ? 1.4 : 1 / 1.4, at: LayoutPoint(x: width / 2, y: height / 2)) }
}
