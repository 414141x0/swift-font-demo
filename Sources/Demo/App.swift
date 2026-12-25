// The window and the menus.

import AppKit
import SwiftFont
import UniformTypeIdentifiers

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuItemValidation {
    private var window: NSWindow?, view: StageView?
    private var writing: (any Stage)?
    private let first: URL?, isCheck: Bool
    init(open: URL?, isCheck: Bool = false) { first = open; self.isCheck = isCheck }

    func applicationDidFinishLaunching(_ n: Notification) {
        makeMenus()
        do {
            let v = try StageView(WriteStage(Samples.welcome()))
            let w = NSWindow(contentRect: v.frame, styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
            w.title = "SwiftFont"
            w.contentView = v
            w.contentMinSize = NSSize(width: 320, height: 240)
            w.center()
            w.makeKeyAndOrderFront(nil)
            w.makeFirstResponder(v)
            window = w; view = v
            if let first { v.open(first) }
            if isCheck { Task { await Check.run(v, w) } }
        } catch {
            let a = NSAlert()
            a.messageText = "This Mac's graphics can't be used"
            a.informativeText = "\(error)"
            a.runModal()
            NSApp.terminate(nil)
        }
        NSApp.activate()
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func application(_ sender: NSApplication, openFile name: String) -> Bool { view?.open(URL(fileURLWithPath: name)) ?? false }

    // MARK: - Commands

    @objc func newText() { view?.stage = WriteStage(StyledText("", Looks.shared.style(Look()))); window?.title = "Untitled" }
    @objc func openText() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.text, .data]
        if p.runModal() == .OK, let u = p.url { view?.open(u) }
    }
    @objc func saveText() {
        guard let e = view?.write else { return }
        save("Untitled.txt", .plainText, Data(e.editor.text.utf8))
    }
    @objc func exportPDF() { if let e = view?.write { save("Untitled.pdf", .pdf, Data(e.pdf())) } }
    private func save(_ name: String, _ type: UTType, _ data: Data) {
        let p = NSSavePanel()
        p.nameFieldStringValue = name; p.allowedContentTypes = [type]
        guard p.runModal() == .OK, let u = p.url else { return }
        do { try data.write(to: u) } catch { NSAlert(error: error).runModal() }
    }
    @objc func makeLong(_ item: NSMenuItem) { view?.stage = WriteStage(string: Samples.long(item.tag << 20)); window?.title = item.title }

    @objc func show(_ item: NSMenuItem) {
        guard let v = view else { return }
        if v.write != nil { writing = v.stage }
        v.stage = switch item.tag { case 2: FloodStage(); case 3: WaveStage(); case 4: ZoomStage(); default: writing ?? WriteStage(Samples.welcome()) }
    }
    @objc func larger() { view?.stage.adjust(true); view?.invalidate() }
    @objc func smaller() { view?.stage.adjust(false); view?.invalidate() }

    @objc func undo() { view?.edit { $0.undo() } }
    @objc func redo() { view?.edit { $0.redo() } }
    @objc func cut() { copyText(); view?.edit { if !$0.selection.isEmpty { $0.delete() } } }
    @objc func copyText() {
        guard let e = view?.write, !e.editor.selection.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(e.editor.text.string(e.editor.selection.range), forType: .string)
    }
    @objc func paste() { if let s = NSPasteboard.general.string(forType: .string) { view?.edit { $0.insert(s) } } }
    @objc func selectEverything() { view?.edit { $0.selectAll() } }

    private func restyle(_ change: @escaping (inout Look) -> Void) { view?.write?.restyle(change); view?.invalidate() }
    @objc func bold() { restyle { $0.isBold.toggle() } }
    @objc func italic() { restyle { $0.isItalic.toggle() } }
    @objc func family(_ i: NSMenuItem) { let f = i.title; restyle { $0.family = f } }
    @objc func color(_ i: NSMenuItem) { let c = i.tag; restyle { $0.color = c } }
    @objc func align(_ i: NSMenuItem) {
        let all: [TextAlignment] = [.start, .center, .end, .justified], a = all[i.tag]
        view?.edit { $0.restyleParagraphs { $0.alignment = a; $0.wrapping = a == .justified ? .optimal : .greedy } }
    }
    @objc func list(_ i: NSMenuItem) { let numbered = i.tag == 1; view?.edit { $0.restyleParagraphs { $0.list = $0.list == nil ? ListMarker(numbered ? .decimal : .disc) : nil } } }
    @objc func vertical() { view?.write?.toggleVertical(); view?.invalidate() }

    func validateMenuItem(_ i: NSMenuItem) -> Bool {
        let isWriting = view?.write != nil
        switch i.action {
        case #selector(undo): return view?.write?.editor.canUndo ?? false
        case #selector(redo): return view?.write?.editor.canRedo ?? false
        case #selector(cut), #selector(copyText): return view?.write.map { !$0.editor.selection.isEmpty } ?? false
        case #selector(vertical): i.state = view?.write?.isVertical == true ? .on : .off; return isWriting
        case #selector(paste), #selector(bold), #selector(italic), #selector(family), #selector(color), #selector(align), #selector(list), #selector(saveText), #selector(exportPDF), #selector(selectEverything): return isWriting
        default: return true
        }
    }

    private func makeMenus() {
        let bar = NSMenu()
        func menu(_ title: String, _ items: [NSMenuItem]) {
            let m = NSMenu(title: title), top = NSMenuItem()
            for i in items { m.addItem(i) }
            top.submenu = m
            bar.addItem(top)
        }
        func item(_ t: String, _ a: Selector?, _ key: String = "", _ mods: NSEvent.ModifierFlags = .command, tag: Int = 0) -> NSMenuItem {
            let i = NSMenuItem(title: t, action: a, keyEquivalent: key)
            i.keyEquivalentModifierMask = mods; i.tag = tag
            return i
        }
        func group(_ title: String, _ items: [NSMenuItem]) -> NSMenuItem {
            let i = NSMenuItem(title: title, action: nil, keyEquivalent: ""), m = NSMenu(title: title)
            for x in items { m.addItem(x) }
            i.submenu = m
            return i
        }
        let line = { NSMenuItem.separator() }
        menu("Demo", [item("Hide", #selector(NSApplication.hide(_:)), "h"), line(), item("Quit", #selector(NSApplication.terminate(_:)), "q")])
        menu("File", [item("New", #selector(newText), "n"), item("Open…", #selector(openText), "o"), item("Save as Text…", #selector(saveText), "s"), item("Export PDF…", #selector(exportPDF), "e"), line(),
                      group("Make a Long Text", [1, 10, 50].map { item("\($0) MB", #selector(makeLong), tag: $0) }), line(), item("Close", #selector(NSWindow.performClose(_:)), "w")])
        menu("Edit", [item("Undo", #selector(undo), "z"), item("Redo", #selector(redo), "z", [.command, .shift]), line(), item("Cut", #selector(cut), "x"), item("Copy", #selector(copyText), "c"),
                      item("Paste", #selector(paste), "v"), item("Select All", #selector(selectEverything), "a")])
        menu("Format", [item("Bold", #selector(bold), "b"), item("Italic", #selector(italic), "i"), item("Larger", #selector(larger), "+"), item("Smaller", #selector(smaller), "-"), line(),
                        group("Font", Looks.families.map { item($0, #selector(family)) }), group("Colour", Looks.colors.enumerated().map { item($1.name, #selector(color), tag: $0) }),
                        group("Paragraph", ["Start", "Centre", "End", "Justified"].enumerated().map { item($1, #selector(align), tag: $0) }), item("Bullets", #selector(list)), item("Numbers", #selector(list), tag: 1), line(),
                        item("Vertical Lines", #selector(vertical), "l", [.command, .shift])])
        menu("Show", [item("Write", #selector(show), "1", tag: 1), item("Flood", #selector(show), "2", tag: 2), item("Wave", #selector(show), "3", tag: 3), item("Zoom", #selector(show), "4", tag: 4), line(),
                      item("Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command, .control])])
        NSApp.mainMenu = bar
    }
}


