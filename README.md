# swift-font-demo

A text editor for the Mac whose every letter comes from [SwiftFont](https://github.com/414141x0/swift-font): it finds the fonts, shapes the text, breaks lines, moves the caret and draws with Metal. AppKit gives it a window, menus and keys, and no text at all.

![The editor, with several fonts and scripts](Pictures/write.png)

```sh
git clone https://github.com/414141x0/swift-font-demo.git
cd swift-font-demo
swift run -c release Demo
```

Needs Swift 6.4 and macOS 27.

## The editor

Type, with any input method; select with the mouse or the keys; undo; cut, copy and paste. Fonts, sizes, bold, italic, colours, alignment, lists and vertical lines are in the Format menu. Open text files of any size, or drop them on the window. File > Export PDF writes the text as shapes.

## The limits

The bar at the bottom says what each frame took, and ⌘+ and ⌘− make it harder or easier.

| | |
|---|---|
| **⌘2 Flood** | The window full of small letters, all of them moving |
| **⌘3 Wave** | Each letter is a font of its own, and a new one in every frame: 141 fonts made, shaped, laid out and drawn |
| **⌘4 Zoom** | From 440,000 letters at once to the edge of a single one, always from outlines |
| **File > Make a Long Text** | 1, 10 or 50 MB in nine languages |

![Wave](Pictures/wave.png)

## What it takes

`swift run -c release Demo --measure` does the same without a window, 2880 by 1800 pixels. On an Apple M4 Pro, in milliseconds:

| | 1 MB | 10 MB | 50 MB |
|---|--:|--:|--:|
| Opening a text, on all cores | 85 | 210 | 1,100 |
| Typing a letter at its start | 0.04 | 0.33 | 1.9 |
| Typing a letter at its end | 0.02 | 0.02 | 0.03 |
| A frame while scrolling | 0.52 | 0.46 | 0.49 |
| Another width, on all cores | 0.8 | 2.6 | 13 |
| Memory at most, MB | 80 | 164 | 584 |

| | Letters | A frame | On the GPU |
|---|--:|--:|--:|
| Flood | 23,000 | 1.3 | 0.2 |
| Wave | 116 | 6.7 | 0.5 |
| Zoom, all of the book | 439,000 | 14 | 21 |
| Zoom, most of the way | fewer | 0.05 | 0.5 |

Most values are medians. For the whole book they are those that 99% of the frames stay below.

These are the limits it ran into:

- A text takes about ten times its size in memory, since places of all letters are kept, also of those that nobody looks at. Undo and the screen come on top.
- Another width means new lines everywhere. With 50 MB that takes most of a frame.
- A frame with 440,000 outlines takes longer than a screen with 60 of them a second allows.

`--measure 50 wave` measures only a text of 50 MB and Wave, `--check` works the real window by itself and says whether keys, input methods and mouse did what they should, and `--shot zoom picture.png 4` takes a picture of a scene after four seconds.

## Where things are

- `StageView.swift` turns events into edits, and frames into Metal commands. It is the file to read before building an editor.
- `WriteStage.swift` is the editor, `ShowStages.swift` has the other scenes, and `Painter.swift` draws text and rectangles.
- `Looks.swift` finds the fonts.

## Licence

MIT, see [LICENSE](LICENSE).
