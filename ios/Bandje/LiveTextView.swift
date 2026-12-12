// SPDX-License-Identifier: GPL-3.0-only
import SwiftUI

/// The text of live transcribe (spec live-transcription 6.1), ported from the Mac. `LiveFeed`
/// reports the committed text of all sessions joined, growing at the end; the model shows only
/// the increment and drops a word repeated where the increment joins the text (a session restart
/// or a new commit).
///
/// The text is kept in paragraphs: a paragraph closes at the first sentence end after
/// `paragraphCharacters` (or at `paragraphLimit` without one). Each paragraph wraps on its own, so
/// dropping the oldest paragraphs (past `keepCharacters`, for memory in sessions of many minutes)
/// never re-wraps the lines below: the text on screen does not jump. Never saved or logged.
@MainActor @Observable
final class LiveText {
    struct Paragraph: Identifiable, Equatable {
        let id: Int
        let text: String
    }

    static let keepCharacters = 4000
    static let paragraphCharacters = 400
    static let paragraphLimit = 800

    /// Closed paragraphs, oldest first.
    private(set) var paragraphs: [Paragraph] = []
    /// The paragraph that is growing (the newest text).
    private(set) var current = ""
    private(set) var tentative = ""
    var state: LiveFeed.State = .loading
    /// A quiet line at the top for a few seconds ("5 free minutes … left").
    var notice: String?

    /// All text shown, paragraphs joined with a space.
    var committed: String {
        (paragraphs.map(\.text) + [current]).filter { !$0.isEmpty }.joined(separator: " ")
    }

    @ObservationIgnored private var nextID = 0
    /// The feed's joined committed text, as last applied.
    @ObservationIgnored private var sessionText = ""

    func apply(committed new: String, tentative: String) {
        // The grey text never starts with the word the settled text ends with ("jaar jaar").
        defer {
            var t = Self.words(tentative)
            let last = Self.words(current.isEmpty ? (paragraphs.last?.text ?? "") : current).last
            if let last, let first = t.first, !Self.normalized(first).isEmpty,
               Self.normalized(last) == Self.normalized(first) { t.removeFirst() }
            self.tentative = t.joined(separator: " ")
        }
        if new.hasPrefix(sessionText) {
            var added = Self.words(String(new.dropFirst(sessionText.count)))
            if let last = Self.words(current.isEmpty ? (paragraphs.last?.text ?? "") : current).last,
               let first = added.first,
               Self.normalized(last) == Self.normalized(first), !Self.normalized(first).isEmpty {
                added.removeFirst()
            }
            sessionText = new
            guard !added.isEmpty else { return }
            append(added)
        } else {
            // Not an extension (never from the feed): show it as is.
            paragraphs = []
            current = ""
            sessionText = new
            append(Self.words(new))
        }
    }

    /// A new feed takes over (a new capture after "Record Too", or back from the background): its
    /// joined text starts empty, so what it reports is appended to the text shown.
    func newFeed() {
        sessionText = ""
        tentative = ""
    }

    func reset() {
        paragraphs = []
        current = ""
        tentative = ""
        sessionText = ""
        notice = nil
    }

    private func append(_ words: [String]) {
        var cur = current
        var closed: [Paragraph] = []
        func close() {
            closed.append(Paragraph(id: nextID, text: cur))
            nextID += 1
            cur = ""
        }
        for w in words {
            if !cur.isEmpty, cur.count + 1 + w.count > Self.paragraphLimit { close() }
            cur = cur.isEmpty ? w : cur + " " + w
            if cur.count >= Self.paragraphCharacters, Self.endsSentence(w) { close() }
        }
        var all = paragraphs + closed
        var total = all.reduce(cur.count) { $0 + $1.text.count + 1 }
        while total > Self.keepCharacters, !all.isEmpty {
            total -= all.removeFirst().text.count + 1
        }
        if all != paragraphs { paragraphs = all }
        current = cur
    }

    private static func endsSentence(_ w: String) -> Bool {
        guard let c = w.last(where: { !"\"'”’)»".contains($0) }) else { return false }
        return ".?!…".contains(c)
    }

