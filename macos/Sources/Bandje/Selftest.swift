#if DEBUG
import AppKit
import BandjeKit
import Carbon.HIToolbox
import CoreAudio
import Foundation
import FoundationModels
import Synchronization

/// DEBUG-only command line test modes. Results go to ~/Music/Bandje/selftest/last.json,
/// because `open` does not forward stdout.
@MainActor
enum Selftest {
    static var directory: URL { OutputLocation.defaultDirectory.appendingPathComponent("selftest", isDirectory: true) }

    /// Returns true when a selftest mode was started (the app then skips its normal UI).
    static func runIfRequested() -> Bool {
        if CommandLine.arguments.contains("--selftest-recover") {
            recover()
            return true
        }
        if let dir = value("--selftest-model-dir") {
            Transcriber.modelsDirectory = URL(fileURLWithPath: dir, isDirectory: true)
        }
        if let file = value("--selftest-transcribe") {
            Task { await transcribe(URL(fileURLWithPath: file)) }
            return true
        }
        // `--selftest-snapshot naming <json>` / `--selftest-snapshot shortcuts`: open the window,
        // write a PNG of it to the selftest folder, quit. For checking the layout without a screen recording.
        if let which = value("--selftest-snapshot") {
            // `--appearance light|dark`: render in that appearance, whatever macOS uses.
            if let look = value("--appearance") {
                NSApp.appearance = NSAppearance(named: look == "dark" ? .darkAqua : .aqua)
            }
            // `-purchaseState …`: the freemium screens (Settings' Band·je Onbeperkt tab, the paywall).
            Store.start()
            switch which {
            case "paywall", "paywall-dictation":
                // The paywall on its own (no Band·je window), as from the menu bar or a dictation.
                Paywall.show(which == "paywall" ? .transcribe : .dictation)
                // Active, so the Buy button is drawn as the default button.
                NSApp.activate(ignoringOtherApps: true)
                Paywall.nsWindow?.makeKeyAndOrderFront(nil)
                RunLoop.main.add(Timer(timeInterval: 3, repeats: false) { _ in
                    MainActor.assumeIsolated { snapshot(which) }
                }, forMode: .common)
                return true
            case "about":
                AboutWindow.show()
            case "menu":
                // The status menu as text (indent = submenu or status line), for checking the order.
                let delegate = NSApp.delegate as? BandjeApp
                delegate?.setUpForSnapshot()
                write(["mode": "selftest-snapshot", "menu": delegate?.menuOutline() ?? [], "errors": [String]()], to: "last.json")
                NSApp.terminate(nil)
                return true
            case "menu-open":
                // The status menu open, as clicked (website screenshots): `--library <folder>` its
                // recordings, `--mic`/`--output` the device names shown. last.json gets the pid with
                // "open": false at once and "open": true once the menu is up; a script captures the
                // windows meanwhile (screencapture -l). The menu closes and the app quits after 6 s.
                if let library = value("--library") { OutputLocation.snapshotDirectory = URL(fileURLWithPath: library, isDirectory: true) }
                BandjeApp.snapshotDevices = (value("--mic") ?? "Microphone", value("--output") ?? "Speakers")
                // `--cue <json>`: that recording in the player, so the menu shows its rows (paused,
                // at `--seek`).
                if let json = value("--cue").map({ URL(fileURLWithPath: $0) }),
                   let item = Library.scan(json.deletingLastPathComponent().deletingLastPathComponent())
                       .first(where: { $0.folder.standardizedFileURL == json.deletingLastPathComponent().standardizedFileURL })?.playable {
                    Playback.player.cue(item, at: value("--seek").flatMap(Double.init))
                }
                let delegate = NSApp.delegate as? BandjeApp
                delegate?.setUpForSnapshot()
                if let json = value("--select") { delegate?.selectForSnapshot(URL(fileURLWithPath: json)) }
                try? delegate?.statusIconForSnapshot()?.write(to: directory.appendingPathComponent("snapshot-status.png"))
                write(["mode": "selftest-snapshot", "pid": Int(getpid()), "open": false, "errors": [String]()], to: "last.json")
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                    // Timers in the common modes: they fire while the menu tracks.
                    RunLoop.main.add(Timer(timeInterval: 1.5, repeats: false) { _ in
                        MainActor.assumeIsolated {
                            // The menu's own window drawn into a bitmap (no screen capture).
                            var errors: [String] = []
                            if let view = NSApp.windows.first(where: { "\(type(of: $0))".contains("Menu") && $0.isVisible })?.contentView?.superview,
                               let png = menuPNG(view, dark: value("--appearance") == "dark") {
                                try? png.write(to: directory.appendingPathComponent("snapshot-menu.png"))
                            } else {
                                errors.append("no menu window")
                            }
                            write(["mode": "selftest-snapshot", "pid": Int(getpid()), "open": true, "errors": errors], to: "last.json")
                        }
                    }, forMode: .common)
                    RunLoop.main.add(Timer(timeInterval: 6, repeats: false) { _ in
                        MainActor.assumeIsolated {
                            delegate?.closeMenuForSnapshot()
                            DispatchQueue.main.async { NSApp.terminate(nil) }
                        }
                    }, forMode: .common)
                    delegate?.openMenuForSnapshot()
                }
                return true
            case "window", "naming", "rename", "share", "welcome", "recorder", "keys", "live":
                // `--select <json>`: that recording; `--library <folder>`: the folder the library shows
                // (default the selftest folder); `--window-size 1280x800`; `--seek <s>`: the player at
                // that position, so its sentence lights up (website screenshots); `--cue <json>`:
                // that recording in the player instead (the mini player).
                let library = value("--library").map { URL(fileURLWithPath: $0, isDirectory: true) } ?? directory
                Library.shared.root = { library }
                Library.shared.staging = { nil }
                Library.shared.isRootKnown = { true }
                // `--icloud-unreachable -iCloudSync YES -iCloudRecordingsSeen 3`: the notice for
                // recordings missing from iCloud (a local build has no iCloud container).
                if CommandLine.arguments.contains("--icloud-unreachable") { ICloudStatus.shared.confirmForSnapshot() }
                Task {
                    await Library.shared.refresh()
                    // The library's own URL for `--select` (an argument can arrive in another Unicode
                    // normalization than the file system's: "Сарой", "Sarą" were not found).
                    func same(_ a: String, _ b: String) -> Bool {
                        a.precomposedStringWithCanonicalMapping == b.precomposedStringWithCanonicalMapping
                    }
                    let pick = value("--select").map { arg in
                        Library.shared.recordings.compactMap(\.transcript).first { same($0.path, URL(fileURLWithPath: arg).standardizedFileURL.path) }
                            ?? URL(fileURLWithPath: arg)
                    } ?? Library.shared.recordings.first { $0.transcript != nil }?.transcript
                    Activity.shared.showsWelcome = which == "welcome"
                    // `--welcome-step 2`: the welcome's Access step.
                    Activity.shared.welcomeStep = value("--welcome-step").flatMap(Int.init) ?? 1
                    if which == "recorder" {
                        // The record screen as during a recording (nothing is recorded): 1:23 in, a steady level.
                        // `--recorded-at <ISO 8601>`: the moment in the default name (App Store screenshots).
                        let started = value("--recorded-at").flatMap { ISO8601DateFormatter().date(from: $0) } ?? Date()
                        Activity.shared.recordingTitle = value("--title") ?? OutputLocation.defaultTitle(for: started)
                        Activity.shared.recordingStarted = Date().addingTimeInterval(-83)
                        Activity.shared.level = { 0.5 }
                        Activity.shared.isRecording = true
                    }
                    if which == "live" {
                        // The live screen on its own (App Store screenshots): `--live-text` as the
                        // committed text, `--live-tentative` as the grey words still being heard.
                        // Nothing listens; no recording is selected.
                        let text = LiveText()
                        text.state = .listening
                        text.apply(committed: value("--live-text") ?? "", tentative: value("--live-tentative") ?? "")
                        Activity.shared.liveText = text
                        Activity.shared.live = .alone
                    }
                    MainWindow.show(select: which == "live" ? nil : pick, nameSpeakers: which == "naming", tab: value("--tab"))
                    if let size = value("--window-size")?.split(separator: "x").compactMap({ Double($0) }), size.count == 2 {
                        MainWindow.nsWindow?.setContentSize(NSSize(width: size[0], height: size[1]))
                        MainWindow.nsWindow?.center()
                    }
                    if value("--cue") == nil, let seek = value("--seek").flatMap(Double.init),
                       let item = Library.shared.recordings.first(where: { $0.transcript == pick })?.playable {
                        Playback.player.cue(item, at: seek)  // paused there; nothing saved
                    }
                    // `--cue <json>`: another recording in the player, so the mini player shows
                    // (specs/player.md 5.1); `--seek` is its position then.
                    if let arg = value("--cue"),
                       let item = Library.shared.recordings.first(where: { $0.transcript.map { same($0.path, URL(fileURLWithPath: arg).standardizedFileURL.path) } ?? false })?.playable {
                        Playback.player.cue(item, at: value("--seek").flatMap(Double.init))
                    }
                    // Active, so the sidebar isn't drawn dimmed.
                    NSApp.activate(ignoringOtherApps: true)
                    NSRunningApplication.current.activate(options: [.activateAllWindows])
                    MainWindow.nsWindow?.orderFrontRegardless()
                    MainWindow.nsWindow?.makeKeyAndOrderFront(nil)
                    // The Name and Colour sheet, as from the menu.
                    if which == "rename" {
                        // After the recording view is on screen.
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { NotificationCenter.default.post(name: .bandjeRename, object: nil) }
                    }
                    // ⌘P: with summaries the "What do you want to share?" chooser (specs/share.md).
                    if which == "share" {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { NotificationCenter.default.post(name: .bandjePrint, object: nil) }
                    }
                    // `keys [--open-folder <name>]`: real key events into the window (↓, ↑, ⌘A), as
                    // a person types them right after opening the folder; reports what moved.
                    if which == "keys" {
                        Task { @MainActor in await keys(folder: value("--open-folder")) }
                        return
                    }
                    // A timer in the common modes: it also fires while a sheet (Name Speakers) is up.
                    RunLoop.main.add(Timer(timeInterval: 3, repeats: false) { _ in
                        MainActor.assumeIsolated { snapshot(which) }
                    }, forMode: .common)
                }
                return true
            default:
                // `--tab 0…5`: which settings tab.
                SettingsWindow.show(apply: { _, _, _, _ in nil }, chooseFolder: { _ in false }, restart: {},
                                    tab: value("--tab").flatMap(Int.init))
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { snapshot(which) }
            return true
        }
        // `--selftest-gate <audio> -purchaseState …`: the freemium gates as the app runs them.
        if let file = value("--selftest-gate") {
            Task { await gate(URL(fileURLWithPath: file)) }
            return true
        }
        if CommandLine.arguments.contains("--selftest-set-input") {
            setInput()
            return true
        }
        // `--selftest-help [anchor]`: open Bandje Help as the menu does (on `anchor`, like
        // Hoe maak ik een template?); check that Help Viewer or Tips runs.
        // `--selftest-capture <n>`: start and stop the dictation microphone n times, 1.5 s each with
        // 0.3 s between, like quick dictations; reports how much audio each one got.
        if let n = value("--selftest-capture").flatMap(Int.init) {
            Task { @MainActor in
                var runs: [[String: Any]] = []
                for _ in 0..<n {
                    let capture = DictationCapture()
                    var problem = ""
                    do { try await capture.start() } catch { problem = "\(error)" }
                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                    let (samples, rate) = capture.stop()
                    let seconds = rate > 0 ? Double(samples.count) / rate : 0
                    runs.append(["seconds": (seconds * 100).rounded() / 100, "restarts": capture.restarts, "error": problem])
                    try? await Task.sleep(nanoseconds: 300_000_000)
                }
                write(["mode": "selftest-capture", "runs": runs, "errors": [String]()], to: "last.json")
                NSApp.terminate(nil)
            }
            return true
        }
        if CommandLine.arguments.contains("--selftest-help") {
            NSHelpManager.shared.registerBooks(in: .main)
            if let anchor = value("--selftest-help"), !anchor.hasPrefix("-") {
                BandjeApp.openHelp(anchor: anchor)
            } else {
                NSApp.showHelp(nil)
            }
            // Help Viewer shows the book, or Tips on macOS 26; it can take a while to launch.
            Task { @MainActor in
                var viewer = false
                for _ in 0..<30 where !viewer {
                    try? await Task.sleep(nanoseconds: 500_000_000)
                    viewer = NSWorkspace.shared.runningApplications.contains {
                        ["com.apple.helpviewer", "com.apple.tips"].contains($0.bundleIdentifier ?? "")
                    }
                }
                write(["mode": "selftest-help", "helpViewer": viewer,
                       "book": Bundle.main.object(forInfoDictionaryKey: "CFBundleHelpBookName") as? String ?? "",
                       "errors": [String]()], to: "last.json")
                NSApp.terminate(nil)
            }
            return true
        }
        if let file = value("--selftest-summarize") {
            Task { await summarize(json: URL(fileURLWithPath: file)) }
            return true
        }
        // `--selftest-export <json> [--compact]`: the shared web page for that transcript, path in last.json.
        if let json = value("--selftest-export") {
            Task {
                do {
                    let page = try await WebExport.export(json: URL(fileURLWithPath: json), compact: CommandLine.arguments.contains("--compact"))
                    write(["mode": "selftest-export", "html": page.path, "errors": [String]()], to: "last.json")
                } catch {
                    write(["mode": "selftest-export", "errors": ["\(error)"]], to: "last.json")
                }
                NSApp.terminate(nil)
            }
            return true
        }
        if let file = value("--selftest-dictate") {
            Task { await dictate(URL(fileURLWithPath: file)) }
            return true
        }
        // `--selftest-live <seconds> [--selftest-fake-mic <file>]`: live text on its own (no file)
        // through the app's controller, as from the menu; `--selftest-live-flow <job audio>`: the
        // live text scenarios with recording, transcription and dictation (`liveFlow`).
        if let seconds = value("--selftest-live").flatMap(Double.init) {
            Task { await liveAlone(seconds: seconds) }
            return true
        }
        if let job = value("--selftest-live-flow") {
            Task { await liveFlow(job: URL(fileURLWithPath: job)) }
            return true
        }
        if let seconds = value("--selftest-record").flatMap(Double.init) {
            Task { await record(seconds: seconds, fakeMic: value("--selftest-fake-mic").map { URL(fileURLWithPath: $0) }) }
            return true
        }
        return false
    }

