// How letters look, and the fonts for it. The `tag` of a style is the number of its look.

import SwiftFont

struct Look: Hashable {
    var family = "New York", size: Float = 17
    var isBold = false, isItalic = false
    var color = 0
}

final class Looks {
    static let shared = Looks()
    static let families = ["New York", "SF Pro", "Avenir Next", "Georgia", "Hoefler Text", "Baskerville", "Futura", "Menlo", "American Typewriter", "Zapfino"]
    static let colors: [(name: String, color: RGBA)] = [
        ("Ink", [0.13, 0.13, 0.15, 1]), ("Red", [0.78, 0.18, 0.16, 1]), ("Orange", [0.83, 0.42, 0.05, 1]), ("Green", [0.12, 0.5, 0.27, 1]),
        ("Blue", [0.1, 0.38, 0.8, 1]), ("Purple", [0.47, 0.25, 0.73, 1]), ("Grey", [0.5, 0.5, 0.53, 1]),
    ]
    private var all: [Look] = [], numbers: [Look: Int] = [:], cascades: [Look: FontCascade] = [:]

    func number(_ l: Look) -> Int {
        if let n = numbers[l] { return n }
        all.append(l); numbers[l] = all.count - 1
        return all.count - 1
    }
    func look(_ tag: Int) -> Look { all[tag] }
    func color(_ tag: Int) -> RGBA { Self.colors[all[tag].color].color }

    func cascade(_ l: Look) -> FontCascade {
        var key = l
        key.color = 0
        if let c = cascades[key] { return c }
        let query = FontQuery(weight: l.isBold ? 700 : 400, isItalic: l.isItalic)
        // Some fonts have other letters for small sizes, which `Font` takes care of.
        var wanted = FontDescriptor(family: l.family)
        wanted.weight = query.weight
        if l.isItalic { wanted.traits.insert(.italic) }
        let main = Font(wanted, size: l.size)?.face
        let others = SystemFonts.shared.cascade(["Helvetica"], query)
        let c = FontCascade((main.map { [$0] } ?? []) + (others?.fonts ?? []), fallback: others?.fallback)
        cascades[key] = c
        return c
    }
    func style(_ l: Look) -> TextStyle { TextStyle(cascade(l), size: l.size, tag: number(l)) }
    func change(_ s: inout TextStyle, _ change: (inout Look) -> Void) {
        var l = look(s.tag)
        change(&l)
        s.fonts = cascade(l); s.size = l.size; s.tag = number(l)
    }
}
