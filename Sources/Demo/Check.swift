// Works the real window by itself for a few seconds: keys, an input method, the mouse, and all scenes at full speed.

import AppKit
import SwiftFont

enum Check {
    static func run(_ v: StageView, _ w: NSWindow) async {
        var problems = 0
        func expect(_ ok: Bool, _ what: String) { print(ok ? "  fine: \(what)" : "  WRONG: \(what)"); if !ok { problems += 1 } }
        func text() -> String { v.write?.editor.text.string ?? "" }
        func key(_ s: String, _ code: UInt16, _ m: NSEvent.ModifierFlags = []) {
            if let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: m, timestamp: 0, windowNumber: w.windowNumber, context: nil, characters: s, charactersIgnoringModifiers: s, isARepeat: false, keyCode: code) { w.sendEvent(e) }
        }
        func mouse(_ kind: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat, clicks: Int = 1) {
            let p = v.convert(NSPoint(x: x, y: y), to: nil)
            if let e = NSEvent.mouseEvent(with: kind, location: p, modifierFlags: [], timestamp: 0, windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: clicks, pressure: 1) { w.sendEvent(e) }
        }
        func wait(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }

        await wait(0.5)
        v.stage = WriteStage(StyledText("", Looks.shared.style(Look())))
        await wait(0.2)
        key("h", 4); key("i", 34)
        expect(text() == "hi", "typing")
        key("\u{7F}", 51)
        expect(text() == "h", "the delete key")
        key("\r", 36); v.insertText("e\u{301}t\u{E9} 👩🏽‍🚀 ", replacementRange: NSRange(location: NSNotFound, length: 0))
        expect(text() == "h\ne\u{301}t\u{E9} 👩🏽‍🚀 ", "a new line and more")
        v.setMarkedText("に", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        v.setMarkedText("にほん", selectedRange: NSRange(location: 3, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        expect(v.hasMarkedText() && v.markedRange() == NSRange(location: 13, length: 3), "an input method's text, \(v.markedRange())")
        let r = unsafe v.firstRect(forCharacterRange: v.markedRange(), actualRange: nil)
        expect(w.frame.contains(r), "the place for its window")
        v.insertText("日本", replacementRange: NSRange(location: NSNotFound, length: 0))
        expect(text().hasSuffix(" 日本") && !v.hasMarkedText(), "accepting it")
        key("\u{F702}", 123, [.function, .numericPad]); key("\u{F702}", 123, [.function, .numericPad, .shift])
        expect(v.write?.editor.selectedText.string == "日", "arrow keys and shift")
        v.edit { $0.undo() }
        expect(!text().contains("日"), "undo")
        v.stage = WriteStage(Samples.welcome())
        await wait(0.2)
        let c = v.write?.caretOnScreen ?? LayoutRect(x: 0, y: 0, width: 0, height: 0)
        mouse(.leftMouseDown, CGFloat(c.x) + 20, CGFloat(c.y + c.height / 2), clicks: 2); mouse(.leftMouseUp, CGFloat(c.x) + 20, CGFloat(c.y + c.height / 2), clicks: 2)
        expect(v.write?.editor.selectedText.string == "Every", "a double click")

        for (name, scene) in [("Write", nil), ("Flood", FloodStage() as any Stage), ("Wave", WaveStage()), ("Zoom", ZoomStage())] {
            if let scene { v.stage = scene }
            await wait(2.6)
            print("  \(name): \(v.status)")
        }
        print(problems == 0 ? "All fine" : "\(problems) problems")
        exit(problems == 0 ? 0 : 1)
    }
}