    /// The argument after `flag`, if present.
    static func value(_ flag: String) -> String? {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    /// `--selftest-recover`: the crash-recovery path of the app (`unfinishedRecordings` +
    /// `convertToM4A`) on the selftest folder.
    static func recover() {
        var converted: [[String: Any]] = []
        var errors: [String] = []
        for caf in OutputLocation.unfinishedRecordings(in: directory) {
            do {
                let m4a = try AudioExport.convertToM4A(caf)
                converted.append(["caf": caf.path, "m4a": m4a.path, "cafRemoved": !FileManager.default.fileExists(atPath: caf.path)])
            } catch {
                errors.append(error.localizedDescription)
            }
        }
        write(["mode": "selftest-recover", "converted": converted, "errors": errors], to: "last.json")
        NSApp.terminate(nil)
    }

    /// `--selftest-gate <audio>`: Transcribe in the window on a recording that was never transcribed,
    /// then (only when the free minutes are used up, so the microphone is never touched) a dictation.
    /// Reports whether each started and whether the paywall showed. A transcription that starts is
    /// cut off by quitting (nothing is written before it finishes).
    static func gate(_ audio: URL) async {
        Store.start()
        var result: [String: Any] = ["mode": "selftest-gate", "state": Store.override?.rawValue ?? "none", "storeActive": Store.isActive]
        guard let app = NSApp.delegate as? BandjeApp else {
            write(["mode": "selftest-gate", "errors": ["no app delegate"]], to: "last.json")
            NSApp.terminate(nil)
            return
        }
        result["mayTranscribe"] = Store.mayTranscribe(audio: audio)
        result["transcriptionsLeft"] = Purchases.shared.transcriptionsLeft
        result["freeTranscriptions"] = FreeAllowance.transcriptions
        let transcription = await app.transcribeForSelftest(audio)
        result["transcriptionStarted"] = transcription.started
        result["transcribePaywall"] = transcription.paywall
        Paywall.close(bought: false)
        result["mayDictate"] = Store.mayDictate
        if !Store.mayDictate {
            let dictation = app.dictateForSelftest()
            result["dictationStarted"] = dictation.started
            result["dictationPaywall"] = dictation.paywall
            Paywall.close(bought: false)
        }
        result["mayStartLive"] = Store.mayStartLive
        if !Store.mayStartLive {
            let live = app.liveForSelftest()
            result["liveStarted"] = live.started
            result["livePaywall"] = live.paywall
            Paywall.close(bought: false)
        }
        if Store.override == .free {
            // The free dictation note (in memory: an override never saves): due once when a
            // dictation passes 10 minutes used; the menu line while 5 or fewer are left.
            result["fewDictationMinutesBefore"] = Store.fewDictationMinutesLeft ?? -1
            result["dictationWarning"] = Store.noteDictated(20)
            result["dictationWarningAgain"] = Store.noteDictated(1)
            result["fewDictationMinutesAfter"] = Store.fewDictationMinutesLeft ?? -1
        }
        result["errors"] = [String]()
        write(result, to: "last.json")
        NSApp.terminate(nil)
    }

    /// `--selftest-set-input`: switch the macOS default input to another device and back.
    /// `--selftest-snapshot keys`: posts ↓, ↓, ↑ and ⌘A into the event queue (the path of a real key
    /// press: local key monitors, menu key equivalents, then the key window's first responder) and writes the
    /// selection after each, plus the first responder, to last.json.
    static func keys(folder: String?) async {
        try? await Task.sleep(for: .seconds(2))
        if let folder { MainWindow.selftestSelection.openFolder = folder }
        try? await Task.sleep(for: .seconds(1.5))
        guard let window = MainWindow.nsWindow else {
            write(["mode": "selftest-keys", "errors": ["no window"]], to: "last.json")
            exit(0)
        }
        func responder() -> String { window.firstResponder.map { String(describing: type(of: $0)) } ?? "nil" }
        func press(_ code: UInt16, _ chars: String, _ flags: NSEvent.ModifierFlags = []) {
            for type in [NSEvent.EventType.keyDown, .keyUp] {
                if let e = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                                            windowNumber: window.windowNumber, context: nil, characters: chars,
                                            charactersIgnoringModifiers: chars, isARepeat: false, keyCode: code) {
                    NSApp.postEvent(e, atStart: false)
                }
            }
        }
        func state() -> [String: Any] {
            ["selected": MainWindow.selftestSelection.folder?.lastPathComponent ?? "nil", "picked": MainWindow.selftestSelection.picked.count,
             "responder": responder()]
        }
        var steps: [[String: Any]] = [["step": "start"].merging(state()) { a, _ in a }]
        let down = String(UnicodeScalar(NSDownArrowFunctionKey)!), up = String(UnicodeScalar(NSUpArrowFunctionKey)!)
        for (name, code, chars, flags) in [("down", UInt16(125), down, NSEvent.ModifierFlags.numericPad.union(.function)),
                                           ("down", 125, down, NSEvent.ModifierFlags.numericPad.union(.function)),
                                           ("up", 126, up, NSEvent.ModifierFlags.numericPad.union(.function)),
                                           ("cmd-a", 0, "a", .command)] {
            press(code, chars, flags)
            try? await Task.sleep(for: .milliseconds(400))
            steps.append(["step": name].merging(state()) { a, _ in a })
        }
        write(["mode": "selftest-keys", "level": MainWindow.selftestSelection.openFolder ?? "top", "steps": steps, "errors": [String]()], to: "last.json")
        exit(0)
    }

