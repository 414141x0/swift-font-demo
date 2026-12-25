// Everything the app does, without a window: numbers, and pictures of the scenes.

import Foundation
import GPU
import GPUMetal
import SwiftFont

enum Measure {
    static func value(_ all: [Double], _ part: Double) -> Double { let s = all.sorted(); return s[min(s.count - 1, Int(Double(s.count) * part))] }
    static func line(_ name: String, _ all: [Double]) { print("  \(name.padding(toLength: 34, withPad: " ", startingAt: 0)) median \(short(value(all, 0.5))) ms, 99% \(short(value(all, 0.99))), worst \(short(all.max() ?? 0))") }
    static var memory: Int {
        var u = rusage()
        unsafe getrusage(RUSAGE_SELF, &u)
        return u.ru_maxrss >> 20
    }

    /// Draws a scene as the window would. Returns times of the processor and the GPU, and the pixels of the last frame.
    static func frames(_ stage: any Stage, _ p: Painter, count: Int, width: Int = 2880, height: Int = 1800, from: Double = 0, each: Double = 1 / 120, before: (Int) -> Void = { _ in }) throws -> (cpu: [Double], gpu: [Double], target: GPUTexture) {
        let target = try p.gpu.makeTexture(width: width, height: height, format: .bgra8)
        var cpu: [Double] = [], gpu: [Double] = []
        for i in 0..<count {
            before(i)
            let made = try measure { () -> [GPUDraw] in
                p.begin(width: width, height: height, scale: 2)
                try stage.draw(in: p, width: Double(width) / 2, height: Double(height) / 2, time: from + Double(i) * each)
                return try p.finish()
            }
            cpu.append(made.ms)
            let ticket = try p.gpu.submit([GPUPass(target: target, clearColor: [0.975, 0.972, 0.965, 1], draws: made.result)])
            try p.gpu.wait(for: ticket)
            gpu.append(p.gpu.lastDuration * 1000)
        }
        return (cpu, gpu, target)
    }

    static func run(_ what: [String]) throws {
        let p = try Painter()
        for mb in what.compactMap({ Int($0) }) {
            print("Editor, \(mb) MB")
            let string = Samples.long(mb << 20)
            let (stage, open) = measure { WriteStage(string: string) }
            _ = try frames(stage, p, count: 2)
            print("  opened in \(short(open)) ms, \(grouped(stage.editor.layout.lines.count)) lines, \(memory) MB at most so far")
            for (name, at) in [("start", 0), ("middle", stage.editor.text.count / 2), ("end", stage.editor.text.count)] {
                stage.edit { $0.selection = TextSelection(TextPosition($0.layout.lines[$0.layout.line(at: TextPosition(at))].range.lowerBound)) }
                line("type a letter at the \(name)", (0..<120).map { i in measure { stage.edit { $0.insert(i % 9 == 8 ? " " : "e") } }.ms })
            }
            line("new paragraph in the end", (0..<40).map { _ in measure { stage.edit { $0.insert("\n") } }.ms })
            line("undo", (0..<20).map { _ in measure { stage.edit { $0.undo() } }.ms })
            line("select all, and a frame", try frames(stage, p, count: 10) { _ in stage.edit { $0.selectAll() } }.cpu)
            stage.scroll(by: LayoutPoint(x: 0, y: 1e9))
            let f = try frames(stage, p, count: 240) { _ in stage.scroll(by: LayoutPoint(x: 0, y: -170)) }
            line("a frame while scrolling", f.cpu); line("  on the GPU", f.gpu)
            line("another width", try (0..<6).map { i in try frames(stage, p, count: 1, width: i % 2 == 0 ? 1200 : 1400).cpu[0] })
        }
        for (name, n) in [("Flood", 240), ("Wave", 600), ("Zoom", 540)] where what.contains(name.lowercased()) {
            let stage = scene(name.lowercased())
            _ = try frames(stage, p, count: 1)
            var most = 0
            let f = try frames(stage, p, count: n, each: name == "Zoom" ? 1.0 / 60 : 1.0 / 120) { _ in most = max(most, p.glyphs) }
            print("\(name), up to \(grouped(most)) glyphs in a frame")
            line("a frame", f.cpu); line("  on the GPU", f.gpu)
            print("  first tenth \(short(value(Array(f.cpu.prefix(n / 10)), 0.5))) ms, last tenth \(short(value(Array(f.cpu.suffix(n / 10)), 0.5))) ms, \(memory) MB at most so far")
        }
    }

    static func scene(_ name: String) -> any Stage {
        switch name {
        case "flood": return FloodStage()
        case "wave": return WaveStage()
        case "zoom": return ZoomStage()
        default:
            let w = WriteStage(Samples.welcome())
            if name == "vertical" { w.toggleVertical() }
            return w
        }
    }

    /// `write`, `vertical`, `flood`, `wave` or `zoom` at a time, as a PNG.
    static func shot(_ name: String, _ path: String, time: Double) throws {
        let p = try Painter(), stage = scene(name)
        let w = 1960, h = 1440, f = try frames(stage, p, count: 2, width: w, height: h, from: time, each: 0)
        var pixels = try p.gpu.pixels(of: f.target)
        for i in stride(from: 0, to: pixels.count, by: 4) { pixels.swapAt(i, i + 2) }
        try Data(PNG.encode(Bitmap(width: w, height: h, pixels: pixels))).write(to: URL(fileURLWithPath: path))
    }
}
