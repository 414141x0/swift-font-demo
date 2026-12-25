// What a window can show.

import SwiftFont

protocol Stage: AnyObject {
    /// Whether it changes by itself, so that every frame has to be drawn.
    var isAnimated: Bool { get }
    /// What the bar at the bottom says about it.
    var notes: String { get }
    /// Draws everything in an area of points. `time` is in seconds.
    func draw(in p: Painter, width: Double, height: Double, time: Double) throws
    func scroll(by d: LayoutPoint)
    /// Enlarges around a point.
    func magnify(by k: Double, at p: LayoutPoint)
    /// More or less of whatever it is about.
    func adjust(_ up: Bool)
}

extension Stage {
    func scroll(by d: LayoutPoint) {}
    func magnify(by k: Double, at p: LayoutPoint) {}
    func adjust(_ up: Bool) {}
}

extension LayoutPoint {
    static func + (a: Self, b: Self) -> Self { Self(x: a.x + b.x, y: a.y + b.y) }
    static func - (a: Self, b: Self) -> Self { Self(x: a.x - b.x, y: a.y - b.y) }
    static func * (a: Self, k: Double) -> Self { Self(x: a.x * k, y: a.y * k) }
}

/// Milliseconds that something took.
func measure<R>(_ body: () throws -> R) rethrows -> (result: R, ms: Double) {
    let start = ContinuousClock.now
    let r = try body()
    return (r, (ContinuousClock.now - start) / .milliseconds(1))
}

func short(_ v: Double) -> String {
    if v >= 100 { return String(Int(v.rounded())) }
    let k = v >= 10 ? 10.0 : 100.0
    return String((v * k).rounded() / k)
}
func grouped(_ n: Int) -> String {
    var s = String(n), out = ""
    while s.count > 3 { out = "\u{202F}" + s.suffix(3) + out; s.removeLast(3) }
    return s + out
}