    static func setInput() {
        var result: [String: Any] = ["mode": "selftest-set-input", "lidClosed": Recorder.lidClosed()]
        let before = Recorder.defaultDevice(kAudioHardwarePropertyDefaultInputDevice)
        result["before"] = Recorder.deviceName(before) ?? "?"
        result["beforeBuiltIn"] = Recorder.isBuiltIn(before)
        result["suggested"] = Recorder.suggestedMicrophone(excluding: before)?.name ?? NSNull()
        if let other = Recorder.inputDevices().first(where: { $0.id != before }) {
            result["setStatus"] = Int(Recorder.setDefaultInput(other.id))
            result["after"] = Recorder.deviceName(Recorder.defaultDevice(kAudioHardwarePropertyDefaultInputDevice)) ?? "?"
            result["target"] = other.name
            result["restoreStatus"] = Int(Recorder.setDefaultInput(before))
            result["restored"] = Recorder.defaultDevice(kAudioHardwarePropertyDefaultInputDevice) == before
        }
        // Menu Geluidsuitvoer: the same for the output.
        let out = Recorder.outputDevice()
        result["outputBefore"] = Recorder.deviceName(out) ?? "?"
        result["outputDevices"] = Recorder.outputDevices().map(\.name)
        if let other = Recorder.outputDevices().first(where: { $0.id != out }) {
            result["outputSetStatus"] = Int(Recorder.setDefaultOutput(other.id))
            result["outputAfter"] = Recorder.deviceName(Recorder.outputDevice()) ?? "?"
            result["outputTarget"] = other.name
            result["outputRestoreStatus"] = Int(Recorder.setDefaultOutput(out))
            result["outputRestored"] = Recorder.outputDevice() == out
        }
        write(result, to: "last.json")
        NSApp.terminate(nil)
    }

