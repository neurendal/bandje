// Stand-in for the other Band·je build in the live handoff tests (selftest.py `handoff`): a menu bar
// app (LSUIElement) with its own test bundle id that does nothing but, optionally, register global
// shortcuts with Carbon as Band·je does, and note the presses it gets. Built by selftest.py into
// build/handoff/<name>.app; never shipped.
//
//   Stub --state <file.json> [--register record:15:4352,dictate:2:4352]
import AppKit
import Carbon.HIToolbox

let args = CommandLine.arguments
func argValue(_ flag: String) -> String? {
    guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
    return args[i + 1]
}

let statePath = argValue("--state")
var registered: [String: Int] = [:]
var presses: [String] = []
var names: [UInt32: String] = [:]
var refs: [EventHotKeyRef] = []

func writeState() {
    guard let statePath else { return }
    let state: [String: Any] = ["pid": Int(getpid()), "bundleID": Bundle.main.bundleIdentifier ?? "",
                                "registered": registered, "presses": presses]
    if let data = try? JSONSerialization.data(withJSONObject: state, options: [.sortedKeys]) {
        try? data.write(to: URL(fileURLWithPath: statePath), options: .atomic)
    }
}

final class Delegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
            presses.append(names[hk.id] ?? "\(hk.id)")
            writeState()
            return noErr
        }, 1, &spec, nil, nil)
        for (i, item) in (argValue("--register") ?? "").split(separator: ",").enumerated() {
            let parts = item.split(separator: ":")
            guard parts.count == 3, let key = UInt32(parts[1]), let mods = UInt32(parts[2]) else { continue }
            let id = UInt32(i + 1)
            names[id] = String(parts[0])
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(key, mods, EventHotKeyID(signature: OSType(0x5354_5542), id: id), // 'STUB'
                                             GetApplicationEventTarget(), 0, &ref)
            registered[String(parts[0])] = Int(status)
            if let ref { refs.append(ref) }
        }
        writeState()
    }
}

signal(SIGTERM, SIG_IGN)
let sigterm = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
sigterm.setEventHandler { NSApp.terminate(nil) }
sigterm.resume()

let app = NSApplication.shared
let delegate = Delegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