    private static func words(_ s: String) -> [String] {
        s.split(whereSeparator: \.isWhitespace).map(String.init)
    }

    private static func normalized(_ w: String) -> String {
        String(w.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) })
    }
}

/// The live text's size: four steps on a base that follows Dynamic Type (and the screen on an
/// iPad), remembered (spec 6.1).
enum LiveTextSize {
    static let key = "live.textScale"
    static let factors: [Double] = [0.8, 1.0, 1.3, 1.7]

    /// A stored value that is not one of the steps counts as the normal size.
    static func factor(_ stored: Double) -> Double { factors.contains(stored) ? stored : 1.0 }

    static func name(_ factor: Double) -> String {
        switch factor {
        case 0.8: String(localized: "Small", comment: "Live text size")
        case 1.3: String(localized: "Large", comment: "Live text size")
        case 1.7: String(localized: "Extra Large", comment: "Live text size")
        default: String(localized: "Normal", comment: "Live text size")
        }
    }

    /// The size in points for `factor` (aA): from Dynamic Type (28 pt at the default) or the
    /// height (a tall screen, the iPad, as on the Mac), never above 96 pt, and never so large for
    /// the width that a long word ("screenshots", "woensdag") has to break mid-word: about 15
    /// characters per line at least (Duo review, 2026-12-11).
    /// `width` is the whole view: the side padding (up to 40 pt each side) is taken off first.
    static func size(height: CGFloat, width: CGFloat, dynamicType: CGFloat, factor: Double) -> CGFloat {
        let wanted = min(96, max(dynamicType, height / 16)) * factor
        let cap = max(14, (width - 2 * padding(wanted)) / 8.5)
        return wanted > cap ? max(14, (width - 2 * padding(cap)) / 8.5) : wanted
    }

    /// The text's side padding at this size.
    static func padding(_ size: CGFloat) -> CGFloat { max(16, min(size * 0.6, 40)) }
}

/// aA: a small menu with the four text sizes.
struct LiveTextSizeMenu: View {
    @AppStorage(LiveTextSize.key) private var scale = 1.0

    var body: some View {
        Menu {
            Picker("Text Size", selection: $scale) {
                ForEach(LiveTextSize.factors, id: \.self) { Text(LiveTextSize.name($0)).tag($0) }
            }
            .pickerStyle(.inline)
        } label: {
            Image(systemName: "textformat.size")
                .font(.title3)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .accessibilityLabel(Text("Text Size"))
        .accessibilityIdentifier("liveTextSize")
    }
}

/// Large live text: newest line at the bottom, the top two lines faded, no scrollback; older text
/// moves up and out of the view at the top. Plain white with black text, or black with white.
struct LiveTextView: View {
    let model: LiveText
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @AppStorage(LiveTextSize.key) private var scale = 1.0
    /// The normal size before the steps: title1 (28 pt) with Dynamic Type.
    @ScaledMetric(relativeTo: .title) private var dynamicSize: CGFloat = 28

    private var ink: Color { scheme == .dark ? .white : .black }

    init(model: LiveText) { self.model = model }