    static func snapshot(_ name: String) {
        // The Name Speakers, Name and Colour or share chooser sheet on its own; the Bandje window when it is open; else the visible window.
        let sheet = ["naming", "rename", "share"].contains(name) ? NSApp.windows.first(where: { $0.isSheet && $0.isVisible }) : nil
        guard let window = sheet ?? MainWindow.nsWindow.flatMap({ $0.isVisible ? $0 : nil })
                ?? NSApp.windows.first(where: { $0.isVisible && $0.contentView != nil }),
              let frameView = window.contentView?.superview,
              var rep = frameView.bitmapImageRepForCachingDisplay(in: frameView.bounds) else {
            write(["mode": "selftest-snapshot", "errors": ["no window"]], to: "last.json")
            NSApp.terminate(nil)
            return
        }
        // `--scale 2`: Retina pixels also on a non-Retina display (website screenshots).
        if let scale = value("--scale").flatMap(Double.init), scale > 0,
           let hi = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(frameView.bounds.width * scale),
                                     pixelsHigh: Int(frameView.bounds.height * scale), bitsPerSample: 8,
                                     samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) {
            hi.size = frameView.bounds.size
            rep = hi
        }
        frameView.cacheDisplay(in: frameView.bounds, to: rep)
        let url = directory.appendingPathComponent("snapshot-\(name).png")
        try? rep.representation(using: .png, properties: [:])?.write(to: url)
        var info: [String: Any] = ["mode": "selftest-snapshot", "file": url.path, "errors": [String]()]
        // The welcome's Free to Start section (with `-purchaseState`): free, dictationOwned, unlocked or none.
        if name == "welcome" {
            info["welcomeFree"] = Store.welcomeFree?.rawValue ?? "none"
            info["welcomeStep"] = Activity.shared.welcomeStep
        }
        write(info, to: "last.json")
        // An open sheet (Name Speakers, Name and Colour) blocks quitting: close it first, unsaved.
        for w in NSApp.windows { if let s = w.attachedSheet { w.endSheet(s) } }
        NSApp.terminate(nil)
    }

    /// `--selftest-summarize <json>` (M8): the example templates (fresh, in `--templates <dir>`, language
    /// `--template-language`, default nl), or only `--template <name>`, on a transcript; writes the
    /// summaries and the player next to it, like the menu does.
    static func summarize(json: URL) async {
        var result: [String: Any] = ["mode": "selftest-summarize", "available": BandjeApp.summariesAvailable]
        var errors: [String] = []
        var runs: [[String: Any]] = []
        if #available(macOS 26.0, *), OnDeviceSummarizer.isAvailable {
            let dir = URL(fileURLWithPath: value("--templates") ?? directory.appendingPathComponent("templates").path, isDirectory: true)
            try? FileManager.default.removeItem(at: dir)
            Summaries.seedIfMissing(dir, language: value("--template-language") ?? "nl")
            let only = value("--template")
            do {
                let t = try TranscriptWriter.read(json: json)
                result["language"] = Summaries.language(of: Summaries.lines(t).joined(separator: "\n")) ?? NSNull()
                result["estimatedTokens"] = Summaries.estimatedTokens(Summaries.lines(t).joined(separator: "\n"))
                result["contextSize"] = SystemLanguageModel.default.contextSize
                for template in Summaries.templates(in: dir) where only == nil || only == template.name {
                    let t0 = Date()
                    var run: [String: Any] = ["template": template.name]
                    do {
                        let body = try await OnDeviceSummarizer.summarize(t, template: template) { _ in }
                        run["seconds"] = Date().timeIntervalSince(t0)
                        run["text"] = body
                        let out = Summaries.outputURL(json: json, template: template.name)
                        try Data(Summaries.document(t, template: template.name, body: body).utf8).write(to: out, options: .atomic)
                        run["file"] = out.path
                        run["headings"] = template.text.split(separator: "\n").filter { $0.hasPrefix("## ") }.map { String($0.dropFirst(3)) }
                    } catch {
                        run["error"] = error.localizedDescription
                        errors.append("\(template.name): \(error.localizedDescription)")
                    }
                    runs.append(run)
                }
                result["html"] = try await WebExport.export(json: json, compact: false).path
            } catch {
                errors.append(error.localizedDescription)
            }
        }
        result["runs"] = runs
        result["errors"] = errors
        write(result, to: "last.json")
        NSApp.terminate(nil)
    }

    /// `--selftest-dictate <file>`: the dictation path on a fixture: mono at 48 kHz as the
    /// microphone would deliver it, then resample + Voz. Also checks that the dictation hotkeys
    /// (⌃⌥⌘D, and Return/Enter/Esc without modifiers) can be registered.
    static func dictate(_ audio: URL) async {
        var result: [String: Any] = ["mode": "selftest-dictate", "input": audio.path]
        var errors: [String] = []
        result["hotkeys"] = [
            "dictate": Int(Hotkey.register(.dictate, key: kVK_ANSI_D, modifiers: Hotkey.controlOptionCommand, pressed: {})),
            "return": Int(Hotkey.register(.dictateReturn, key: kVK_Return, pressed: {})),
            "enter": Int(Hotkey.register(.dictateEnter, key: kVK_ANSI_KeypadEnter, pressed: {})),
            "escape": Int(Hotkey.register(.dictateEscape, key: kVK_Escape, pressed: {})),
        ]
        for id in [Hotkey.ID.dictate, .dictateReturn, .dictateEnter, .dictateEscape] { Hotkey.unregister(id) }
        do {
            let rate = 48_000.0
            let samples = Transcriber.downmix(try Transcriber.readChannels(audio, rate: rate).channels)
            let t0 = Date()
            result["text"] = try await Transcriber.shared.dictate(samples, rate: rate)
            result["seconds"] = Date().timeIntervalSince(t0)
            result["loadSeconds"] = await Transcriber.shared.lastLoadSeconds
            let t1 = Date()
            _ = try await Transcriber.shared.dictate(samples, rate: rate)
            result["secondsWarm"] = Date().timeIntervalSince(t1)
        } catch {
            errors.append(error.localizedDescription)
        }
        result["errors"] = errors
        write(result, to: "last.json")
        NSApp.terminate(nil)
    }

    /// `--selftest-transcribe <file>`: the app's transcription pipeline on one file (writes `.md`/`.json`
    /// next to it). With `--selftest-model-dir <dir>` the models are looked up elsewhere (missing-model test).
    static func transcribe(_ audio: URL) async {
        var result: [String: Any] = ["mode": "selftest-transcribe", "input": audio.path, "pid": Int(getpid()),
                                     "modelsDirectory": Transcriber.modelsDirectory.path,
                                     "sandboxed": ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil]
        var errors: [String] = []
        let statusLog = StatusLog()
        write(["state": "transcribing", "pid": Int(getpid())], to: "state.json")
        // `--selftest-crosstalk-db <dB>`: the `crosstalkDb` default for this run only (1000 = filter off).
        // Without the flag the built-in defaults apply. Cleared again before terminate (which exits the
        // process, so a `defer` would not run).
        if let db = value("--selftest-crosstalk-db").flatMap(Double.init) {
            Prefs.store.set(db, forKey: "crosstalkDb")
        } else {
            Prefs.store.removeObject(forKey: "crosstalkDb")
        }
        result["crosstalkSettings"] = ["overlap": TranscriptWriter.CrosstalkSettings.current.overlap,
                                       "db": TranscriptWriter.CrosstalkSettings.current.db]
        // Fixtures are treated as own recordings (mode A/B); `--selftest-as-import`: as
        // `Transcribeer bestand…` decides (mode A/B only for the old Mac names).
        let ownRecording = !CommandLine.arguments.contains("--selftest-as-import")
            || TranscriptWriter.isRecordingName(audio.deletingPathExtension().lastPathComponent)
        result["ownRecording"] = ownRecording
        let t0 = Date()
        do {
            let (md, transcript) = try await Transcriber.shared.transcribe(audio, ownRecording: ownRecording) { statusLog.add($0) }
            result.merge(describe(md, transcript)) { $1 }
            result["speakerCount"] = await Transcriber.shared.lastSpeakerCount
            result["whoRaw"] = await Transcriber.shared.lastRawWho
        } catch {
            errors.append(error.localizedDescription)
        }
        result["seconds"] = Date().timeIntervalSince(t0)
        result["loadSeconds"] = await Transcriber.shared.lastLoadSeconds
        result["statusUpdates"] = statusLog.summary
        result["errors"] = errors
        Prefs.store.removeObject(forKey: "crosstalkDb")
        Prefs.store.synchronize()
        write(["state": "done"], to: "state.json")
        write(result, to: "last.json")
        NSApp.terminate(nil)
    }

    nonisolated static func describe(_ md: URL, _ t: Transcript) -> [String: Any] {
        ["md": md.path, "json": md.deletingPathExtension().appendingPathExtension("json").path,
         "transcriptMode": t.mode, "whoVersion": t.whoVersion ?? NSNull(), "crosstalkRemoved": t.crosstalkRemoved, "duration": t.duration,
         "segments": t.segments.map { seg in
             ["speaker": seg.speaker, "start": seg.start, "end": seg.end, "text": seg.text,
              "words": seg.words.map { ["text": $0.text, "start": $0.start, "end": $0.end] }] as [String: Any]
         }]
    }

    /// Collects the status callbacks (from any thread): whether "loading" was shown and the progress values.
    final class StatusLog: @unchecked Sendable {
        private let lock = NSLock()
        private var loading = false
        private var fractions: [Double] = []
        func add(_ s: Transcriber.Status) {
            lock.withLock {
                switch s {
                case .loading: loading = true
                case .transcribing(let f): fractions.append(f)
                }
            }
        }
        var summary: [String: Any] {
            lock.withLock { ["loading": loading, "count": fractions.count, "first": fractions.first ?? -1, "last": fractions.last ?? -1,
                             "monotonic": zip(fractions, fractions.dropFirst()).allSatisfy { $0 <= $1 + 1e-9 }] }
        }
    }

    /// `--selftest-rebuild 4:nomic,8:mic`: capture rebuilds at these seconds after the first
    /// sample (`nomic` = as if no input device is left, output device as clock).
    static func rebuildPlan() -> [(at: Double, noMic: Bool)] {
        (value("--selftest-rebuild") ?? "").split(separator: ",").compactMap { item in
            let parts = item.split(separator: ":")
            guard let at = parts.first.flatMap({ Double($0) }) else { return nil }
            return (at, parts.count > 1 && parts[1] == "nomic")
        }
    }

    static func record(seconds: Double, fakeMic: URL?) async {
        var result: [String: Any] = ["mode": "selftest-record", "requestedSeconds": seconds]
        var errors: [String] = []
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url: URL
        do {
            url = try OutputLocation.newRecording(title: OutputLocation.defaultTitle(for: Date()), date: Date(), in: directory)
        } catch {
            write(["mode": "selftest-record", "errors": ["\(error)"]], to: "last.json")
            NSApp.terminate(nil)
            return
        }
        result["path"] = url.path
        result["sandboxed"] = ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil
        result["pid"] = Int(getpid())
        result["fakeMic"] = fakeMic?.path ?? NSNull()
        // M3: resolved output directory (honours `defaults ... outputDir`) and the global hotkey.
        // `--selftest-output-dir <path>` sets the default from inside the app (= the sandbox
        // container's preferences domain) for this run only.
        let args = CommandLine.arguments
        let override = args.firstIndex(of: "--selftest-output-dir").flatMap { $0 + 1 < args.count ? args[$0 + 1] : nil }
        if let override { Prefs.store.set(override, forKey: "outputDir") }
        let outDir = OutputLocation.directory
        if override != nil { Prefs.store.removeObject(forKey: "outputDir") }
        result["outputDir"] = outDir.path
        result["outputDirWritable"] = (try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)) != nil
        result["hotkeyStatus"] = Int(Hotkey.register(.record, key: kVK_ANSI_R, modifiers: Hotkey.controlOptionCommand, pressed: {}))

        // M4: simulated low disk space (start refused, or recording stopped).
        if let mb = value("--selftest-min-free-start-mb").flatMap(Int64.init) { Recorder.minFreeBytesToStart = mb * 1_000_000 }
        if let mb = value("--selftest-min-free-mb").flatMap(Int64.init) { Recorder.minFreeBytesWhileRecording = mb * 1_000_000 }
        let killAfter = value("--selftest-kill-after").flatMap(Double.init)
        var rebuilds = rebuildPlan()
        // M6 "start recording while a transcription runs": `--selftest-transcribe-during <file>`
        // transcribes that file 1 s into the recording, the way the app does (detached, .utility).
        var pendingTranscription = value("--selftest-transcribe-during").map { URL(fileURLWithPath: $0) }
        var transcription: Task<[String: Any], Never>?

        let recorder = Recorder(url: url)
        recorder.fakeMicURL = fakeMic
        // `--live`: live text on the recording's tap, as the toggle in the record window does
        // (`Voz` as the app loads it); only the length of the committed text is kept.
        let liveCount = LiveCount()
        var liveFeed: LiveFeed?
        var liveCommittedAtRebuild: Int?
        if CommandLine.arguments.contains("--live") {
            let feed = LiveFeed(tap: recorder.liveTap, onUpdate: { committed, _ in liveCount.committed = committed.count },
                                onState: { state in
                                    if case .unavailable(let message) = state { liveCount.problem = message }
                                })
            liveFeed = feed
        }
        do {
            let requested = Date()
            guard await Permissions.microphoneAllowed() else { throw RecorderError(message: Permissions.microphoneDenied) }
            try recorder.start()
            liveFeed?.start()
            // Wait until audio actually flows; the file starts at the first sample.
            let deadline = Date().addingTimeInterval(10)
            while recorder.stats.firstSampleDate == nil, Date() < deadline {
                try? await Task.sleep(for: .milliseconds(10))
            }
            let started = recorder.stats.firstSampleDate ?? requested
            result["startedAt"] = started.timeIntervalSince1970
            result["startDelay"] = started.timeIntervalSince(requested)
            write(["state": "recording", "startedAt": started.timeIntervalSince1970, "path": url.path, "pid": Int(getpid())],
                  to: "state.json")
            result["sleepAssertionStatus"] = Int(recorder.sleepAssertionStatus)
            // Same checks as the app's 1 s timer, plus the scripted rebuilds and kill.
            let end = started.addingTimeInterval(seconds)
            var nextHealthCheck = Date()
            while Date() < end {
                let t = Date().timeIntervalSince(started)
                if let killAfter, t >= killAfter {
                    kill(getpid(), SIGKILL)
                }
                if let file = pendingTranscription, t >= 1 {
                    pendingTranscription = nil
                    let startedAt = Date()
                    transcription = Task.detached(priority: .utility) {
                        var out: [String: Any] = ["startedAt": startedAt.timeIntervalSince1970]
                        do {
                            let (md, transcript) = try await Transcriber.shared.transcribe(file) { _ in }
                            out.merge(describe(md, transcript)) { $1 }
                        } catch {
                            out["error"] = error.localizedDescription
                        }
                        out["finishedAt"] = Date().timeIntervalSince1970
                        return out
                    }
                }
                if let next = rebuilds.first, t >= next.at {
                    rebuilds.removeFirst()
                    try recorder.rebuild(forceNoMic: next.noMic)
                    liveCommittedAtRebuild = liveCount.committed
                }
                if Date() >= nextHealthCheck {
                    nextHealthCheck = Date().addingTimeInterval(1)
                    if let problem = recorder.healthProblem() {
                        result["stoppedBecause"] = problem
                        break
                    }
                }
                try? await Task.sleep(for: .milliseconds(20))
            }
            if let liveFeed {
                await liveFeed.stopNow() // its last words (the final pass) are in the count
                liveFeed.stop()
                try? await Task.sleep(for: .milliseconds(300)) // the final update reaches the main actor
                result["liveCommitted"] = liveCount.committed
                result["liveDropped"] = recorder.liveTap.dropped
                result["liveCommittedAtRebuild"] = liveCommittedAtRebuild ?? NSNull()
                if let problem = liveCount.problem { errors.append("live: " + problem) }
            }
            recorder.stop()
            result["stoppedAt"] = Date().timeIntervalSince1970
        } catch {
            errors.append(error.localizedDescription)
            recorder.stop()
        }
        result["sampleRate"] = recorder.sampleRate
        result["callbacks"] = recorder.stats.callbacks.load(ordering: .relaxed)
        result["allCallbacks"] = recorder.stats.allCallbacks.load(ordering: .relaxed)
        result["emptyCallbacks"] = recorder.stats.emptyCallbacks.load(ordering: .relaxed)
        result["bufferLayout"] = recorder.bufferLayout
        result["peak"] = Double(recorder.stats.peak)
        result["micPeak"] = Double(recorder.stats.micPeak)
        result["micName"] = recorder.micName
        result["framesWritten"] = recorder.framesWritten
        result["droppedSamples"] = recorder.droppedSamples
        result["rebuilds"] = recorder.rebuildLog
        result["gapFrames"] = recorder.stats.gapFrames.load(ordering: .relaxed)
        if let transcription { result["transcription"] = await transcription.value }
        if recorder.stats.callbacks.load(ordering: .relaxed) == 0, errors.isEmpty { errors.append("no IO callbacks") }
        if errors.isEmpty {
            result["cafPath"] = url.path
            let t0 = Date()
            do {
                let m4a = try AudioExport.convertToM4A(url)
                OutputLocation.finishMeta(url.deletingLastPathComponent())
                result["path"] = m4a.path
                result["convertSeconds"] = Date().timeIntervalSince(t0)
                result["cafRemoved"] = !FileManager.default.fileExists(atPath: url.path)
            } catch {
                errors.append(error.localizedDescription)
            }
        }
        result["errors"] = errors
        write(["state": "done"], to: "state.json")
        write(result, to: "last.json")
        NSApp.terminate(nil)
    }

    /// The committed text's length as the live feed of `--selftest-record --live` reports it.
    final class LiveCount {
        var committed = 0
        var problem: String?
    }

    /// CPU seconds (user + system, all threads) this process used so far.
    nonisolated static func cpuSeconds() -> Double {
        var r = rusage()
        getrusage(RUSAGE_SELF, &r)
        return Double(r.ru_utime.tv_sec + r.ru_stime.tv_sec) + Double(r.ru_utime.tv_usec + r.ru_stime.tv_usec) / 1e6
    }

    /// For the live selftests: the app as it runs live text (`LiveAppSelftest`), recordings in a fresh
    /// `selftest/<folder>`, every capture with `--selftest-fake-mic` as its microphone.
    static func prepareLive(folder: String) -> (BandjeApp, URL)? {
        LiveAppSelftest.isOn = true
        let dir = directory.appendingPathComponent(folder, isDirectory: true)
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        OutputLocation.snapshotDirectory = dir
        Recorder.selftestFakeMicURL = value("--selftest-fake-mic").map { URL(fileURLWithPath: $0) }
        guard let app = NSApp.delegate as? BandjeApp else {
            write(["mode": "selftest-live", "errors": ["no app delegate"]], to: "last.json")
            NSApp.terminate(nil)
            return nil
        }
        app.prepareLiveSelftest()
        return (app, dir)
    }

    /// Polls `condition` every 100 ms for at most `timeout` seconds; `each` runs at every poll.
    static func wait(_ timeout: Double, each: () -> Void = {}, until condition: () -> Bool) async -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            each()
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return condition()
    }

    /// `--selftest-live <seconds>`: Live transcriptie from the menu, without a recording, for
    /// `seconds`; then ✕. state.json carries the pid and the CPU seconds every second (the memory
    /// test reads the memory with `ps` meanwhile); last.json the committed text's length (never the text).
    static func liveAlone(seconds: Double) async {
        guard let (app, dir) = prepareLive(folder: "live-alone") else { return }
        var result: [String: Any] = ["mode": "selftest-live", "requestedSeconds": seconds, "pid": Int(getpid()),
                                     "mayStartLive": Store.mayStartLive, "storeActive": Store.isActive,
                                     "systemAudio": "\(Permissions.systemAudio)"]
        app.startLiveAlone()
        let started = Date(), cpu0 = cpuSeconds()
        var maxDropped = 0, firstText: Double?, nextState = Date()
        var samples: [[String: Any]] = []
        while Date().timeIntervalSince(started) < seconds {
            let state = app.liveSelftestState
            let committed = state["liveCommitted"] as? Int ?? 0
            maxDropped = max(maxDropped, state["liveDropped"] as? Int ?? 0)
            if firstText == nil, committed > 0 { firstText = Date().timeIntervalSince(started) }
            if Date() >= nextState {
                nextState = nextState.addingTimeInterval(1)
                let t = Date().timeIntervalSince(started)
                let sample: [String: Any] = ["t": t, "cpuSeconds": cpuSeconds() - cpu0, "liveCommitted": committed,
                                             "liveState": state["liveState"] ?? "", "liveCapture": state["liveCapture"] ?? false]
                if Int(t) % 10 == 0 || t < 30 { samples.append(sample) }
                write(["state": "live", "pid": Int(getpid()), "startedAt": started.timeIntervalSince1970,
                       "live": state["live"] ?? "", "liveState": state["liveState"] ?? ""].merging(sample) { a, _ in a },
                      to: "state.json")
            }
            try? await Task.sleep(for: .milliseconds(250))
        }
        let wall = Date().timeIntervalSince(started), cpu = cpuSeconds() - cpu0
        let state = app.liveSelftestState
        result["live"] = state["live"]
        result["liveCapture"] = state["liveCapture"]
        app.stopLive()
        result["liveAfterStop"] = app.liveSelftestState["live"]
        result["seconds"] = wall
        result["cpuSeconds"] = cpu
        result["averageCPU"] = cpu / max(wall, 1)
        result["firstTextAfter"] = firstText ?? NSNull()
        result["liveCommitted"] = state["liveCommitted"]
        result["liveDropped"] = max(maxDropped, state["liveDropped"] as? Int ?? 0)
        result["samples"] = samples
        result["files"] = (try? FileManager.default.subpathsOfDirectory(atPath: dir.path)) ?? []
        result["alerts"] = LiveAppSelftest.alerts
        result["voz"] = VozUse.report()
        result["errors"] = LiveAppSelftest.alerts.isEmpty ? [String]() : ["alerts: " + LiveAppSelftest.alerts.joined(separator: "; ")]
        write(["state": "done"], to: "state.json")
        write(result, to: "last.json")
        NSApp.terminate(nil)
    }

    /// `--selftest-live-flow <job audio> --selftest-fake-mic <speech> --selftest-dictate-sample <wav>`:
    /// the paths around live text in one launch, through the app's controller (spec live-transcription 13):
    /// 1. a transcription runs when live text starts: live text waits, then starts after it;
    /// 2. screenshots of the live screen (light, dark; its aA button shows);
    /// 3. a dictation during live text: live text pauses and resumes;
    /// 4. ✕ with a job queued behind live text: the job starts only once the feed let go of Voz;
    /// 5. "Neem ook op": a recording from now on, live text runs on, the sidebar's buttons stay
    ///    hidden; screenshots of the live screen while recording (the cassette on top);
    /// 6. a job queued, then Stop: the recording and the live text end, the job and the recording's
    ///    transcription run after the feed let go of Voz (spec 6.2a);
    /// 7. screenshots of the sidebar with the live button setting off and on.
    /// Voz's users are logged (`VozUse`): live text and a job never hold it at once.
    static func liveFlow(job source: URL) async {
        guard let (app, dir) = prepareLive(folder: "live-flow") else { return }
        var r: [String: Any] = ["mode": "selftest-live-flow", "pid": Int(getpid()), "mayStartLive": Store.mayStartLive]
        var errors: [String] = []
        write(["state": "running", "pid": Int(getpid())], to: "state.json")
        MainWindow.show()
        MainWindow.nsWindow?.setContentSize(NSSize(width: 960, height: 620))
        MainWindow.nsWindow?.center()
        NSApp.activate(ignoringOtherApps: true)
        MainWindow.nsWindow?.makeKeyAndOrderFront(nil)
        func state() -> [String: Any] { app.liveSelftestState }
        func committed() -> Int { state()["liveCommitted"] as? Int ?? 0 }
        func flag(_ key: String) -> Bool { state()[key] as? Bool ?? false }
        func text(_ key: String) -> String { state()[key] as? String ?? "" }

        // 1. A transcription runs; live text starts and waits for it.
        let jobDir = dir.appendingPathComponent("job", isDirectory: true)
        try? FileManager.default.createDirectory(at: jobDir, withIntermediateDirectories: true)
        let job = jobDir.appendingPathComponent(source.lastPathComponent)
        try? FileManager.default.copyItem(at: source, to: job)
        /// A copy of the job audio in `selftest/live-flow/<name>/`.
        func extraJob(_ name: String) -> URL {
            let d = dir.appendingPathComponent(name, isDirectory: true)
            try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
            let url = d.appendingPathComponent(source.lastPathComponent)
            try? FileManager.default.copyItem(at: source, to: url)
            return url
        }
        func transcribed(_ audio: URL) -> Bool {
            FileManager.default.fileExists(atPath: audio.deletingPathExtension().appendingPathExtension("json").path)
        }
        app.enqueueTranscription(job)
        r["jobRunningAtLiveStart"] = flag("transcribing")
        let jobStart = Date()
        app.startLiveAlone()
        var sawWaiting = false, feedRanDuringJob = false
        _ = await wait(240, each: {
            if text("liveState") == "waiting" { sawWaiting = true }
            if flag("feedRunning") && flag("transcribing") { feedRanDuringJob = true }
        }, until: { !flag("transcribing") })
        let jobEnd = Date()
        r["jobSeconds"] = jobEnd.timeIntervalSince(jobStart)
        r["sawWaiting"] = sawWaiting
        r["feedRanDuringJob"] = feedRanDuringJob
        r["jobTranscript"] = FileManager.default.fileExists(atPath: job.deletingPathExtension().appendingPathExtension("json").path)
        r["listeningAfterJob"] = await wait(30, until: { text("liveState") == "listening" })
            ? Date().timeIntervalSince(jobEnd) : -1
        r["firstTextAfterJob"] = await wait(45, until: { committed() > 0 }) ? Date().timeIntervalSince(jobEnd) : -1

        // 2. The live screen, light and dark; the sidebar's buttons are hidden.
        _ = await wait(30, until: { committed() >= 60 })
        r["sidebarButtonsOnLiveScreen"] = flag("sidebarButtons")
        var shots: [String] = []
        for look in ["light", "dark"] {
            if let file = await capture("live-screen-\(look)", dark: look == "dark") { shots.append(file) }
        }
        NSApp.appearance = nil

        // 3. Dictation during live text: it pauses, dictation runs, live text resumes.
        if let sample = value("--selftest-dictate-sample") {
            let rate = 48_000.0
            if let audio = try? Transcriber.readChannels(URL(fileURLWithPath: sample), rate: rate).channels {
                LiveAppSelftest.dictationSamples = (Transcriber.downmix(audio), rate)
            }
        }
        app.startDictationForSelftest()
        let pausedForDictation = await wait(2, until: { !flag("feedRunning") })
        r["livePausedForDictation"] = pausedForDictation && flag("dictating")
        try? await Task.sleep(for: .seconds(1.5))
        app.finishDictationForSelftest()
        var feedRanDuringDictation = false
        let dictationDone = await wait(60, each: {
            if flag("feedRunning") && flag("dictating") { feedRanDuringDictation = true }
        }, until: { !flag("dictating") })
        r["dictationFinished"] = dictationDone
        r["feedRanDuringDictation"] = feedRanDuringDictation
        r["dictatedCharacters"] = LiveAppSelftest.dictatedCharacters
        r["liveResumedAfterDictation"] = await wait(5, until: { flag("feedRunning") })
        let afterDictation = committed()
        r["textAfterDictation"] = await wait(40, until: { committed() > afterDictation })

        // 4. ✕ with a job queued behind live text: it starts only after the feed's final pass.
        let job2 = extraJob("job2")
        app.enqueueTranscription(job2)
        r["queuedBehindLive"] = (state()["queued"] as? Int ?? 0) == 1 && !flag("transcribing")
        app.stopLive()
        r["liveAfterX"] = text("live")
        r["sidebarButtonsAfterX"] = flag("sidebarButtons")
        r["jobAfterX"] = await wait(240, until: { transcribed(job2) && !flag("transcribing") })
        // Live text again, for "Neem ook op".
        app.startLiveAlone()
        _ = await wait(30, until: { text("liveState") == "listening" })
        let again = committed()
        r["textAgainAfterX"] = await wait(45, until: { committed() > again })

        // 5. "Neem ook op": a recording from now on; the live text runs on with the recording's capture.
        app.recordFromLive()
        r["recordingStarted"] = await wait(40, until: { flag("recording") })
        let atSwitch = committed()
        r["committedAtSwitch"] = atSwitch
        r["textAfterRecordToo"] = await wait(40, until: { committed() > atSwitch })
        r["liveDuringRecording"] = text("live")
        r["sidebarButtonsWhileRecordingFromLive"] = flag("sidebarButtons")
        try? await Task.sleep(for: .seconds(4))
        for look in ["light", "dark"] {
            if let file = await capture("live-recording-\(look)", dark: look == "dark") { shots.append(file) }
        }
        NSApp.appearance = nil
        let recording = (state()["recordingPath"] as? String).map { URL(fileURLWithPath: $0).deletingLastPathComponent() }
        r["recordingDroppedSamples"] = state()["droppedSamples"]
        r["liveDroppedInRecording"] = state()["liveDropped"]

        // 6. A job queued behind live text, then Stop: everything ends; the job and the recording's
        //    transcription run once the feed let go of Voz.
        let job3 = extraJob("job3")
        app.enqueueTranscription(job3)
        r["liveCommitted"] = committed()
        app.toggleRecordingForSelftest()
        r["liveAfterStop"] = text("live")
        r["recordingAfterStop"] = flag("recording")
        r["sidebarButtonsAfterStop"] = flag("sidebarButtons")
        func transcripts() -> [String] {
            guard let recording else { return [] }
            return ((try? FileManager.default.contentsOfDirectory(atPath: recording.path)) ?? [])
                .filter { $0.hasSuffix(".json") && !$0.hasPrefix(".") }
        }
        let stopAt = Date()
        r["transcriptAfterStop"] = await wait(300, until: {
            !transcripts().isEmpty && transcribed(job3) && !flag("transcribing") && (state()["queued"] as? Int ?? 0) == 0
        })
        r["transcriptAfterStopSeconds"] = Date().timeIntervalSince(stopAt)
        r["recording"] = recording?.lastPathComponent ?? NSNull()

        // 7. The sidebar with the live button setting off and on (the user's own value is restored).
        let savedButton = Prefs.store.object(forKey: LivePolicy.buttonKey)
        for on in [false, true] {
            Prefs.store.set(on, forKey: LivePolicy.buttonKey)
            for look in ["light", "dark"] {
                if let file = await capture("sidebar-\(on ? "on" : "off")-\(look)", dark: look == "dark") { shots.append(file) }
            }
        }
        Prefs.store.set(savedButton, forKey: LivePolicy.buttonKey)
        NSApp.appearance = nil

        r["shots"] = shots
        r["voz"] = VozUse.report()
        r["alerts"] = LiveAppSelftest.alerts
        if !LiveAppSelftest.alerts.isEmpty { errors.append("alerts: " + LiveAppSelftest.alerts.joined(separator: "; ")) }
        r["errors"] = errors
        write(["state": "done"], to: "state.json")
        write(r, to: "last.json")
        NSApp.terminate(nil)
    }

    /// The Band·je window as drawn (no screen recording) in light or dark, to `selftest/snapshot-<name>.png`.
    static func capture(_ name: String, dark: Bool) async -> String? {
        NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        try? await Task.sleep(for: .milliseconds(800))
        guard let window = MainWindow.nsWindow, let frameView = window.contentView?.superview,
              let rep = frameView.bitmapImageRepForCachingDisplay(in: frameView.bounds) else { return nil }
        frameView.cacheDisplay(in: frameView.bounds, to: rep)
        let url = directory.appendingPathComponent("snapshot-\(name).png")
        guard (try? rep.representation(using: .png, properties: [:])?.write(to: url)) != nil else { return nil }
        return url.path
    }

    static func write(_ object: [String: Any], to name: String) {
        var object = object
        object["date"] = ISO8601DateFormatter().string(from: Date())
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
            try data.write(to: directory.appendingPathComponent(name), options: .atomic)
        } catch {
            NSLog("Bandje selftest: could not write \(name): \(error)")
        }
    }
}
#endif

