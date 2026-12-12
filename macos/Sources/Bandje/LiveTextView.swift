import SwiftUI

/// The text of live transcribe (spec live-transcription 6.1). `LiveFeed` reports the committed text
/// of all sessions joined, growing at the end; the model shows only the increment and drops a word
/// repeated where the increment joins the text (a session restart or a new commit).
///
/// The text is kept in paragraphs: a paragraph closes at the first sentence end after
/// `paragraphCharacters` (or at `paragraphLimit` without one). Each paragraph wraps on its own, so
/// dropping the oldest paragraphs (past `keepCharacters`, for memory in sessions of many minutes)
/// never re-wraps the lines below: the text on screen does not jump.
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
    var notice: String?

    /// All text shown, paragraphs joined with a space.
    var committed: String {
        (paragraphs.map(\.text) + [current]).filter { !$0.isEmpty }.joined(separator: " ")
    }

    @ObservationIgnored private var nextID = 0
    /// The feed's joined committed text, as last applied.
    @ObservationIgnored private var sessionText = ""
    #if DEBUG
    /// Selftest: characters of committed text added so far (old paragraphs are dropped).
    @ObservationIgnored private(set) var totalCharacters = 0
    #endif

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
            #if DEBUG
            totalCharacters += added.joined(separator: " ").count
            #endif
            append(added)
        } else {
            #if DEBUG
            totalCharacters += new.count
            #endif
            // Not an extension (never from the feed): show it as is.
            paragraphs = []
            current = ""
            sessionText = new
            append(Self.words(new))
        }
    }

    /// A new feed takes over (a new capture after "Neem ook op" or Stop): its joined text starts
    /// empty, so what it reports is appended to the text shown, not put in its place.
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

/// The live text's size: four steps on the size that follows the window, remembered (spec 6.1).
enum LiveTextSize {
    static let key = "live.textScale"
    static let factors: [Double] = [0.8, 1.0, 1.3, 1.7]

    /// A stored value that is not one of the steps (edited by hand) counts as the normal size.
    static func factor(_ stored: Double) -> Double { factors.contains(stored) ? stored : 1.0 }

    static func name(_ factor: Double) -> String {
        switch factor {
        case 0.8: tr("live.size.small", "Klein")
        case 1.3: tr("live.size.large", "Groot")
        case 1.7: tr("live.size.xlarge", "Extra groot")
        default: tr("live.size.normal", "Normaal")
        }
    }
}

/// aA: a small menu with the four text sizes, top right over the live text.
struct LiveTextSizeMenu: View {
    @AppStorage(LiveTextSize.key, store: Prefs.store) private var scale = 1.0

    var body: some View {
        Menu {
            Picker(tr("live.size", "Tekstgrootte"), selection: $scale) {
                ForEach(LiveTextSize.factors, id: \.self) { Text(LiveTextSize.name($0)).tag($0) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            Image(systemName: "textformat.size")
                .font(.body)
                .foregroundStyle(.secondary)
                .frame(width: 30, height: 30)
                .background(Circle().fill(.quaternary))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(tr("live.size", "Tekstgrootte"))
        .accessibilityLabel(Text(tr("live.size", "Tekstgrootte")))
    }
}

/// Large live text: newest line at the bottom, the top two lines faded, no scrollback; older text
/// moves up and out of the view at the top.
struct LiveTextView: View {
    let model: LiveText
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    /// The chosen text size (aA, `LiveTextSizeMenu`), a factor on the size that follows the window.
    @AppStorage(LiveTextSize.key, store: Prefs.store) private var scale = 1.0

    private var ink: Color { scheme == .dark ? .white : .black }

    init(model: LiveText) { self.model = model }

    var body: some View {
        GeometryReader { geo in
            let size = min(96, max(22, geo.size.height / 12)) * LiveTextSize.factor(scale)
            let line = size * 1.25
            ZStack(alignment: .bottomLeading) {
                (scheme == .dark ? Color.black : Color.white)
                content(size: size)
                    .padding(.horizontal, max(16, size * 0.8))
                    .padding(.top, size * 0.6)
                    .padding(.bottom, max(24, size * 0.6))
                    // A fixed frame, bottom-aligned and clipped: text taller than the view grows
                    // upward and is cut off at the top, never past the bottom (or under the buttons),
                    // at every text size.
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .bottomLeading)
                    .clipped()
                    .mask(fade(height: geo.size.height, line: line + size * 0.6 / 2))
                if let notice = model.notice {
                    Text(notice)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 16).padding(.top, 10)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
            // No animation on updates: a crossfade while the text moves up showed the old and the
            // new text half-transparent over each other (iOS review, 2026-12-11).
        }
        // No clicks: text grown past the top is invisible but would still catch clicks meant for
        // what is over or above it (as found on the iPhone, 2026-12-11).
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.committed)
    }

    @ViewBuilder private func content(size: CGFloat) -> some View {
        switch model.state {
        case .unavailable(let message):
            Text(message).font(.system(size: size * 0.6, weight: .semibold)).foregroundStyle(.secondary)
        case .waiting:
            Text(tr("live.waiting", "Even geduld: Band·je transcribeert nog een opname"))
                .font(.system(size: size * 0.6, weight: .semibold)).foregroundStyle(.secondary)
        case .downloading:
            Text(tr("live.downloading", "De spraakmodellen worden nog gedownload. Live tekst start zodra ze klaar zijn."))
                .font(.system(size: size * 0.6, weight: .semibold)).foregroundStyle(.secondary)
        default:
            if model.committed.isEmpty && model.tentative.isEmpty {
                Text(tr("live.listening", "Luistert…"))
                    .font(.system(size: size, weight: .semibold)).foregroundStyle(.secondary)
            } else {
                // One Text per paragraph: dropping old ones never re-wraps the lines below.
                VStack(alignment: .leading, spacing: size * 0.3) {
                    ForEach(model.paragraphs) { p in
                        Text(p.text).foregroundStyle(ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    (Text(model.current).foregroundStyle(ink)
                        + Text(model.current.isEmpty || model.tentative.isEmpty ? "" : " ")
                        + Text(model.tentative).foregroundStyle(ink.opacity(0.42)))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.system(size: size, weight: .semibold))
                .multilineTextAlignment(.leading)
            }
        }
    }

    /// About 30 % and 60 % for the top two visible lines, full below.
    private func fade(height: CGFloat, line: CGFloat) -> some View {
        let h = max(height, 1)
        let a = min(line / h, 0.4), b = min(2 * line / h, 0.8)
        return LinearGradient(stops: [
            .init(color: .black.opacity(0.3), location: 0),
            .init(color: .black.opacity(0.3), location: a * 0.85),
            .init(color: .black.opacity(0.6), location: a),
            .init(color: .black.opacity(0.6), location: b * 0.9),
            .init(color: .black, location: b),
        ], startPoint: .top, endPoint: .bottom)
    }
}
