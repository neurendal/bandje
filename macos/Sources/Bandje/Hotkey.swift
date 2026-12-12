import Carbon.HIToolbox

/// Global hotkeys via Carbon `RegisterEventHotKey`. Works from any app and needs no Accessibility
/// permission; a registered key is consumed (the frontmost app does not see it). Handlers run on
/// the main thread.
@MainActor
enum Hotkey {
    enum ID: UInt32 {
        case record = 1, dictate, dictateReturn, dictateEnter, dictateEscape
        /// Markeer dit moment: registered only while recording (specs/markers.md).
        case mark
        /// Live transcribe (spec live-transcription 6.2). At the end: the raw values above stay.
        case live
    }

    private struct Handlers {
        var pressed: () -> Void
        var released: (() -> Void)?
    }

    private static var handlers: [UInt32: Handlers] = [:]
    private static var refs: [UInt32: EventHotKeyRef] = [:]
    private static var eventHandler: EventHandlerRef?

    /// Returns the OSStatus of the registration (noErr on success). An earlier registration of `id` is replaced.
    @discardableResult
    static func register(_ id: ID, key: Int, modifiers: Int = 0, pressed: @escaping () -> Void,
                         released: (() -> Void)? = nil) -> OSStatus {
        if eventHandler == nil {
            var specs = [EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
                         EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))]
            let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
                var hk = EventHotKeyID()
                GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                  nil, MemoryLayout<EventHotKeyID>.size, nil, &hk)
                let pressed = GetEventKind(event) == UInt32(kEventHotKeyPressed)
                MainActor.assumeIsolated {
                    guard let h = Hotkey.handlers[hk.id] else { return }
                    if pressed { h.pressed() } else { h.released?() }
                }
                return noErr
            }, specs.count, &specs, nil, &eventHandler)
            guard status == noErr else { return status }
        }
        handlers[id.rawValue] = Handlers(pressed: pressed, released: released)
        // Registered before (perhaps with another key, after a change in Settings): that key goes.
        if let old = refs.removeValue(forKey: id.rawValue) { UnregisterEventHotKey(old) }
        var ref: EventHotKeyRef?
        let hk = EventHotKeyID(signature: OSType(0x424E_444A), id: id.rawValue) // 'BNDJ'
        let status = RegisterEventHotKey(UInt32(key), UInt32(modifiers), hk, GetApplicationEventTarget(), 0, &ref)
        if status == noErr, let ref { refs[id.rawValue] = ref } else { handlers[id.rawValue] = nil }
        #if DEBUG
        selftestKeys[id.rawValue] = status == noErr ? [key, modifiers] : nil
        #endif
        return status
    }

    static func unregister(_ id: ID) {
        if let ref = refs.removeValue(forKey: id.rawValue) { UnregisterEventHotKey(ref) }
        handlers[id.rawValue] = nil
        #if DEBUG
        selftestKeys[id.rawValue] = nil
        #endif
    }

    #if DEBUG
    /// Selftest only (`HandoffSelftest`): key code and modifiers of each registered shortcut.
    private(set) static var selftestKeys: [UInt32: [Int]] = [:]

    /// Selftest only: runs the handler of `id` as a key press would, when `id` is registered. The
    /// key event itself comes from macOS; this checks what a press would do in this app.
    static func selftestPress(_ id: ID) -> Bool {
        guard refs[id.rawValue] != nil, let h = handlers[id.rawValue] else { return false }
        h.pressed()
        return true
    }

    /// Selftest only: runs the release handler of `id` (hold to talk), when `id` is registered.
    static func selftestRelease(_ id: ID) -> Bool {
        guard refs[id.rawValue] != nil, let h = handlers[id.rawValue] else { return false }
        h.released?()
        return true
    }
    #endif

    nonisolated static let controlOptionCommand = controlKey | optionKey | cmdKey
}

/// App Store build (1.1.1, design section 9): while the notarized Band·je (`otherBundleID`) runs,
/// it gets the global shortcuts (record, dictate, mark) and the menu bar; Band·je releases them and
/// takes them back when it quits. A recording or dictation that runs here when the other app starts
/// keeps its shortcuts (stop, mark, release to stop) until it ends; then they are released.
/// Started from the window while released, it does not take them back.
struct HotkeyHandoff: Equatable {
    static let otherBundleID = "je.bandje.mac"
    /// The first App Store version that hands over (`com.neurendal.bandje`).
    static let firstHandingOver = [1, 1, 1]

    /// For the notarized build: the running App Store build (`CFBundleShortVersionString`) hands the
    /// shortcuts over by itself. Compared numerically ("1.10" is above "1.9"); nil or garbage: no.
    static func handsOver(appStoreVersion: String?) -> Bool {
        guard let appStoreVersion else { return false }
        let parts = appStoreVersion.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard !parts.isEmpty, parts.allSatisfy({ $0 != nil }) else { return false }
        var numbers = parts.map { $0! }
        while numbers.count < firstHandingOver.count { numbers.append(0) }
        return !numbers.lexicographicallyPrecedes(firstHandingOver)
    }

    /// The other app runs.
    var otherRunning = false
    /// A recording or dictation runs in this app.
    var busy = false
    /// The shortcuts and the menu bar item are released now.
    private(set) var released = false

    /// Follows `otherRunning` and `busy`; returns the new `released` when it changes, else nil.
    mutating func update() -> Bool? {
        let release = otherRunning && (released || !busy)
        guard release != released else { return nil }
        released = release
        return release
    }
}