#if DEBUG
/// The open status menu at 2x on a rounded panel in the menu colour (its own glass is drawn by
/// the window server, not by the view).
@MainActor
private func menuPNG(_ view: NSView, dark: Bool) -> Data? {
    let size = view.bounds.size
    func bitmap() -> NSBitmapImageRep? {
        NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2),
                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
    }
    guard let content = bitmap(), let rep = bitmap() else { return nil }
    content.size = size
    // Only the items: the glass behind them (NSGlassView) is drawn by the window server and comes
    // out blank; the panel below stands in for it.
    let items = view.subviews.first { $0.subviews.contains { $0 is NSScrollView } } ?? view
    // No item highlighted where the mouse pointer happens to be.
    func rows(_ v: NSView) -> [NSTableRowView] { (v as? NSTableRowView).map { [$0] } ?? v.subviews.flatMap(rows) }
    rows(items).forEach { $0.isSelected = false; $0.displayIfNeeded() }
    items.cacheDisplay(in: items.bounds, to: content)
    rep.size = size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let panel = NSBezierPath(roundedRect: NSRect(origin: .zero, size: size).insetBy(dx: 0.5, dy: 0.5), xRadius: 12, yRadius: 12)
    (dark ? NSColor(white: 0.16, alpha: 0.96) : NSColor(white: 0.97, alpha: 0.96)).setFill()
    panel.fill()
    (dark ? NSColor(white: 1, alpha: 0.16) : NSColor(white: 0, alpha: 0.12)).setStroke()
    panel.lineWidth = 1
    panel.stroke()
    panel.addClip()
    content.draw(in: NSRect(origin: .zero, size: size), from: .zero, operation: .sourceOver, fraction: 1,
                 respectFlipped: false, hints: nil)  // draw(in:) alone copies, wiping the panel
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}
#endif

