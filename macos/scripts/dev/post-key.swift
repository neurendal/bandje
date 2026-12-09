// Posts one global key press (down and up) as the keyboard would, for the live handoff tests
// (selftest.py `handoff`). Needs Accessibility for the process that runs it; without it, exits 2
// and the test is skipped (never faked).
//
//   post-key <keyCode> <carbonModifiers>
import ApplicationServices
import Carbon.HIToolbox
import CoreGraphics

guard CommandLine.arguments.count == 3, let key = CGKeyCode(CommandLine.arguments[1]),
      let carbon = Int(CommandLine.arguments[2]) else {
    print("usage: post-key <keyCode> <carbonModifiers>")
    exit(64)
}
guard CGPreflightPostEventAccess() else {
    print("no permission to post key events (Accessibility)")
    exit(2)
}
var flags: CGEventFlags = []
if carbon & cmdKey != 0 { flags.insert(.maskCommand) }
if carbon & optionKey != 0 { flags.insert(.maskAlternate) }
if carbon & controlKey != 0 { flags.insert(.maskControl) }
if carbon & shiftKey != 0 { flags.insert(.maskShift) }
for down in [true, false] {
    guard let event = CGEvent(keyboardEventSource: CGEventSource(stateID: .hidSystemState), virtualKey: key, keyDown: down) else { exit(1) }
    event.flags = flags
    event.post(tap: .cghidEventTap)
    usleep(30_000)
}
