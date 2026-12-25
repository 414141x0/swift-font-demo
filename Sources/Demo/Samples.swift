// Texts to begin with.

import SwiftFont

enum Samples {
    static func welcome() -> StyledText {
        let looks = Looks.shared
        var text = StyledText("", looks.style(Look()))
        var spaced = ParagraphStyle()
        spaced.spacingAfter = 10; spaced.lineHeightMultiple = 1.15
        func add(_ s: String, _ change: (inout Look) -> Void = { _ in }) { var l = Look(); change(&l); text.append(s, looks.style(l)) }
        add("Every letter here is ours\n") { $0.size = 40; $0.isBold = true }
        add("This is an editor. Fonts are read, shaped, broken into lines and drawn by SwiftFont, with nothing of Apple's in between but the window and Metal. Type, select, drag a corner of the window, or open a file with a few million words.\n")
        add("Bold, ") { $0.isBold = true }; add("italic, ") { $0.isItalic = true }
        add("coloured ") { $0.color = 1 }; add("and "); add("large ") { $0.size = 30; $0.family = "Futura"; $0.color = 4 }; add("letters share a line, and "); add("let code = \"mono\"") { $0.family = "Menlo"; $0.size = 14; $0.color = 3 }; add(" does too.\n")
        add("In all directions\n") { $0.size = 26; $0.isBold = true }
        add("English with العربية and עברית in the middle: move the caret through it. Numbers like ١٢٣ and 456 keep their order.\n")
        add("يولد جميع الناس أحراراً متساوين في الكرامة والحقوق. وقد وهبوا عقلاً وضميراً وعليهم أن يعامل بعضهم بعضاً بروح الإخاء.\n") { $0.size = 21 }
        add("सभी मनुष्यों को गौरव और अधिकारों के मामले में जन्मजात स्वतन्त्रता और समानता प्राप्त है।\n") { $0.size = 19 }
        add("すべての人間は、生まれながらにして自由であり、かつ、尊厳と権利とについて平等である。人人生而自由，在尊严和权利上一律平等。모든 인간은 태어날 때부터 자유로우며 그 존엄과 권리에 있어 동등하다.\n")
        add("มนุษย์ทั้งหลายเกิดมามีอิสระและเสมอภาคกันในเกียรติศักดิ์และสิทธิ မိမိတို့၏ ဂုဏ်သိက္ခာ ሰብአዊ ፍጡር ᠬᠦᠮᠦᠨ\n") { $0.size = 19 }
        add("Emoji are fonts as well: 👩🏽‍🚀 🧑‍🧑‍🧒 🏳️‍🌈 🇮🇳 🫠. One press of the arrow key passes each of them.\n")
        add("Try this\n") { $0.size = 26; $0.isBold = true }
        add("⌘2 floods the window with letters, ⌘3 sends a wave through a variable font, ⌘4 zooms from a whole book into a single serif. The bar at the bottom says what each frame took.\n")
        text.restyleParagraphs(0..<text.count) { $0 = spaced }
        return text
    }

    /// About so many bytes of paragraphs in several scripts, no two of them alike.
    static func long(_ count: Int) -> String {
        let parts = ["The quick brown fox jumps over the lazy dog, and nobody asks why it should. ", "Whoever sets type wants to be read, not seen. ", "AVATAR To Ty We office affluent fjord. ",
                     "Numbers: 1,234,567.89 and 42% of $9. ", "الخط العربي فن وتصميم الكتابة. ", "Съешь же ещё этих мягких французских булок. ", "सभी मनुष्यों को गौरव और अधिकार। ", "人人生而自由，在尊严和权利上一律平等。", "Ζητώ την ευτυχία μου. "]
        var out = "", seed: UInt64 = 1, n = 0
        out.reserveCapacity(count + 1000)
        while out.utf8.count < count {
            n += 1
            out += "\(n). "
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            for k in 0..<Int(seed >> 33 % 9) + 1 {
                // Mostly Latin, as most long files are.
                let r = Int(seed >> (UInt64(k) * 5 % 40 + 20)) & 31
                out += parts[r < parts.count ? r : r % 4]
            }
            out += "\n"
        }
        return out
    }
}