#if DEBUG
/// `--selftest-handoff <dir>`: the app runs as normal (menu bar, shortcuts, the handoff to the other
/// build), for the live two-process tests (`selftest.py handoff`, `folders`). It writes its state to
/// `<dir>/state.json` five times a second and runs the commands in `<dir>/cmd.json`. Never with the
/// user's settings: `--selftest-suite` is the settings suite, `--selftest-music-dir` stands in for
/// ~/Music/Bandje, `--selftest-other-build` is the other build's bundle id (the user's notarized
/// Band·je may be running), and the app refuses to run as one of the real bundle ids.
/// Recording is a stand-in (no microphone or system audio), alerts and the folder panel are noted
/// instead of shown.
enum HandoffSelftest {
    static let dir: URL? = arg("--selftest-handoff").map { URL(fileURLWithPath: $0, isDirectory: true) }
    static var isOn: Bool { dir != nil }
    static let suiteName: String? = dir == nil ? nil : arg("--selftest-suite")
    static let musicDirectory: URL? = (dir == nil ? nil : arg("--selftest-music-dir")).map { URL(fileURLWithPath: $0, isDirectory: true) }
    static let otherBuildID: String? = dir == nil ? nil : arg("--selftest-other-build")
    /// `--selftest-no-workspace-notifications`: follow the other build by KVO only.
    static let noWorkspaceNotifications = CommandLine.arguments.contains("--selftest-no-workspace-notifications")