    var body: some View {
        GeometryReader { geo in
            let size = LiveTextSize.size(height: geo.size.height, width: geo.size.width, dynamicType: dynamicSize,
                                         factor: LiveTextSize.factor(scale))
            let line = size * 1.25
            ZStack(alignment: .bottomLeading) {
                (scheme == .dark ? Color.black : Color.white)
                content(size: size)
                    .padding(.horizontal, LiveTextSize.padding(size))
                    .padding(.top, size * 0.6)
                    .padding(.bottom, max(16, size * 0.5))
                    // A fixed frame, bottom-aligned and clipped: text taller than the view grows
                    // upward and is cut off at the top, never past the bottom (or under the
                    // buttons), at every text size.
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .bottomLeading)
                    .clipped()
                    .mask(fade(height: geo.size.height, line: line + size * 0.6 / 2))
                if let notice = model.notice {
                    Text(notice)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 16).padding(.top, 10)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        .accessibilityIdentifier("liveNotice")
                }
            }
            // No animation on updates: a crossfade while the text moves up showed the old and the
            // new text half-transparent over each other (Duo review, 2026-12-11).
        }
        // No touches: text grown past the top is invisible but would still catch taps meant for
        // the buttons over it (✕, aA, the record screen's bar).
        .allowsHitTesting(false)
        // VoiceOver does not announce every update: one element that reads the committed text.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(!model.committed.isEmpty ? Text(model.committed)
                            : model.state == .loading ? Text("Preparing the speech model…") : Text("Listening…"))
        .accessibilityIdentifier("liveText")
    }

    @ViewBuilder private func content(size: CGFloat) -> some View {
        switch model.state {
        case .unavailable(let message):
            Text(message).font(.system(size: size * 0.6, weight: .semibold)).foregroundStyle(.secondary)
        case .waiting:
            Text("One moment: Band·je is still transcribing a recording")
                .font(.system(size: size * 0.6, weight: .semibold)).foregroundStyle(.secondary)
        case .loading where model.committed.isEmpty && model.tentative.isEmpty:
            // Loading the speech model takes seconds, the first time after an install much longer
            // (Core ML compiles it): say so instead of "Listening…" (owner, 2026-12-10).
            VStack(alignment: .leading, spacing: size * 0.4) {
                Text("Preparing the speech model…")
                    .font(.system(size: size * 0.6, weight: .semibold)).foregroundStyle(.secondary)
                if !Transcriber.isPrepared("voz") {
                    Text("Only the first time after installing or updating: this takes about a minute.")
                        .font(.system(size: size * 0.45)).foregroundStyle(.secondary)
                }
            }
        default:
            if model.committed.isEmpty && model.tentative.isEmpty {
                Text("Listening…")
                    .font(.system(size: size, weight: .semibold)).foregroundStyle(.secondary)
            } else {
                // One Text per paragraph: dropping old ones never re-wraps the lines below.
                VStack(alignment: .leading, spacing: size * 0.3) {
                    ForEach(model.paragraphs) { p in
                        Text(p.text).foregroundStyle(ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(newest)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.system(size: size, weight: .semibold))
                .multilineTextAlignment(.leading)
            }
        }
    }

    /// The growing paragraph in full colour, then the tentative words at about 42 %, so it reads
    /// like subtitles that settle.
    private var newest: AttributedString {
        var committed = AttributedString(model.current)
        committed.foregroundColor = ink
        var tentative = AttributedString((model.current.isEmpty || model.tentative.isEmpty ? "" : " ") + model.tentative)
        tentative.foregroundColor = ink.opacity(0.42)
        return committed + tentative
    }

    /// About 30 % and 60 % for the top two visible lines, full below.
    private func fade(height: CGFloat, line: CGFloat) -> some View {
        let h = max(height, 1)
        // Under five lines (a short text area, landscape) only the top line fades a little.
        let a = min(line / h, 0.4), b = h < 5 * line ? a : min(2 * line / h, 0.8)
        return LinearGradient(stops: [
            .init(color: .black.opacity(0.3), location: 0),
            .init(color: .black.opacity(0.3), location: a * 0.85),
            .init(color: .black.opacity(0.6), location: a),
            .init(color: .black.opacity(0.6), location: b * 0.9),
            .init(color: .black, location: b),
        ], startPoint: .top, endPoint: .bottom)
    }
}

/// "● Recording 03:12": the recording's time, small, over the live text.
struct LiveRecordingClock: View {
    @Environment(Recorder.self) private var recorder

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(Color("ButtonAccent")).frame(width: 8, height: 8)
                .opacity(recorder.state == .paused ? 0.35 : 1)
            Text("Recording \(clock(recorder.elapsed))")
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
        }
        .font(.callout.weight(.medium))
        // One line between ✕ and aA, also at accessibility text sizes (Duo review).
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("liveRecordingClock")
    }
}

