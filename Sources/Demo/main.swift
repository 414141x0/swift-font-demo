// An editor and three stress tests, drawn by SwiftFont.
//
//   Demo [file]                              the app
//   Demo --measure [1 10 flood wave zoom]    what everything takes, without a window: texts of so many megabytes, and scenes
//   Demo --check                             works the window by itself and tells whether all went well
//   Demo --shot <scene> <file.png> [seconds] a picture of write, vertical, flood, wave or zoom

import AppKit

let arguments = Array(CommandLine.arguments.dropFirst())
switch arguments.first {
case "--measure":
    try Measure.run(arguments.count > 1 ? Array(arguments.dropFirst()) : ["1", "10", "flood", "wave", "zoom"])
case "--shot" where arguments.count >= 3:
    try Measure.shot(arguments[1], arguments[2], time: arguments.count > 3 ? Double(arguments[3]) ?? 0 : 0)
default:
    let app = NSApplication.shared
    let delegate = AppDelegate(open: arguments.first.flatMap { $0.hasPrefix("-") ? nil : URL(fileURLWithPath: $0) }, isCheck: arguments.first == "--check")
    app.setActivationPolicy(.regular)
    app.delegate = delegate
    app.run()
}