    nonisolated(unsafe) static var alerts: [String] = []
    nonisolated(unsafe) static var panels: [String] = []
    nonisolated(unsafe) static var marks = 0
    /// The notarized build: how often it registered its shortcuts again (`registerShortcutsAgain`).
    nonisolated(unsafe) static var registeredAgain = 0

    private static func arg(_ flag: String) -> String? {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    /// The real builds' ids and settings: a test never runs as them or writes there.
    static let realIDs: Set<String> = ["com.neurendal.bandje", "je.bandje.mac", "YOUR_TEAM_ID.je.bandje.shared"]

    /// Exits (status 3) before anything is read or written when the test would run as a real build,
    /// with the real settings, or without its own stand-in for ~/Music/Bandje.
    static func refuseRealIDs() {
        guard isOn else { return }
        let me = Bundle.main.bundleIdentifier ?? ""
        guard !realIDs.contains(me), let suiteName, !realIDs.contains(suiteName), musicDirectory != nil else {
            NSLog("Bandje selftest: refused (bundle id \(me), suite \(suiteName ?? "none"), music dir \(musicDirectory?.path ?? "none"))")
            exit(3)
        }
    }

    /// Before anything reads the settings: refuse the real ids, then `<dir>/seed.json`
    /// (`clearStandard`, `standard`, `standardRemove`, `bookmark`, `clearSuite`, `suite`,
    /// `suiteRemove`) into this test app's own defaults and the test suite. Read once: the file is
    /// removed, so a second launch keeps what the first one left.
    static func prepare() {
        guard let dir else { return }
        refuseRealIDs()
        let me = Bundle.main.bundleIdentifier ?? ""
        let file = dir.appendingPathComponent("seed.json")
        guard let data = try? Data(contentsOf: file),
              let seed = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        try? FileManager.default.removeItem(at: file)
        let standard = UserDefaults.standard
        if seed["clearStandard"] as? Bool == true { standard.removePersistentDomain(forName: me) }
        for (key, value) in seed["standard"] as? [String: Any] ?? [:] { standard.set(value, forKey: key) }
        for key in seed["standardRemove"] as? [String] ?? [] { standard.removeObject(forKey: key) }
        if let path = seed["bookmark"] as? String {
            let url = URL(fileURLWithPath: path, isDirectory: true)
            if let bookmark = try? url.bookmarkData(options: .withSecurityScope) {
                standard.set(bookmark, forKey: "outputBookmark")
            } else {
                alerts.append("selftest: no bookmark for \(path)")
            }
        }
        if let suiteName, let suite = UserDefaults(suiteName: suiteName) {
            if seed["clearSuite"] as? Bool == true { suite.removePersistentDomain(forName: suiteName) }
            for (key, value) in seed["suite"] as? [String: Any] ?? [:] { suite.set(value, forKey: key) }
            for key in seed["suiteRemove"] as? [String] ?? [] { suite.removeObject(forKey: key) }
        }
    }

    /// A property list as JSON (dates and data as strings).
    static func json(_ value: Any) -> Any {
        switch value {
        case let d as [String: Any]: return d.mapValues(json)
        case let a as [Any]: return a.map(json)
        case let date as Date: return ISO8601DateFormatter().string(from: date)
        case let data as Data: return "<\(data.count) bytes>"
        default: return value
        }
    }

    static func write(_ state: [String: Any]) {
        guard let dir else { return }
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let data = try JSONSerialization.data(withJSONObject: json(state), options: [.prettyPrinted, .sortedKeys])
            try data.write(to: dir.appendingPathComponent("state.json"), options: .atomic)
        } catch {
            NSLog("Bandje selftest: could not write the handoff state: \(error)")
        }
    }

