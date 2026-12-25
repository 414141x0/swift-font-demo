// The editor.

import Foundation
import SwiftFont

final class WriteStage: Stage {
    private(set) var editor: TextEditor
    private(set) var offset = LayoutPoint.zero
    private var width: Double = 0, height: Double = 0
    private static let shapers = ShaperPool()
    private let margin: Double = 48, widest: Double = 760
    /// The caret is there for half a second, and gone for the next.
    var showsCaret = true
    private var lastEdit = 0.0, openTime = 0.0
    private(set) var isVertical = false

    init(_ text: StyledText) {
        let (layout, ms) = measure { TextLayout(text, width: 700, shapers: Self.shapers) }
        editor = TextEditor(text, layout: layout)
        editor.startsLists = true
        openTime = ms
    }
    convenience init(string: String) { self.init(StyledText(string, Looks.shared.style(Look(size: 15)))) }

    var isAnimated: Bool { false }
    var notes: String {
        "\(grouped(editor.text.count)) bytes   \(grouped(editor.layout.lines.count)) lines   laid out in \(short(openTime)) ms   last edit \(short(lastEdit)) ms"
    }

    // MARK: - Drawing

    /// Where the layout's corner is on the screen.
    private var origin: LayoutPoint { LayoutPoint(x: left - offset.x, y: margin - offset.y) }
    private var left: Double { isVertical ? margin : max(margin, (width - widest) / 2) }
    private var room: LayoutPoint { LayoutPoint(x: max(40, width - 2 * left), y: max(40, height - margin * 1.5)) }

    func draw(in p: Painter, width: Double, height: Double, time: Double) throws {
        if width != self.width || height != self.height {
            let isFirst = self.width == 0
            self.width = width; self.height = height
            editor.resize(to: Float(isVertical ? room.y : room.x), shapers: Self.shapers)
            offset = isFirst && isVertical ? LayoutPoint(x: editor.layout.height - room.x, y: 0) : clamped(offset)
        }
        let o = origin, view = LayoutRect(x: -o.x - 60, y: -o.y - 60, width: width + 120, height: height + 120)
        let lines = editor.layout.lines(in: view)
        // Only what can be seen: all of a long text may be selected.
        if !lines.isEmpty {
            let seen = editor.layout.lines[lines.lowerBound].range.lowerBound..<editor.layout.lines[lines.upperBound - 1].range.upperBound
            func shown(_ r: LayoutRect) -> LayoutRect { LayoutRect(x: r.x + o.x, y: r.y + o.y, width: r.width, height: r.height) }
            let chosen = editor.selection.range.clamped(to: seen)
            if !chosen.isEmpty { for r in editor.layout.selection(chosen) { p.fill(shown(r), [0.3, 0.55, 1, 0.28]) } }
            if let marked = editor.markedRange?.clamped(to: seen), !marked.isEmpty {
                for (_, r) in editor.layout.decoration(.underline, marked) { p.fill(shown(r), [0.13, 0.13, 0.15, 0.8]) }
            }
            p.draw(editor.layout, lines: lines, at: o) { Looks.shared.color($0) }
            if showsCaret, editor.selection.isEmpty {
                let c = shown(editor.caret.frame), thick: Double = 1.5
                p.fill(LayoutRect(x: c.x - thick / 2, y: c.y - (isVertical ? thick / 2 : 0), width: max(c.width, thick), height: max(c.height, thick)), [0.1, 0.38, 0.9, 1])
            }
        }
        // Where in the text this is.
        let all = isVertical ? editor.layout.height : editor.layout.height + margin * 1.5, seen = isVertical ? room.x : height
        if all > seen {
            let track = (isVertical ? width : height) - 8, size = max(30, track * seen / all), at = 4 + (track - size) * min(1, max(0, (isVertical ? offset.x : offset.y) / (all - seen)))
            p.fill(isVertical ? LayoutRect(x: at, y: height - 9, width: size, height: 5) : LayoutRect(x: width - 9, y: at, width: 5, height: size), [0, 0, 0, 0.22], radius: 2.5)
        }
    }

    // MARK: - Moving about

    private func clamped(_ o: LayoutPoint) -> LayoutPoint {
        let l = editor.layout
        return LayoutPoint(x: isVertical ? max(min(0, l.height - room.x), min(o.x, max(0, l.height - room.x))) : 0, y: isVertical ? 0 : max(0, min(o.y, l.height - room.y)))
    }
    func scroll(by d: LayoutPoint) { offset = clamped(LayoutPoint(x: offset.x - (isVertical && d.x == 0 ? d.y : d.x), y: offset.y - d.y)) }
    func reveal() {
        let to = editor.scrolled(from: offset, width: room.x, height: room.y, margin: 6)
        offset = isVertical ? LayoutPoint(x: to.x, y: 0) : LayoutPoint(x: 0, y: to.y)
    }
    func inText(_ p: LayoutPoint) -> LayoutPoint { p - origin }
    /// The caret on the screen, for the windows of input methods.
    var caretOnScreen: LayoutRect { let c = editor.caret.frame, o = origin; return LayoutRect(x: c.x + o.x, y: c.y + o.y, width: c.width, height: c.height) }

    /// Does something to the text and shows where that was.
    func edit(_ body: (inout TextEditor) -> Void) {
        lastEdit = measure { body(&editor) }.ms
        showsCaret = true
        reveal()
    }
    func restyle(_ change: (inout Look) -> Void) {
        edit { e in withoutActuallyEscaping(change) { change in e.restyle { Looks.shared.change(&$0, change) } } }
    }
    func adjust(_ up: Bool) { restyle { $0.size = min(400, max(4, up ? $0.size * 1.125 : $0.size / 1.125)) } }

    func toggleVertical() {
        isVertical.toggle()
        var options = LayoutOptions()
        options.isVertical = isVertical
        let text = editor.text, selection = editor.selection
        editor = TextEditor(text, layout: TextLayout(text, width: Float(isVertical ? room.y : room.x), options: options, shapers: Self.shapers))
        editor.selection = selection
        offset = isVertical ? LayoutPoint(x: editor.layout.height, y: 0) : .zero
        offset = clamped(offset)
        reveal()
    }

    /// One long page with everything on it, as shapes.
    func pdf() -> [UInt8] {
        let l = editor.layout, edge: Double = 56
        var out = PDFWriter(width: Float((isVertical ? l.height : room.x) + 2 * edge), height: Float((isVertical ? room.y : l.height) + 2 * edge)), painter = TextPainter()
        painter.draw(l, at: LayoutPoint(x: edge, y: edge), color: { Looks.shared.color($0) }, into: &out)
        return out.document()
    }
}