/// Live text on its own (spec 6.3, 6.2a): the large text; top ✕ (stop live text) and aA; bottom
/// the big red "Record Too". Once it records: "● Recording 03:12" under the top bar and at the
/// bottom the record sheet's flag, Stop and pause. Stop ends everything (owner 6.2a).
struct LiveScreen: View {
    let live: LiveTranscription
    let text: LiveText
    /// ✕ while it records: live text ends, the recording goes on (the library shows its screen).
    let closedWhileRecording: () -> Void
    @Environment(Recorder.self) private var recorder
    @Environment(\.colorScheme) private var scheme
    @State private var askConsent = false

    init(live: LiveTranscription, text: LiveText, closedWhileRecording: @escaping () -> Void = {}) {
        self.live = live
        self.text = text
        self.closedWhileRecording = closedWhileRecording
    }

    var body: some View {
        VStack(spacing: 0) {
            // Up to the top of the screen: the text slides away under the glass ✕ and aA (owner,
            // 2026-12-11). It takes no touches: text that grew past the top was invisible but still
            // caught the taps meant for ✕ and aA, more so the longer one talked.
            LiveTextView(model: text)
                .allowsHitTesting(false)
                .ignoresSafeArea(edges: .top)
            Group {
                if recorder.isActive {
                    RecordControls()
                } else {
                    // The library's record button, at the same height as there, without a caption
                    // (owner, 2026-12-11); VoiceOver says "Record Too".
                    Button {
                        if RecordingCommands.consentShown { live.recordToo() } else { askConsent = true }
                    } label: {
                        RecordMark(ringOuter: 0.92, ringInner: 0.84, centre: 0.3)
                            .fill(Color("ButtonAccent"), style: FillStyle(eoFill: true))
                            .frame(width: 76, height: 76)
                            .glassEffect(.regular.interactive(), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .contentShape(Circle())
                    .accessibilityLabel(Text("Record Too"))
                    .accessibilityIdentifier("liveRecordToo")
                }
            }
            .padding(.top, 12)
            .padding(.bottom, 8)
        }
        .background(scheme == .dark ? Color.black : Color.white)
        .overlay(alignment: .top) {
            HStack {
                Button {
                    let recording = recorder.isActive
                    live.stop()
                    if recording { closedWhileRecording() }
                } label: {
                    Image(systemName: "xmark")
                        .font(.title3)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel(Text("Stop Live Text"))
                .accessibilityIdentifier("liveClose")
                Spacer()
                if recorder.isActive {
                    LiveRecordingClock()
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .glassEffect(.regular, in: Capsule())
                    Spacer()
                }
                LiveTextSizeMenu()
            }
            // The symbols stay inside their 44 pt circles at accessibility text sizes (Duo review).
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
        .alert("Live text stopped", isPresented: Binding(get: { live.recordError != nil }, set: { if !$0 { live.recordError = nil } })) {
            Button("OK") {}
        } message: {
            Text(live.recordError ?? "")
        }
        // The one-time notice before the first recording (SPEC 9), as from the record button.
        .alert("Tell people you are recording", isPresented: $askConsent) {
            Button("Understood, record") {
                RecordingCommands.consentShown = true
                live.recordToo()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("In some countries, and at work, the law requires you to tell the other participants before you record a conversation, and sometimes to ask for their consent. You are responsible for following the law that applies to you.")
        }
        .sensoryFeedback(trigger: recorder.state) { old, new in
            switch (old, new) {
            case (.idle, .recording): .start
            case (_, .finishing): .stop
            default: nil
            }
        }
    }
}

/// The live button right of the library's record button (setting "Live Transcribe button next to
/// record", off by default): a smaller Liquid Glass circle in the record button's style (spec 6.3).
struct LiveButton: View {
    static let size: CGFloat = 46
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "captions.bubble")
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(Color("ButtonAccent"))
                .frame(width: Self.size, height: Self.size)
                .glassEffect(.regular.interactive(), in: Circle())
        }
        .buttonStyle(.plain)
        .contentShape(Circle())
        .accessibilityLabel(Text("Live Transcribe"))
        .accessibilityIdentifier("liveButton")
    }
}