    /// The command in `<dir>/cmd.json` when its `seq` is above `after`.
    static func command(after: Int) -> [String: Any]? {
        guard let dir, let data = try? Data(contentsOf: dir.appendingPathComponent("cmd.json")),
              let cmd = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let seq = cmd["seq"] as? Int, seq > after else { return nil }
        return cmd
    }
}
#endif

#if DEBUG
/// `--selftest-live`, `--selftest-live-flow`: the app's own live text controller runs for real
/// (captures, Voz), but recordings stay in the selftest folder (no iCloud, no chosen folder), the
/// recording notice and the microphone warnings never show, alerts are noted instead of shown, a
/// dictation is a stand-in that "heard" `dictationSamples` and is never pasted.
enum LiveAppSelftest {
    nonisolated(unsafe) static var isOn = false
    nonisolated(unsafe) static var alerts: [String] = []
    nonisolated(unsafe) static var dictationSamples: (samples: [Float], rate: Double)?
    /// Length of the last recognised dictation (never its text); -1 before one.
    nonisolated(unsafe) static var dictatedCharacters = -1
}

/// Who held the shared `Voz` when (selftest): a live session from its start until it finished or
/// was dropped, a transcription or dictation for its whole run. Spec live-transcription 8.3: live
/// text and a job never hold it at once, and jobs never overlap each other.
enum VozUse {
    private struct Span { let kind: String; let start: Double; var end: Double? }
    private static let spans = Mutex<[Span]>([])

    static func begin(_ kind: String) -> Int {
        let now = Date().timeIntervalSince1970
        return spans.withLock { $0.append(Span(kind: kind, start: now)); return $0.count - 1 }
    }

    static func end(_ id: Int) {
        let now = Date().timeIntervalSince1970
        spans.withLock { if id < $0.count { $0[id].end = now } }
    }

    /// The spans (seconds from the first) and every overlap between two of them that are not both live.
    static func report() -> [String: Any] {
        let all = spans.withLock { $0 }
        let t0 = all.first?.start ?? 0
        let now = Date().timeIntervalSince1970
        var overlaps: [String] = []
        for i in all.indices {
            for j in all.indices where j > i {
                let a = all[i], b = all[j]
                guard !(a.kind == "live" && b.kind == "live") else { continue }
                let overlap = min(a.end ?? now, b.end ?? now) - max(a.start, b.start)
                if overlap > 0 {
                    overlaps.append(String(format: "%@ %.2f-%.2f / %@ %.2f-%.2f: %.2f s", a.kind, a.start - t0, (a.end ?? now) - t0,
                                           b.kind, b.start - t0, (b.end ?? now) - t0, overlap))
                }
            }
        }
        return ["spans": all.map { ["kind": $0.kind, "start": $0.start - t0, "end": ($0.end ?? now) - t0] },
                "overlaps": overlaps,
                "counts": Dictionary(grouping: all, by: \.kind).mapValues(\.count)]
    }
}
#endif
